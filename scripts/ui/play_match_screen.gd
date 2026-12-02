extends MarginContainer

signal back_requested
signal match_completed(result: Dictionary, participants: PackedStringArray)

const BattingScreen = preload("res://scenes/batting/batting_screen.tscn")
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

var _offer_action := false
var _intervention: Variant
var _batting_screen: Control
var _batting_ticket: Dictionary = {}
var _suspended := false
var _focus_lost := false
var _finishing := false
var _reported_match_id := ""
var _save_status := ""
var _game := AutoMatch.new()
var _home: Club
var _away: Club
var _catalog: Catalog
var _rules: Variant
var _probabilities: Variant
var _schema: Variant

@onready var _timer: Timer = %PlayTimer


func setup(home: Club, away: Club, catalog: Catalog, growth: Growth = null,
		tactics: Tactics = null, home_tactic: String = Tactics.DEFAULT) -> void:
	_game = AutoMatch.new(growth, tactics, home_tactic)
	var popup: PopupMenu = %ChangeTactics.get_popup()
	for index in Tactics.PROFILES.size():
		popup.add_item(Tactics.PROFILES[index].to_upper(), index)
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
	%Score.text = "%s  ·  %s" % [_away.club_name, _home.club_name]
	_update_controls()


func _ready() -> void:
	for label in MODE_LABELS:
		%Mode.add_item(label)
	for speed in SPEEDS:
		%Speed.add_item("%d× speed" % speed)
	visibility_changed.connect(_stop_when_hidden)
	set_process(false)


func _read_json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _start() -> void:
	if _game.is_active() or _blocked():
		return
	_timer.stop()
	_save_status = ""
	_game.start_match(_home, _away, _catalog, _rules, _probabilities, _schema, null,
		AutoMatch.MODES[%Mode.selected], _intervention)
	%Body.scroll_vertical = 0
	_refresh()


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


func _set_speed(index: int) -> void:
	if index >= 0 and index < SPEEDS.size() and _game.set_speed(SPEEDS[index]):
		_schedule()


func _schedule() -> void:
	_timer.stop()
	if _game.phase == AutoMatch.Phase.AUTO and is_visible_in_tree() \
			and not _blocked() and _game.pending_offer().is_empty():
		_timer.start(_game.tick_seconds())
	_update_controls()


func _on_timeout() -> void:
	if _finishing or _blocked() or not is_visible_in_tree():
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
	set_process(true)
	_update_controls()


func _process(_delta: float) -> void:
	var deadline := Time.get_ticks_usec() + FAST_FINISH_BUDGET_USEC
	while _game.is_active() and Time.get_ticks_usec() < deadline:
		if not _game.next_at_bat():
			break
	if not _game.is_active():
		_finishing = false
		_game.stop_fast_finish()
		set_process(false)
	_refresh()


func _stop_when_hidden() -> void:
	if not is_visible_in_tree():
		_timer.stop()
		_game.pause()
		_finishing = false
		_game.stop_fast_finish()
		set_process(false)


