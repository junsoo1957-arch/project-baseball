extends MarginContainer

const Clubhouse = preload("res://scripts/ui/clubhouse_theme.gd")
const Style = preload("res://scripts/ui/career_style.gd")
const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Presentation = preload("res://scripts/ui/presentation.gd")
const Overlay := preload("res://scripts/ui/match/match_overlay.gd")

signal back_requested
signal match_completed(result: Dictionary, participants: PackedStringArray)

const CardView = preload("res://scripts/ui/player_card_view.gd")
const DirectMatch = preload("res://scenes/batting/direct_match.tscn")
const MODE_LABELS := ["AUTO", "SEMI AUTO", "MANUAL BATTING"]
const Tactics = preload("res://scripts/domain/offense_tactics.gd")
const Growth = preload("res://scripts/domain/player_growth.gd")
const AutoMatch = preload("res://scripts/services/auto_match.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const Club = preload("res://scripts/domain/club.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const FAST_FINISH_BUDGET_USEC := 4000
const SPEEDS := [1, 2, 4]
const PHASE_LABELS := ["Ready to start", "Ready", "Playing", "Paused", "Final", "Error"]
const SIDES := [Match.TeamSide.AWAY, Match.TeamSide.HOME]

const SignatureBanner = preload("res://scripts/ui/signature_banner.gd")
const Palette = preload("res://scripts/ui/match/team_palette.gd")
const LeagueArt = preload("res://scripts/ui/league_art.gd")
var _signature_banner: SignatureBanner
## PB-UI-008 result card: club names beside the final score and an inning line score (R, H).
var _result_names: Array[Label] = []
var _line_score: GridContainer
var _signature_seen := ""
var _signature_meter: ProgressBar
var _signature_action: Button
var _signature_debug: Button

var _offer_action := false
var _fixed_mode := ""
var _intervention: Variant
var _batting_screen: Control
var _batting_ticket: Dictionary = {}
var _suspended := false
var _focus_lost := false
var _finishing := false
var _reported_match_id := ""
var _save_status := ""
var _career_seed: Variant = null
var _career_kit: Dictionary = {}
var _career_batter := ""
var _game := AutoMatch.new()
var _growth: Growth
var _home: Club
var _away: Club
var _catalog: Catalog
var _rules: Variant
var _probabilities: Variant
var _schema: Variant

@onready var _timer: Timer = %PlayTimer
@onready var _view: Control = %Spectator
@onready var _director: Node = %MatchDirector


func setup(home: Club, away: Club, catalog: Catalog, growth: Growth = null,
		tactics: Tactics = null, home_tactic: String = Tactics.DEFAULT) -> void:
	_game = AutoMatch.new(growth, tactics, home_tactic)
	_growth = growth
	var popup: PopupMenu = %ChangeTactics.get_popup()
	for index in Tactics.PROFILES.size():
		popup.add_item(tr(Tactics.PROFILES[index].to_upper()), index)
	popup.id_pressed.connect(_change_tactic)
	_home = home
	_away = away
	_catalog = catalog
	_rules = _read_json("res://data/config/match_config.json")
	_probabilities = _read_json("res://data/config/plate_appearance_config.json")
	_intervention = _read_json(AutoMatch.INTERVENTION_CONFIG)
	if AutoMatch.valid_intervention(_intervention):
		%Mode.select(AutoMatch.MODES.find(_intervention["test_defaults"]["default_mode"]))
	_schema = _read_json(Catalog.TEST_SCHEMA)
	%Score.text = "%s  ·  %s" % [tr(_away.club_name), tr(_home.club_name)]
	%Body.hide()
	_dress()
	_update_controls()


func select_mode(mode: String) -> void:
	var index := AutoMatch.MODES.find(mode)
	if index >= 0:
		%Mode.select(index)


## An isolated career fixture reuses the regular screen without its repeat/new-game affordance.
func career_fixture(seed_value: int, kit: Dictionary, direct_batter := "") -> void:
	_career_seed = seed_value
	_career_kit = kit
	_career_batter = direct_batter
	%RewardPanel.hide()
	_dress()


func career_record(card_id: String, away: bool) -> Dictionary:
	var side := Match.TeamSide.AWAY if away else Match.TeamSide.HOME
	return _game.team_state(side).get("records", {}).get(card_id, {})


func career_scorecard() -> Dictionary:
	return {"match_id": _game.state()["match_id"], "home": _game.team_state(Match.TeamSide.HOME),
		"away": _game.team_state(Match.TeamSide.AWAY), "home_score": _game.score(Match.TeamSide.HOME),
		"away_score": _game.score(Match.TeamSide.AWAY)}


# Lobby shortcuts lock the selected mode; the legacy match menu remains configurable.
func launch_mode(mode: String) -> void:
	if mode not in ["auto", "manual"] or _game.is_active():
		return
	_fixed_mode = mode
	select_mode(mode)
	_start()


## PB-UI-007: one result colour for the auto and direct match screens.
static func result_color(result: String) -> Color:
	return {"WIN": Color("#6fdcae"), "LOSS": Color("#ff8f8b")}.get(result, Style.ON_NAVY_MUTED)


func _ready() -> void:
	# PB-VISUAL-002-R2: the broadcast fills the screen; title, round pause icon, glass score bar, commentary and the
	# pace buttons float over it (the direct match uses the same overlay kit).
	%ScoreBoard.add_theme_stylebox_override("panel", Overlay.glass(18, 12, 6))
	Clubhouse.panel(%RewardPanel)
	for label in [%Result, %FinalScore, %MatchTitle]:
		label.add_theme_font_override("font", Style.bold())
	for label in [%Phase, %OfferDetails]:
		label.add_theme_stylebox_override("normal", Overlay.glass(16, 14, 8))
	for control in [%Auto, %TakeControl, %Start]:
		Clubhouse.button(control, "Primary")
	for control in [%Finish, %OfferFinish]:
		Clubhouse.button(control, "Reward")
	for control in [%Next, %AutoContinue, %Back, %Speed, %ChangeTactics, %Mode]:
		Overlay.pill(control, 60.0)
	Overlay.round_button(%PauseResume, Overlay.ICON_BUTTON, Overlay.PAUSE)
	%Hud.custom_minimum_size.y = 78.0
	%Stack.sort_children.connect(_place_commentary)
	%Layout.resized.connect(_fit_overlay)
	for index in 33:
		var cell := Label.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_theme_font_size_override("font_size", 16)
		if index < 11 or index % 11 == 10:
			cell.add_theme_color_override("font_color", Style.ON_NAVY_MUTED)
		%Innings.add_child(cell)
	%Innings.hide()
	_signature_meter = ProgressBar.new()
	_signature_meter.max_value = 100
	_signature_meter.custom_minimum_size.y = 28
	%Offer.add_child(_signature_meter)
	%Offer.move_child(_signature_meter, 1)
	_signature_action = Button.new()
	Clubhouse.button(_signature_action, "Reward")
	%Offer.add_child(_signature_action)
	%Offer.move_child(_signature_action, 2)
	_signature_action.pressed.connect(_arm_current_signature)
	_signature_debug = Button.new()
	_signature_debug.text = "DEV · 필살기 즉시 충전"
	Clubhouse.button(_signature_debug)
	%Offer.add_child(_signature_debug)
	%Offer.move_child(_signature_debug, 3)
	_signature_debug.pressed.connect(_fill_current_signature)
	for control in [_signature_meter, _signature_action, _signature_debug]:
		control.hide()
	_build_result_card()
	for label in MODE_LABELS:
		%Mode.add_item(tr(label))
	_update_speed_label()
	_director.running = _cue_may_run
	_director.cue_finished.connect(_on_cue_finished)
	_view.skip_requested.connect(_skip_cue)
	visibility_changed.connect(_stop_when_hidden)
	set_process(false)


func _refresh_match_cards(state: Dictionary) -> void:
	for pair in [["batter_id", _view.get_node("%BatterCard")], ["pitcher_id", _view.get_node("%PitcherCard")]]:
		var id: String = state[pair[0]]
		var display: Control = pair[1]
		if id.is_empty() or display.get_meta("card_id", "") == id:
			continue
		var side := Match.TeamSide.HOME if state["half"] == Match.Half.BOTTOM else Match.TeamSide.AWAY
		if pair[0] == "pitcher_id":
			side = Match.TeamSide.HOME if side == Match.TeamSide.AWAY else Match.TeamSide.AWAY
		var card: Dictionary = _game.team_state(side)["participants"][id]
		var player := _catalog.find_player(card["player_id"])
		var progress: float = _growth.progress(card["level"], card["experience"])["fraction"] if _growth != null else 0.0
		display.show_player(player, card["level"], card["experience"], progress, "", _game.player_skills(id))
		display.set_meta("card_id", id)


func _read_json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _start() -> void:
	if _game.is_active() or _blocked() or (_career_seed != null and _game.phase == AutoMatch.Phase.FINAL):
		return
	_timer.stop()
	_save_status = ""
	_view.reset()
	_director.reset()
	_game.start_match(_home, _away, _catalog, _rules, _probabilities, _schema, _career_seed,
		AutoMatch.MODES[%Mode.selected], _intervention, _career_batter)
	_view.get_node("%RunnerField").set_roster(_director.roster(_game))
	%Body.scroll_vertical = 0
	if not _fixed_mode.is_empty() and _game.phase == AutoMatch.Phase.READY:
		_game.auto_play()
	_refresh()
	_schedule()


func _auto_play() -> void:
	if not _finishing and not _blocked() and _game.pending_offer().is_empty() and _game.auto_play():
		_schedule()


func _pause_resume() -> void:
	if not _finishing and not _blocked() and _game.pending_offer().is_empty() and (_game.pause() or _game.resume()):
		_schedule()


func _change_tactic(index: int) -> void:
	if not _finishing and not _blocked() and index in range(Tactics.PROFILES.size()) \
			and _game.change_tactics(Match.TeamSide.HOME, Tactics.PROFILES[index]):
		_refresh()


func _update_speed_label() -> void:
	%Speed.text = "배속 ×%d.0" % _game.speed


## PB-VISUAL-002-R2: the score bar keeps the concept width on wide screens.
func _fit_overlay() -> void:
	%ScoreBoard.custom_minimum_size.x = minf(%Layout.size.x - 28.0, Overlay.SCORE_BAR_WIDTH + 40.0)


## The commentary box sits right above whatever controls the bottom of the overlay shows.
func _place_commentary() -> void:
	if %StageGap.visible:
		_view.set_bottom_inset(%Layout.get_global_rect().end.y - %StageGap.get_global_rect().end.y)


func _cycle_speed() -> void:
	if _finishing or _blocked() or not _game.is_active():
		return
	_set_speed((SPEEDS.find(_game.speed) + 1) % SPEEDS.size())


func _set_speed(index: int) -> void:
	if _finishing:
		return
	if index >= 0 and index < SPEEDS.size() and _game.set_speed(SPEEDS[index]):
		_update_speed_label()
		if _game.speed == 4:
			_view.clear_motion()
			_director.clear()
		_schedule()


func _schedule() -> void:
	_timer.stop()
	if not _finishing and _game.phase == AutoMatch.Phase.AUTO and is_visible_in_tree() and not _blocked():
		if _game.pending_offer().is_empty():
			_timer.start(_pace_seconds())
		elif _fixed_mode == "manual" and not _finishing:
			_timer.start(0.35)
	_update_controls()


func _on_timeout() -> void:
	if _finishing or _blocked() or not is_visible_in_tree():
		return
	if _fixed_mode == "manual" and not _game.pending_offer().is_empty():
		_take_control()
		return
	_game.tick()
	_refresh()
	_schedule()


func _next() -> void:
	if _finishing or _blocked():
		return
	_game.next_at_bat()
	_refresh()


func _finish() -> void:
	if _finishing or _blocked() or not _game.prepare_fast_finish():
		return
	_timer.stop()
	_finishing = true
	_director.reset()
	_view.clear_motion()
	_update_controls()
	_render_offer()
	set_process(true)


func _process(_delta: float) -> void:
	if not _finishing:
		set_process(false)
		return
	if _blocked() or not is_visible_in_tree():
		_suspend_match_ui()
		return
	var deadline := Time.get_ticks_usec() + FAST_FINISH_BUDGET_USEC
	var steps := 0
	while _game.is_active() and steps < 16 and Time.get_ticks_usec() < deadline:
		var before: int = _game.plate_appearances
		if not _game.next_at_bat() or _game.plate_appearances <= before:
			var stalled: bool = _game.is_active()
			_end_fast_finish()
			if stalled:
				%Phase.text = "경기 진행이 중단되었습니다. 경기 완료를 다시 시도하세요."
				push_warning("Fast finish stopped: no plate appearance progress.")
			return
		steps += 1
	if not _game.is_active():
		_end_fast_finish()
	else:
		%Phase.text = "경기 완료 처리 중 (%d PA)" % _game.plate_appearances


func _end_fast_finish() -> void:
	_finishing = false
	_game.stop_fast_finish()
	set_process(false)
	_refresh()


func _stop_when_hidden() -> void:
	if not is_visible_in_tree():
		_timer.stop()
		_view.clear_motion()
		_game.pause()
		_finishing = false
		_game.stop_fast_finish()
		set_process(false)


func _back() -> void:
	if _finishing:
		return
	_timer.stop()
	hide()
	back_requested.emit()
	queue_free()


func _refresh() -> void:
	if not _finishing and not is_instance_valid(_batting_screen):
		_game.offer()
	_update_controls()
	_render_offer()
	var state := _game.state()
	if state["status"] == Match.Status.NOT_STARTED:
		return
	var away := _game.team_state(Match.TeamSide.AWAY)
	var home := _game.team_state(Match.TeamSide.HOME)
	%Score.text = tr("AWAY  %s   %d\nHOME  %s   %d") % [
		tr(away["name"]), _game.score(Match.TeamSide.AWAY), tr(home["name"]), _game.score(Match.TeamSide.HOME)
	]
	_show_innings(state)
	%Stranded.text = _stranded_summary()
	_present(state)
	_refresh_runner_field(state)
	var tactics := _game.team_tactics(Match.TeamSide.HOME)
	var away_tactics := _game.team_tactics(Match.TeamSide.AWAY)
	%TacticsStatus.text = tr("OFFENSE · HOME %s / AWAY %s") % [
		tr(tactics["active"].to_upper()), tr(away_tactics["active"].to_upper())]
	var final := _game.phase == AutoMatch.Phase.FINAL
	var closing: bool = final and _director.is_playing()
	_view.visible = not final or closing
	%Body.visible = final and not closing
	%StageGap.visible = not %Body.visible
	%BoxScore.visible = final
	if final:
		%Content.move_child(%BoxScore, 0)
		var id: String = state["match_id"]
		if id != _reported_match_id:
			_reported_match_id = id
			match_completed.emit({"match_id": id, "opponent": away["name"], "result": _game.result(),
				"runs_for": _game.score(Match.TeamSide.HOME), "runs_against": _game.score(Match.TeamSide.AWAY)},
				_game.completed_home_participants())
		var tone := result_color(_game.result())
		var card := Style.flat(Style.NAVY_SOFT, 24, 0, 0)
		card.border_width_top = 6
		card.border_color = tone
		%ResultRibbon.add_theme_stylebox_override("panel", card)
		%Result.text = tr(_game.result())
		%FinalScore.text = "%d  :  %d" % [_game.score(Match.TeamSide.AWAY), _game.score(Match.TeamSide.HOME)]
		%Result.add_theme_color_override("font_color", tone)
		%TacticsStatus.text = tr("HOME TACTICS · %s → %s · %d changes\nAWAY TACTICS · %s → %s · %d changes") % [
			tr(tactics["start"].to_upper()), tr(tactics["active"].to_upper()), tactics["changes"],
			tr(away_tactics["start"].to_upper()), tr(away_tactics["active"].to_upper()), away_tactics["changes"]]
		%Records.text = _team_records(away) + "\n\n" + _team_records(home)
		_result_names[0].text = tr(away["name"])
		_result_names[1].text = tr(home["name"])
		_fill_line_score(state, away, home)
		%Body.scroll_vertical = 0
		return

	_refresh_match_cards(state)
	var half := tr("TOP") if state["half"] == Match.Half.TOP else tr("BOTTOM")
	_view.get_node("%Situation").text = tr("INNING %d   /   %s   /   %d OUT") % [state["inning"], half, state["outs"]]
	var lines := PackedStringArray()
	var latest := ""
	var has_outcome := false
	for event in _game.recent_events().slice(0, 3):
		if event.get("kind") == "tactics":
			var team := tr("HOME") if event["side"] == Match.TeamSide.HOME else tr("AWAY")
			lines.append(tr("%s TACTICS · %s → %s") % [team, tr(event["from"].to_upper()), tr(event["to"].to_upper())])
			continue
		if not has_outcome:
			has_outcome = true
			if event["outcome"] in ["single", "double", "triple", "home_run", "strikeout"]:
				latest = event["outcome"]
		var short_half := tr("T") if event["half"] == Match.Half.TOP else tr("B")
		lines.append("%d%s   %s · %s%s" % [
			event["inning"], short_half, tr(_game.player_name(event["batter_id"])),
			tr(event["outcome"].capitalize()) + (tr(" · BATTED") if event.get("source") == "direct" else ""), tr(" · %d R") % event["runs"] if event["runs"] > 0 else ""
		])
	var details: String = %TacticsStatus.text + "\n" + %Stranded.text
	if %EarlierInnings.visible:
		details += "\n" + %EarlierInnings.text
	_view.present_events("\n".join(lines), details, latest, _game.plate_appearances)
	_show_signature_event(state)


func _show_signature_event(state: Dictionary) -> void:
	var key := "%s:%d" % [state["match_id"], _game.plate_appearances]
	if key == _signature_seen or _finishing or not is_visible_in_tree() or is_instance_valid(_batting_screen):
		return
	_signature_seen = key
	for event in _game.recent_events():
		if not event.has("outcome"):
			continue
		var abilities: Array = event.get("signature_abilities", [])
		if not abilities.is_empty():
			if not is_instance_valid(_signature_banner):
				_signature_banner = SignatureBanner.new()
				_view.add_child(_signature_banner)
				_signature_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
				_signature_banner.offset_top = 48
				_signature_banner.offset_bottom = 112
				_signature_banner.z_index = 10
			_signature_banner.show_abilities(abilities, Presentation.current().options["effects"])
		break


func _refresh_runner_field(state: Dictionary) -> void:
	var event: Dictionary = {}
	for item in _game.recent_events():
		if item.has("outcome"):
			event = item
			break
	var labels: Dictionary = {}
	var side := Match.TeamSide.AWAY if state["half"] == Match.Half.TOP else Match.TeamSide.HOME
	var order: PackedStringArray = _game.team_state(side)["batting_order"]
	for index in order.size():
		labels[order[index]] = str(index + 1)
	var duration := 0.0
	if not _finishing and _game.speed < 4 and _director.is_playing() and is_visible_in_tree():
		duration = float(_director.current().get("motion", 0.0))
	var stage := _view.get_node("%RunnerField")
	if "next_play_in" in stage and not stage.next_play_in.is_valid():
		stage.next_play_in = _next_play_in
	_view.get_node("%RunnerField").set_matchup(state.get("batter_id", ""), state.get("pitcher_id", ""))
	_view.get_node("%RunnerField").show_snapshot(state["match_id"], _game.plate_appearances, state["bases"], labels, event, duration)


# PB-ART-003 presentation hooks. They read committed results only; the engine tick, records and rewards
# are unchanged. 1x and 2x wait for the current cue; 4x and quick finish keep the plain engine pace.
func _dress() -> void:
	var kits := Palette.match_kits(_home.club_id, true, _away.club_id, false)
	if not _career_kit.is_empty():
		kits["home"] = Palette.kit(_career_kit["main"], _career_kit["accent"])
	_director.kits = kits
	_view.set_kits(kits)
	%Hud.set_clubs(_away.club_id, _away.club_name, _home.club_id, _home.club_name, kits)


func _present(state: Dictionary) -> void:
	_view.get_node("%RunnerField").batting_half = state["half"]
	var live := not _finishing and is_visible_in_tree() and not is_instance_valid(_batting_screen)
	var cue: Dictionary = _director.observe(_game, live)
	if not cue.is_empty():
		_view.play_cue(cue, _director.describe(_game, _catalog, cue))
	%Hud.show_state(state, _game.score(Match.TeamSide.AWAY), _game.score(Match.TeamSide.HOME), _director.motion_left())


## PB-ANIM-001: seconds until the timer shows the next play, or -1 while nothing animates or the screen waits.
## Read by the broadcast stage for its windup only; the timer itself is unchanged.
func _next_play_in() -> float:
	if _finishing or _game == null or _game.speed >= 4 or _timer.is_stopped() or not _game.pending_offer().is_empty():
		return -1.0
	return _timer.time_left


func _pace_seconds() -> float:
	var tick: float = _game.tick_seconds()
	return tick if _game.speed >= 4 else maxf(tick, _director.hold_seconds())


func _cue_may_run() -> bool:
	return not _timer.is_stopped() or (_game.phase == AutoMatch.Phase.FINAL and is_visible_in_tree())


func _on_cue_finished(_cue: Dictionary) -> void:
	if _game.phase == AutoMatch.Phase.FINAL and not _finishing:
		_refresh()


func _skip_cue() -> void:
	if _finishing or _blocked() or not _director.skip():
		return
	_view.skip_cue()
	_refresh()
	if _game.phase == AutoMatch.Phase.AUTO:
		_schedule()


func _stranded_summary() -> String:
	var lines := PackedStringArray()
	for side in SIDES:
		var counts := _game.stranded(side)
		var items := PackedStringArray()
		for inning in counts:
			items.append(tr("%d inning: %d") % [inning, counts[inning]])
		lines.append((tr("AWAY") if side == Match.TeamSide.AWAY else tr("HOME")) + "  " +
			("—" if items.is_empty() else " · ".join(items)))
	return tr("Runners left on base") + "\n" + "\n".join(lines)


func _update_controls() -> void:
	var active := _game.is_active()
	var autoplay := _game.phase == AutoMatch.Phase.AUTO
	var has_offer := not _game.pending_offer().is_empty()
	%Mode.visible = not active and _fixed_mode.is_empty()
	%Auto.visible = _fixed_mode.is_empty()
	%Next.visible = _fixed_mode.is_empty()
	%Start.disabled = active
	%Start.visible = not active and (_career_seed == null or _game.phase != AutoMatch.Phase.FINAL)
	%Start.text = tr("PLAY AGAIN") if _game.phase == AutoMatch.Phase.FINAL else tr("START MATCH")
	%LiveControls.visible = active and not has_offer
	%Auto.disabled = _finishing or _game.phase != AutoMatch.Phase.READY
	%PauseResume.disabled = _finishing or _game.phase not in [AutoMatch.Phase.AUTO, AutoMatch.Phase.PAUSED]
	var paused := _game.phase == AutoMatch.Phase.PAUSED
	%PauseResume.visible = active and not has_offer
	%PauseResume.tooltip_text = tr("RESUME") if paused else tr("PAUSE")
	%PauseResume.accessibility_name = %PauseResume.tooltip_text
	%PauseResume.icon = Overlay.PLAY if paused else Overlay.PAUSE
	%MatchTitle.text = "오토 매치" if %Mode.selected == 0 else tr(MODE_LABELS[maxi(%Mode.selected, 0)])
	%Next.disabled = _finishing or not active or autoplay
	%Finish.disabled = _finishing or not active
	%Finish.text = "경기 처리 중…" if _finishing else "즉시 완료"
	%OfferFinish.disabled = _finishing or not active
	%OfferFinish.text = "즉시 완료"
	%AutoContinue.disabled = _finishing or not active
	%Back.disabled = _finishing
	%Speed.disabled = _finishing or not active
	%ChangeTactics.disabled = _finishing or _game.phase != AutoMatch.Phase.PAUSED
	%ChangeTactics.visible = active and not has_offer and _career_seed == null
	%Phase.visible = _finishing or has_offer or _game.phase != AutoMatch.Phase.AUTO
	%Phase.text = Presentation.status(_game.error_text) if _game.phase == AutoMatch.Phase.ERROR else tr(PHASE_LABELS[_game.phase])
	if _finishing:
		%Phase.text = tr("Finishing… (%d PA)") % _game.plate_appearances
	elif has_offer:
		%Phase.text = tr("Choose how to play this at bat")
	elif _game.phase == AutoMatch.Phase.FINAL and not _save_status.is_empty():
		%Phase.text = tr("Final · ") + _save_status


func _blocked() -> bool:
	return _suspended or _focus_lost or is_instance_valid(_batting_screen)


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_suspended = true
			_suspend_match_ui()
		NOTIFICATION_APPLICATION_RESUMED:
			_suspended = false
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_focus_lost = true
			_suspend_match_ui()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_focus_lost = false


func _suspend_match_ui() -> void:
	_timer.stop()
	if not is_instance_valid(_batting_screen):
		_game.pause()
	_finishing = false
	_game.stop_fast_finish()
	set_process(false)
	_refresh()


func _render_offer() -> void:
	var offer := _game.pending_offer()
	%Offer.visible = not _finishing and not offer.is_empty()
	if _finishing or offer.is_empty():
		return
	%TakeControl.disabled = not offer["can_take"]
	var before := _game.state()
	var id: String = before["batter_id"]
	var info: Dictionary = _game.signature_info(id)
	_signature_meter.visible = not info.is_empty()
	_signature_action.visible = not info.is_empty()
	_signature_debug.visible = OS.is_debug_build() and not info.is_empty()
	var charge: int = int(_game.signature_charge(id))
	if _signature_meter.value != charge:
		_signature_meter.value = charge
	var armed: bool = _game.signature_armed(id)
	_signature_action.text = "%s · %s" % [str(info.get("name", "필살기")), "발동 예약 완료" if armed else "발동"]
	_signature_action.disabled = armed or _signature_meter.value < 100 or not offer["can_take"] or _blocked()
	_signature_debug.disabled = armed or _signature_meter.value >= 100 or not offer["can_take"] or _blocked()
	var bases := PackedStringArray()
	for index in 3:
		if not before["bases"][index].is_empty():
			bases.append("%dB" % (index + 1))
	%OfferDetails.text = tr("BOTTOM %d · %d OUT · %s\nBATTER  %s\n%s") % [
		before["inning"], before["outs"], tr("Bases empty") if bases.is_empty() else tr("Runners ") + ", ".join(bases),
		tr(_game.player_name(before["batter_id"])), " / ".join(offer["reasons"].map(func(reason: String) -> String: return tr(reason)))]


func _arm_current_signature() -> void:
	if _finishing or _blocked() or _offer_action:
		return
	_game.arm_signature(str(_game.state().get("batter_id", "")))
	_render_offer()
	if _fixed_mode == "manual" and _game.signature_armed(str(_game.state().get("batter_id", ""))):
		_take_control()


func _fill_current_signature() -> void:
	if not OS.is_debug_build() or _finishing or _blocked() or _offer_action:
		return
	if _signature_debug.disabled or _game.pending_offer().is_empty():
		return
	_signature_debug.disabled = true
	_game.debug_fill_signature(str(_game.state().get("batter_id", "")))
	_render_offer()


func _take_control() -> void:
	if _finishing or _blocked():
		return
	if _fixed_mode == "manual" and _game.phase == AutoMatch.Phase.PAUSED:
		_game.resume()
	var request := _game.begin_direct()
	if request.is_empty():
		return
	_timer.stop()
	_batting_ticket = request["ticket"].duplicate()
	var screen := DirectMatch.instantiate()
	_batting_screen = screen
	screen.presentation = _director.direct_info(_game, _catalog)
	add_child(screen)
	screen.arm_live_signature = _game.arm_direct_signature
	screen.back_requested.connect(_close_batting)
	screen.auto_continue_requested.connect(_batting_auto_continue)
	screen.appearance_completed.connect(_complete_batting)
	request["continuous_batting"] = _fixed_mode == "manual"
	if not screen.setup_match(request):
		_game.cancel_direct(_batting_ticket)
		_game.pause()
		_close_batting()
		screen.queue_free()
		return
	$Layout.hide()


func _complete_batting(ticket: Dictionary, result_data: Dictionary) -> void:
	if ticket != _batting_ticket or not is_instance_valid(_batting_screen):
		return
	if _game.submit_direct(ticket, result_data):
		_batting_screen.set_meta("ux007_result_accepted", true)
		_batting_screen.show_settled_charge(_game.signature_charge(_batting_screen.batter_card_id()))
		_batting_ticket.clear()
		_refresh()
	else:
		_batting_screen.show_result_error(tr("Could not apply this at bat. Return to the match."))


func _close_batting() -> void:
	if not is_instance_valid(_batting_screen):
		return
	if not _batting_ticket.is_empty():
		_game.cancel_direct(_batting_ticket)
		if _fixed_mode == "manual":
			_game.pause()
	_batting_ticket.clear()
	_batting_screen.hide()
	_batting_screen = null
	$Layout.show()
	_refresh()
	_schedule()


func _batting_auto_continue(ticket: Dictionary) -> void:
	if ticket != _batting_ticket or not _game.cancel_direct(ticket):
		return
	_batting_ticket.clear()
	_game.continue_automatically()
	_close_batting()


func _continue_offer() -> void:
	if _finishing or _blocked() or _offer_action:
		return
	_offer_action = true
	_release_offer_action.call_deferred()
	if _fixed_mode == "manual" and _game.phase == AutoMatch.Phase.PAUSED:
		_game.resume()
	_game.continue_automatically()
	_refresh()
	_schedule()


func _release_offer_action() -> void:
	_offer_action = false


func _show_innings(state: Dictionary) -> void:
	var first := maxi(1, int(state["inning"]) - 8)
	var values := PackedStringArray([""])
	for inning in range(first, first + 9):
		values.append(str(inning))
	values.append(tr("R"))
	var earlier := PackedStringArray()
	for side in SIDES:
		var team := _game.team_state(side)
		var name := tr("AWAY") if side == Match.TeamSide.AWAY else tr("HOME")
		values.append(name)
		if first > 1:
			var scores := PackedStringArray()
			for inning in range(1, first):
				scores.append("%d:%d" % [inning, team["inning_runs"].get(inning, 0)])
			earlier.append(name + "  " + "  ".join(scores))
		for inning in range(first, first + 9):
			var unplayed: bool = inning > state["inning"] or (side == Match.TeamSide.HOME
				and inning == state["inning"] and state["half"] == Match.Half.TOP)
			values.append("–" if unplayed else str(team["inning_runs"].get(inning, 0)))
		values.append(str(_game.score(side)))
	for index in values.size():
		%Innings.get_child(index).text = values[index]
	%EarlierInnings.visible = first > 1
	%EarlierInnings.text = tr("Earlier innings") + "\n" + "\n".join(earlier)


## Names on both sides of the final score, the line score under the hero, and flat reward and record cards.
func _build_result_card() -> void:
	var hero: Control = %ResultRibbon.get_parent()
	hero.custom_minimum_size.y = 200
	for side in 2:
		var name := Label.new()
		name.name = "AwayName" if side == 0 else "HomeName"
		name.anchor_left = 0.0 if side == 0 else 0.68
		name.anchor_right = 0.32 if side == 0 else 1.0
		name.anchor_top = 0.42
		name.anchor_bottom = 0.92
		name.offset_left = 18
		name.offset_right = -18
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name.add_theme_font_override("font", Style.bold())
		name.add_theme_font_size_override("font_size", 20)
		name.add_theme_color_override("font_color", Style.ON_NAVY_MUTED if side == 0 else Style.ON_NAVY)
		name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hero.add_child(name)
		_result_names.append(name)
	%Result.add_theme_font_size_override("font_size", 30)
	%FinalScore.add_theme_font_size_override("font_size", 64)
	%FinalScore.add_theme_color_override("font_color", Style.ON_NAVY)
	var panel := PanelContainer.new()
	panel.name = "LineScorePanel"
	panel.add_theme_stylebox_override("panel", Style.flat(Style.NAVY_SOFT, 20, 16, 14))
	%BoxScore.add_child(panel)
	%BoxScore.move_child(panel, hero.get_index() + 1)
	_line_score = GridContainer.new()
	_line_score.name = "LineScore"
	_line_score.add_theme_constant_override("h_separation", 4)
	_line_score.add_theme_constant_override("v_separation", 8)
	panel.add_child(_line_score)
	%RewardPanel.add_theme_stylebox_override("panel", Style.flat(Style.NAVY_SOFT, 20, 22, 18))
	%MatchGold.add_theme_font_override("font", Style.bold())
	%MatchGold.add_theme_color_override("font_color", Color("#ffd977"))
	%MatchGrowth.add_theme_font_size_override("font_size", 20)
	%MatchGrowth.add_theme_color_override("font_color", Style.ON_NAVY)
	%Records.add_theme_font_size_override("font_size", 19)
	%Records.add_theme_color_override("font_color", Style.ON_NAVY_MUTED)
	%Records.add_theme_stylebox_override("normal", Style.flat(Style.NAVY_SOFT, 20, 22, 18))


## Innings played, then runs and hits, for both clubs (display only; read from the finished match state).
func _fill_line_score(state: Dictionary, away: Dictionary, home: Dictionary) -> void:
	for child in _line_score.get_children():
		_line_score.remove_child(child)
		child.queue_free()
	var innings := maxi(9, int(state["inning"]))
	_line_score.columns = innings + 3
	var cells := [""]
	for inning in range(1, innings + 1):
		cells.append(str(inning))
	cells.append_array(["R", "H"])
	for team in [away, home]:
		var side := Match.TeamSide.AWAY if team == away else Match.TeamSide.HOME
		cells.append(LeagueArt.monogram(str(team["name"])))
		for inning in range(1, innings + 1):
			var unplayed: bool = inning > int(state["inning"]) or (side == Match.TeamSide.HOME
				and inning == int(state["inning"]) and state["half"] == Match.Half.TOP)
			cells.append("–" if unplayed else str(team["inning_runs"].get(inning, 0)))
		var hits := 0
		for card_id in team["batting_order"]:
			hits += int(team["records"][card_id]["hits"])
		cells.append_array([str(_game.score(side)), str(hits)])
	var columns := innings + 3
	for index in cells.size():
		var column := index % columns
		var cell := Label.new()
		cell.text = cells[index]
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.custom_minimum_size.x = 52 if column == 0 else 0
		var heading := index < columns
		var total := column >= columns - 2
		cell.add_theme_font_size_override("font_size", 16 if heading else 20)
		cell.add_theme_color_override("font_color", Style.ON_NAVY_MUTED if heading or column == 0 else Style.ON_NAVY)
		if total or column == 0:
			cell.add_theme_font_override("font", Style.bold())
		if total and not heading:
			cell.add_theme_color_override("font_color", Color("#ffd977") if column == columns - 2 else Style.ON_NAVY)
		_line_score.add_child(cell)


func _team_records(team: Dictionary) -> String:
	var lines := PackedStringArray([tr(team["name"])])
	var hits := 0
	var homers := 0
	for card_id in team["batting_order"]:
		var batter: Dictionary = team["records"][card_id]
		hits += batter["hits"]
		homers += batter["home_runs"]
		lines.append("%s\n%s" % [tr(_game.player_name(card_id)),
			tr("PA %d · AB %d · H %d · HR %d · RBI %d · R %d · BB %d · K %d") % [
			batter["plate_appearances"], batter["at_bats"], batter["hits"],
			batter["home_runs"], batter["runs_batted_in"], batter["runs"], batter["walks"], batter["strikeouts"]
		]])
	lines.insert(1, tr("HITS %d   ·   HOME RUNS %d\nBATTERS") % [hits, homers])
	var pitcher: Dictionary = team["records"][team["pitcher_id"]]
	lines.append(tr("PITCHER · ") + tr(_game.player_name(team["pitcher_id"])))
	lines.append(tr("BF %d · OUT %d · H %d · HR %d · R %d · K %d") % [
		pitcher["batters_faced"], pitcher["outs_recorded"], pitcher["hits_allowed"],
		pitcher["home_runs_allowed"], pitcher["runs_allowed"], pitcher["strikeouts"]
	])
	return "\n".join(lines)


func show_save_status(message: String) -> void:
	_save_status = Presentation.status(message)
	_update_controls()


func show_career_save_status(message: String) -> void:
	# CareerStore and CareerScreen already produce the text shown to the player.
	_save_status = message
	_update_controls()


func show_match_growth(awards: Array) -> void:
	var lines := PackedStringArray()
	for award in awards:
		var line := "%s · +%d XP" % [tr(award["name"]), award["xp"]]
		if award["level"] > award["old_level"]:
			line += tr(" · LEVEL UP %d → %d") % [award["old_level"], award["level"]]
		lines.append(line)
	%MatchGrowth.text = tr("EXPERIENCE\n") + "\n".join(lines) if not lines.is_empty() \
		else tr("Experience will appear after a successful save.")


func show_match_gold(amount: int) -> void:
	%MatchGold.text = tr("GOLD  +%d · Saved") % amount if amount > 0 else tr("GOLD will appear after a successful save.")


func displayed_match_id() -> String:
	return _reported_match_id if _game.phase == AutoMatch.Phase.FINAL else ""