func _back() -> void:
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
	%Score.text = "AWAY  %s   %d\nHOME  %s   %d" % [
		away["name"], _game.score(Match.TeamSide.AWAY), home["name"], _game.score(Match.TeamSide.HOME)
	]
	%Innings.text = _inning_scores(state)
	var tactics := _game.team_tactics(Match.TeamSide.HOME)
	var away_tactics := _game.team_tactics(Match.TeamSide.AWAY)
	%TacticsStatus.text = "OFFENSE · HOME %s / AWAY %s" % [
		tactics["active"].to_upper(), away_tactics["active"].to_upper()]
	var final := _game.phase == AutoMatch.Phase.FINAL
	%Live.visible = not final
	%BoxScore.visible = final
	if final:
		var id: String = state["match_id"]
		if id != _reported_match_id:
			_reported_match_id = id
			match_completed.emit({"match_id": id, "opponent": away["name"], "result": _game.result(),
				"runs_for": _game.score(Match.TeamSide.HOME), "runs_against": _game.score(Match.TeamSide.AWAY)},
				_game.completed_home_participants())
		%Result.text = _game.result()
		%TacticsStatus.text = "HOME TACTICS · %s → %s · %d changes\nAWAY TACTICS · %s → %s · %d changes" % [
			tactics["start"].to_upper(), tactics["active"].to_upper(), tactics["changes"],
			away_tactics["start"].to_upper(), away_tactics["active"].to_upper(), away_tactics["changes"]]
		%Records.text = _team_records(away) + "\n\n" + _team_records(home)
		%Body.scroll_vertical = 0
		return

	var half := "TOP" if state["half"] == Match.Half.TOP else "BOTTOM"
	%Situation.text = "INNING %d   /   %s   /   %d OUT" % [state["inning"], half, state["outs"]]
	var labels := [%FirstBase, %SecondBase, %ThirdBase]
	for index in labels.size():
		var runner: String = state["bases"][index]
		labels[index].text = ("◇ %dB" % (index + 1)) if runner.is_empty() \
			else ("◆ %dB\n%s" % [index + 1, _game.player_name(runner)])
	%Players.text = "BATTER   %s\nPITCHER   %s" % [
		_game.player_name(state["batter_id"]), _game.player_name(state["pitcher_id"])
	]
	var lines := PackedStringArray()
	for event in _game.recent_events():
		if event.get("kind") == "tactics":
			var team := "HOME" if event["side"] == Match.TeamSide.HOME else "AWAY"
			lines.append("%s TACTICS · %s → %s" % [team, event["from"].to_upper(), event["to"].to_upper()])
			continue
		var short_half := "T" if event["half"] == Match.Half.TOP else "B"
		lines.append("%d%s   %s · %s%s" % [
			event["inning"], short_half, _game.player_name(event["batter_id"]),
			event["outcome"].capitalize() + (" · BATTED" if event.get("source") == "direct" else ""), " · %d R" % event["runs"] if event["runs"] > 0 else ""
		])
	%Log.text = "\n".join(lines)


func _update_controls() -> void:
	var active := _game.is_active()
	var autoplay := _game.phase == AutoMatch.Phase.AUTO
	var has_offer := not _game.pending_offer().is_empty()
	%Mode.visible = not active
	%Start.disabled = active
	%Start.visible = not active
	%Start.text = "PLAY AGAIN" if _game.phase == AutoMatch.Phase.FINAL else "START MATCH"
	%LiveControls.visible = active and not has_offer
	%Auto.disabled = _finishing or _game.phase != AutoMatch.Phase.READY
	%PauseResume.disabled = _finishing or _game.phase not in [AutoMatch.Phase.AUTO, AutoMatch.Phase.PAUSED]
	%PauseResume.text = "RESUME" if _game.phase == AutoMatch.Phase.PAUSED else "PAUSE"
	%Next.disabled = _finishing or not active or autoplay
	%Finish.disabled = _finishing or not active
	%ChangeTactics.disabled = _finishing or _game.phase != AutoMatch.Phase.PAUSED
	%Phase.text = _game.error_text if _game.phase == AutoMatch.Phase.ERROR else PHASE_LABELS[_game.phase]
	if _finishing:
		%Phase.text = "Finishing… (%d PA)" % _game.plate_appearances
	elif has_offer:
		%Phase.text = "Choose how to play this at bat"
	elif _game.phase == AutoMatch.Phase.FINAL and not _save_status.is_empty():
		%Phase.text = "Final · " + _save_status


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
	%Offer.visible = not offer.is_empty()
	if offer.is_empty():
		return
	%TakeControl.disabled = not offer["can_take"]
	var before := _game.state()
	var bases := PackedStringArray()
	for index in 3:
		if not before["bases"][index].is_empty():
			bases.append("%dB" % (index + 1))
	%OfferDetails.text = "BOTTOM %d · %d OUT · %s\nBATTER  %s\n%s" % [
		before["inning"], before["outs"], "Bases empty" if bases.is_empty() else "Runners " + ", ".join(bases),
		_game.player_name(before["batter_id"]), " / ".join(offer["reasons"])]


func _take_control() -> void:
	if _finishing or _blocked():
		return
	var request := _game.begin_direct()
	if request.is_empty():
		return
	_timer.stop()
	_batting_ticket = request["ticket"].duplicate()
	var screen := BattingScreen.instantiate()
	_batting_screen = screen
	add_child(screen)
	screen.back_requested.connect(_close_batting)
	screen.auto_continue_requested.connect(_batting_auto_continue)
	screen.appearance_completed.connect(_complete_batting)
	if not screen.setup_match(request):
		_close_batting()
		screen.queue_free()
		return
	$Layout.hide()


func _complete_batting(ticket: Dictionary, result_data: Dictionary) -> void:
	if ticket != _batting_ticket or not is_instance_valid(_batting_screen):
		return
	if _game.submit_direct(ticket, result_data):
		_batting_ticket.clear()
		_refresh()
	else:
		_batting_screen.show_result_error("Could not apply this at bat. Return to the match.")


func _close_batting() -> void:
	if not is_instance_valid(_batting_screen):
		return
	if not _batting_ticket.is_empty():
		_game.cancel_direct(_batting_ticket)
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
	_game.continue_automatically()
	_refresh()
	_schedule()


func _release_offer_action() -> void:
	_offer_action = false


func _inning_scores(state: Dictionary) -> String:
	var rows := PackedStringArray()
	for side in SIDES:
		var team := _game.team_state(side)
		var scores := PackedStringArray()
		for inning in range(1, state["inning"] + 1):
			var pending: bool = side == Match.TeamSide.HOME and inning == state["inning"] \
				and state["half"] == Match.Half.TOP
			var value := "—" if pending else str(team["inning_runs"].get(inning, 0))
			scores.append("%d:%s" % [inning, value])
		rows.append(("AWAY" if side == Match.TeamSide.AWAY else "HOME") + "   " + "  ".join(scores))
	return "\n".join(rows)


func _team_records(team: Dictionary) -> String:
	var lines := PackedStringArray([team["name"]])
	var hits := 0
	var homers := 0
	for card_id in team["batting_order"]:
		var batter: Dictionary = team["records"][card_id]
		hits += batter["hits"]
		homers += batter["home_runs"]
		lines.append("%s\nPA %d · AB %d · H %d · HR %d · RBI %d · R %d · BB %d · K %d" % [
			_game.player_name(card_id), batter["plate_appearances"], batter["at_bats"], batter["hits"],
			batter["home_runs"], batter["runs_batted_in"], batter["runs"], batter["walks"], batter["strikeouts"]
		])
	lines.insert(1, "HITS %d   ·   HOME RUNS %d\nBATTERS" % [hits, homers])
	var pitcher: Dictionary = team["records"][team["pitcher_id"]]
	lines.append("PITCHER · " + _game.player_name(team["pitcher_id"]))
	lines.append("BF %d · OUT %d · H %d · HR %d · R %d · K %d" % [
		pitcher["batters_faced"], pitcher["outs_recorded"], pitcher["hits_allowed"],
		pitcher["home_runs_allowed"], pitcher["runs_allowed"], pitcher["strikeouts"]
	])
	return "\n".join(lines)


func show_save_status(message: String) -> void:
	_save_status = message
	_update_controls()


func show_match_growth(awards: Array) -> void:
	var lines := PackedStringArray()
	for award in awards:
		var line := "%s · +%d XP" % [award["name"], award["xp"]]
		if award["level"] > award["old_level"]:
			line += " · LEVEL UP %d → %d" % [award["old_level"], award["level"]]
		lines.append(line)
	%MatchGrowth.text = "EXPERIENCE\n" + "\n".join(lines) if not lines.is_empty() \
		else "Experience will appear after a successful save."


func show_match_gold(amount: int) -> void:
	%MatchGold.text = "GOLD  +%d · Saved" % amount if amount > 0 else "GOLD will appear after a successful save."


func displayed_match_id() -> String:
	return _reported_match_id if _game.phase == AutoMatch.Phase.FINAL else ""
