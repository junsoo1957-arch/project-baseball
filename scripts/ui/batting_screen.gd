extends MarginContainer

const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Clubhouse := preload("res://scripts/ui/clubhouse_theme.gd")
const Style := preload("res://scripts/ui/career_style.gd")
const Hud := preload("res://scripts/ui/match/match_hud.gd")
const Presentation = preload("res://scripts/ui/presentation.gd")
const Overlay := preload("res://scripts/ui/match/match_overlay.gd")
const Kit := preload("res://scripts/ui/roster_kit.gd")

signal back_requested
signal appearance_completed(ticket: Dictionary, result_data: Dictionary)
signal auto_continue_requested(ticket: Dictionary)
signal batting_effect(event: Dictionary)

const Practice = preload("res://scripts/domain/batting_practice.gd")
const Club = preload("res://scripts/domain/club.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Stadium = preload("res://scripts/ui/stadium_art.gd")
const Field = preload("res://scripts/ui/batting_field.gd")
const Effect = preload("res://scripts/ui/batting_effect.gd")
const Growth = preload("res://scripts/domain/player_growth.gd")
const CutIn = preload("res://scripts/ui/match/highlight_overlay.gd")
const Palette = preload("res://scripts/ui/match/team_palette.gd")
## PB-ANIM-001: practice faces the usual test opponent's colours (display only).
const PRACTICE_OPPONENT := "test-silver-ridge"
## PB-ART-003: live matches use the same wide dome as the spectator stage, enlarged about home plate.
## PB-VISUAL-002: live matches play in the rendered dusk ballpark (was the wide dome, index 2).
const LIVE_STADIUM := Stadium.V2
const LIVE_ZOOM := 1.75

@export var live_only := false

var arm_live_signature: Callable
var _ability_armed := false
var clock: Callable = Time.get_ticks_usec
var _ticket: Dictionary = {}
var _config: Variant
var _game: Practice
var _batters: Array[Dictionary] = []
var _pitchers: Array[Dictionary] = []
var _request: Dictionary = {}
var _stats := {"pitches": 0, "swings": 0, "misses": 0, "contacts": 0,
	"perfect": 0, "hits": 0, "home_runs": 0, "appearances": 0}
var _pitch_start := 0
var _resolved_at := 0
var _auto_next := false
var _effect: Effect
var _preview_only := false

var _paused_at := -1
var _match_outs := -1
var _recorded := false
## PB-ART-003: display facts from the play screen before setup_match (kits, batter portrait). Never sent back.
var presentation: Dictionary = {}
var _cut_in: Control
var _leaving := false
var _club_id := ""
var _app_suspended := false
var _focus_lost := false
var _swing_busy := false
const PRACTICE_NEXT_DELAY := 1.25


func _ready() -> void:
	if live_only:
		# PB-VISUAL-002-R2: the park fills the screen; round back and pause icons, the compact glass score bar and
		# the round swing button (bottom right) float over it, as in the approved concept.
		%Dashboard.add_theme_stylebox_override("panel", Overlay.glass())
		%ActionDeck.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		for panel in [%PitchBadge, %ResultBadge]:
			panel.add_theme_stylebox_override("panel", Clubhouse.badge())
		for label in [%AwayScore, %HomeScore, %MatchContext, %Message, %PitchReadout]:
			label.add_theme_font_override("font", Style.bold())
		%MatchContext.add_theme_color_override("font_color", Style.ON_NAVY)
		%Players.add_theme_color_override("font_color", Style.ON_NAVY_MUTED)
		Overlay.round_button(%Swing, Overlay.SWING_BUTTON, null, 3)
		Overlay.round_button(%Back, Overlay.ICON_BUTTON, Overlay.BACK)
		Overlay.round_button(%Pause, Overlay.ICON_BUTTON, Overlay.PAUSE)
		for control in [%Next, %AutoContinue]:
			Overlay.pill(control)
		_caption(%Back, tr("CANCEL BATTING"))
		_caption(%Pause, tr("PAUSE"))
		%Play.resized.connect(_fit_overlay)
	else:
		_restyle_practice()
		# PB-GAMEPLAY-002-R1: practice holds the contact like a match (per result); off for comparison.
		for choice in [[-1, "Hitstop by result"], [0, "Hitstop off"]]:
			%HitstopChoice.add_item(tr(choice[1]))
			%HitstopChoice.set_item_metadata(%HitstopChoice.item_count - 1, choice[0])
		%HitstopChoice.select(0)
		for type in ["random"] + Practice.PITCH_TYPES:
			%Pitch.add_item(tr("RANDOM PITCH") if type == "random" else tr(type.to_upper()))
			%Pitch.set_item_metadata(%Pitch.item_count - 1, type)
		for level in Practice.DIFFICULTIES:
			%Difficulty.add_item(tr(level.capitalize()))
			%Difficulty.set_item_metadata(%Difficulty.item_count - 1, level)
		%Difficulty.select(1)
	%Swing.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	_effect = Effect.new()
	_effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	%Field.add_child(_effect)
	_effect.world_to_screen = %Field.screen_contact
	batting_effect.connect(_show_contact)
	if not live_only:
		for label in Stadium.LABELS:
			%StadiumChoice.add_item(tr(label))
		%StadiumChoice.select(Stadium.V2)
		%StadiumChoice.item_selected.connect(_select_stadium)
		for id in Effect.IDS:
			%Preset.add_item(tr(id))
	set_process(false)


## PB-UI-009: batting practice in the shared navy page look (header with the icon back button, glass setup and
## score panels, flat actions). Same nodes, unique names and connections as before; live matches keep R2's overlay.
func _restyle_practice() -> void:
	var page := Kit.page(self, "", false, Tokens.MAX_WIDTH)
	var header: HBoxContainer = page["header"]
	for generated in [header.get_node("Back"), header.get_node("Title")]:
		generated.free()
	Kit.back_button(%Back)
	%Back.size_flags_horizontal = Control.SIZE_FILL
	for node in [%Back, %Title]:
		node.reparent(header, false)
		node.owner = self
	Kit.text(%Title, 30, Color.WHITE, true)
	%Title.autowrap_mode = TextServer.AUTOWRAP_OFF
	%Title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	%Title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var layout: VBoxContainer = $Layout
	layout.reparent(page["body"], false)
	layout.owner = self
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var options: VBoxContainer = %Setup.get_child(0)
	var card := Kit.panel(16)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	%Setup.add_child(card)
	options.reparent(card, false)
	options.owner = self
	options.add_theme_constant_override("separation", 8)
	for label in [%BatterLabel, %PitcherLabel, %PitchLabel, %DifficultyLabel]:
		Kit.text(label, 19, Kit.MUTED, true)
	for choice in [%Batter, %Pitcher, %Pitch, %Difficulty, %HitstopChoice]:
		Kit.style_option(choice)
		choice.custom_minimum_size.y = 60
	Kit.text(%SetupStatus, 18, Kit.MUTED)
	Kit.paint(%Start, "Active", 68)
	%Dashboard.add_theme_stylebox_override("panel", Kit.glass(18, 12))
	Kit.text(%Players, 20, Color.WHITE, true)
	Kit.text(%Message, 20, Color.WHITE, true)
	Kit.paint(%Swing, "Active", 96)
	%Swing.add_theme_font_size_override("font_size", 30)
	for button in [%Next, %Pause]:
		Kit.paint(button, "Menu")
	Kit.paint(%AutoContinue, "Auto")
	Kit.text(%Stats, 18, Kit.MUTED)


func setup(club: Club, catalog: Catalog, growth: Growth) -> void:
	_config = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
	_club_id = club.club_id
	for id in club.card_ids():
		var card := club.find_card(id)
		var player := catalog.find_player(card.player_id)
		if player["role"] == "batter":
			_batters.append({"name": tr(str(player["name"])), "card_id": id, "player_id": card.player_id,
				"skills": growth.effective_skills(player, card.level, id, club.club_id)})
			%Batter.add_item(tr("%s · Lv %d · %s") % [tr(str(player["name"])), card.level, id.right(6)])
	for id in catalog.player_ids():
		var player := catalog.find_player(id)
		if player["role"] == "pitcher":
			_pitchers.append({"name": tr(str(player["name"])), "skills": player["skills"], "player_id": id})
			%Pitcher.add_item(tr(str(player["name"])))
	%Start.disabled = _batters.is_empty() or _pitchers.is_empty() or not Practice.valid_config(_config)
	if %Start.disabled:
		%SetupStatus.text = tr("Practice settings or players are unavailable.")


func setup_match(request: Dictionary) -> bool:
	if _game != null or request.get("ticket") is not Dictionary or request["ticket"].is_empty():
		return false
	_config = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
	_request = request.duplicate(true)
	_ticket = request["ticket"].duplicate()
	if not _new_appearance():
		return false
	var snapshot: Dictionary = request["match_state"]
	_match_outs = snapshot["outs"]
	if live_only:
		%AwayScore.text = str(snapshot["away_score"])
		%HomeScore.text = str(snapshot["home_score"])
		# PB-UI-007: same inning wording as the auto match score bar ("1회 말").
		%MatchContext.text = Overlay.inning_caption(Hud.inning_text(int(snapshot["inning"]), int(snapshot["half"]) != 0),
			int(snapshot["half"]) != 0)
	else:
		%Title.text = tr("LIVE BATTING")
		%MatchContext.text = tr("INNING %d %s · %d OUT\nAWAY %d : HOME %d · %s") % [
			snapshot["inning"], tr("TOP") if snapshot["half"] == 0 else tr("BOTTOM"),
			snapshot["outs"], snapshot["away_score"], snapshot["home_score"], tr(str(request["tactic"]).to_upper())]
	%LiveRunners.show_snapshot(snapshot["match_id"], 0, snapshot["bases"], snapshot.get("runner_labels", {}))
	%LiveRunners.show()
	%MatchContext.show()
	%Players.text = "%s  vs  %s" % [tr(request["batter_name"]), tr(request["pitcher_name"])]
	if not live_only:
		%Stats.hide()
		%Setup.hide()
	_caption(%Back, tr("CANCEL BATTING"))
	%AutoContinue.show()
	%Play.show()
	if live_only and not request.get("batter_ability", {}).is_empty():
		var ability: Dictionary = request["batter_ability"]
		%Signature.show()
		_ability_armed = request.get("armed", false)
		%Charge.value = request.get("charge", 0)
		%AbilityAction.text = str(ability["name"])
		Clubhouse.button(%AbilityAction, "Reward")
		if %Charge.value >= 100 and not _ability_armed:
			# PB-UI-007: a charged ability reads as the accent button with a soft glow (no gold rim).
			var glow := Style.flat(Style.ACCENT, 16, 16, 8)
			glow.shadow_color = Color(Style.ACCENT, 0.55)
			glow.shadow_size = 6
			for style in ["normal", "hover"]:
				%AbilityAction.add_theme_stylebox_override(style, glow)
			%AbilityAction.add_theme_color_override("font_color", Style.ON_NAVY)
			%AbilityAction.add_theme_color_override("font_hover_color", Style.ON_NAVY)
		%AbilityAction.pressed.connect(_activate_signature)
	if live_only and _ability_armed:
		_set_ability_art(request["batter_ability"])
		%AbilityAction.text = "발동 중"
	var abilities: Array = request.get("signature_abilities", [])
	if not abilities.is_empty():
		_ability_banner(abilities)
	_dress_venue()
	_next()
	return true


func _dress_venue() -> void:
	if presentation.is_empty():
		return
	%Field.set_venue(LIVE_STADIUM, LIVE_ZOOM)
	%Field.dress(presentation.get("kit", {}), presentation.get("defense", {}))
	%Field.set_pitcher(str(presentation.get("defense", {}).get("pitcher_player_id", "")), presentation.get("defense", {}))
	%Field.set_batter(str(presentation.get("player_id", "")), presentation.get("kit", {}))
	_cut_in = CutIn.new()
	_cut_in.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	%Field.add_child(_cut_in)


func batter_card_id() -> String:
	return _request.get("card_id", "")


func show_settled_charge(charge: int) -> void:
	if live_only and %Signature.visible:
		%Charge.value = charge
		if _ability_armed:
			%AbilityAction.text = "발동 완료"


func _set_ability_art(ability: Dictionary) -> void:
	var themes := {"fire": "FIRE", "lightning": "LIGHTNING", "gold": "GOLDEN",
		"shadow": "ENERGY", "ice": "ICE", "wind": "ENERGY"}
	_effect.preset_id = themes.get(ability.get("theme"), "DEFAULT")


func _ability_banner(abilities: Array) -> void:
	var banner := preload("res://scripts/ui/signature_banner.gd").new()
	%Field.add_child(banner)
	banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	banner.offset_top = 48
	banner.offset_bottom = 112
	banner.z_index = 10
	banner.show_abilities(abilities, Presentation.current().options["effects"])
	banner.visibility_changed.connect(func():
		if not banner.visible:
			banner.queue_free())


func _activate_signature() -> void:
	if not live_only or _ability_armed or _leaving or _paused_at >= 0 or _app_suspended or _focus_lost or not arm_live_signature.is_valid():
		return
	# Refresh the pitch clock at tap time, including an expired pitch between render frames.
	_game.advance(_seconds(int(clock.call()) - _pitch_start))
	if _game.phase not in [Practice.Phase.PREPARING, Practice.Phase.FLIGHT]:
		return
	var activation: Dictionary = arm_live_signature.call(_ticket)
	if activation.is_empty() or not _game.apply_signature_skills(activation["skills"]):
		return
	_ability_armed = true
	%AbilityAction.disabled = true
	%AbilityAction.text = "발동 중"
	_set_ability_art(activation["ability"])
	_ability_banner([activation["ability"]])


func _start() -> void:
	if %Start.disabled or _game != null or _app_suspended or _focus_lost:
		return
	%Field.hitstop_ms = int(%HitstopChoice.get_selected_metadata())
	var batter: Dictionary = _batters[%Batter.selected]
	var pitcher: Dictionary = _pitchers[%Pitcher.selected]
	_request = {"card_id": batter["card_id"], "batter_skills": batter["skills"],
		"pitcher_skills": pitcher["skills"], "pitch_type": %Pitch.get_selected_metadata(),
		"difficulty": %Difficulty.get_selected_metadata()}
	%Players.text = "%s  vs  %s" % [tr(str(batter["name"])), tr(str(pitcher["name"]))]
	if not _new_appearance():
		%SetupStatus.text = tr("Unable to start this practice session.")
		return
	%Setup.hide()
	%Play.show()
	_dress_practice(batter, pitcher)
	_next()


## PB-ANIM-001: practice uses the match's live view: the same pitcher, catcher and the selected card's own
## character batter in club colours, at the chosen park. Display only. PB-INTEGRATION-007: the selected pitcher's
## 2.5D look and motion in the opponent's colours.
func _dress_practice(batter: Dictionary, pitcher: Dictionary = {}) -> void:
	var kits := Palette.match_kits(_club_id, true, PRACTICE_OPPONENT, false)
	%Field.set_venue(%StadiumChoice.selected, LIVE_ZOOM)
	%Field.dress(kits["home"], kits["away"])
	%Field.set_pitcher(str(pitcher.get("player_id", "")), kits["away"])
	%Field.set_batter(str(batter.get("player_id", "")), kits["home"])


func _new_appearance() -> bool:
	var game := Practice.new()
	if not game.begin(_config, _request):
		return false
	_game = game
	return true


func _next() -> void:
	if _game == null or _paused_at >= 0 or _app_suspended or _focus_lost or _leaving:
		return
	if not _ticket.is_empty() and _game.phase == Practice.Phase.COMPLETE:
		return
	if _game.phase == Practice.Phase.COMPLETE and not _new_appearance():
		return
	if not _game.next_pitch():
		return
	_recorded = false
	_effect.clear()
	_pitch_start = int(clock.call())
	%Field.begin_pitch(_auto_next)
	_auto_next = false
	%Message.remove_theme_color_override("font_color")
	if live_only:
		%ResultBadge.hide()
		%PitchReadout.text = tr(_game.pitch["type"].to_upper()) + "\n" + tr("Pitch preparing")
	else:
		%Message.text = tr("%s · Pitcher preparing") % tr(_game.pitch["type"].to_upper())
	_render(0.0, 0.0)
	set_process(true)


func _process(_delta: float) -> void:
	if _game == null or _leaving or _paused_at >= 0 or _app_suspended or _focus_lost:
		set_process(false)
		return
	var now := int(clock.call())
	var elapsed := _seconds(now - _pitch_start)
	_game.advance(elapsed)
	_record(now)
	var feedback := _seconds(now - _resolved_at) if _recorded else 0.0
	var next_at := _auto_next_delay()
	%Field.next_pitch_in = maxf(0.0, next_at - feedback) if _recorded and next_at >= 0 else -1.0
	_render(elapsed, feedback)
	if _recorded:
		if _ticket.is_empty() and not _preview_only:
			if feedback >= PRACTICE_NEXT_DELAY:
				_auto_next = true
				_next()
				if _recorded:
					set_process(false)
		elif bool(_request.get("continuous_batting", false)) and not _ticket.is_empty():
			if feedback >= maxf(PRACTICE_NEXT_DELAY, _ceremony_seconds()):
				if _game.phase == Practice.Phase.COMPLETE:
					if bool(get_meta("ux007_result_accepted", false)):
						_back()
					else:
						set_process(false)
				else:
					_auto_next = true
					_next()
					if _recorded:
						set_process(false)
		elif feedback >= maxf(0.75, _ceremony_seconds()):
			set_process(false)


## PB-ANIM-001: feedback seconds at which _process starts the next pitch by itself, or -1. The pitcher's next
## windup is drawn ahead of it; the delays themselves are unchanged.
func _auto_next_delay() -> float:
	if _ticket.is_empty() and not _preview_only:
		return PRACTICE_NEXT_DELAY
	if bool(_request.get("continuous_batting", false)) and not _ticket.is_empty() and _game.phase != Practice.Phase.COMPLETE:
		return maxf(PRACTICE_NEXT_DELAY, _ceremony_seconds())
	return -1.0


## PB-CHAR-ASSET-002: a home run keeps the screen for the batter's ceremony and cut-in. Display only: the result is
## already recorded and submitted; only the wait before the next step grows.
func _ceremony_seconds() -> float:
	if not live_only or _game == null or _game.last.get("outcome") != "home_run" or not Presentation.current().options["effects"]:
		return 0.0
	return %Field.ceremony_seconds()


func _swing() -> void:
	if _game == null or _swing_busy or _recorded or _paused_at >= 0 or _app_suspended or _focus_lost or _leaving:
		return
	_swing_busy = true
	%Swing.disabled = true
	var now := int(clock.call())
	var elapsed := _seconds(now - _pitch_start)
	_game.swing(elapsed)
	_record(now)
	if not _leaving and not is_queued_for_deletion():
		_render(elapsed, 0.0)
	_swing_busy = false


func _record(now: int) -> void:
	if _recorded or _game.last.is_empty():
		return
	_recorded = true
	_resolved_at = now
	var pitch_result := _game.last
	var timing: String = pitch_result["timing"]
	var kind: String = pitch_result["kind"]
	var outcome: String = pitch_result["outcome"]
	if kind == "swinging_strike":
		Presentation.current().play("miss")
		# PB-GAMEPLAY-002-R1: a light tick for the swing and miss (none at the weak level).
		Presentation.current().haptic("whiff", "practice" if _ticket.is_empty() else "direct", "pitch-%d" % _pitch_start)
	var highlight := Color("#ffd175") if outcome == "home_run" else Color("#ffac92") if kind in ["foul", "swinging_strike"] or outcome == "strikeout" else Color("#a3f4cf") if outcome in ["single", "double", "triple"] else Color.WHITE
	%Message.add_theme_color_override("font_color", highlight)
	if live_only:
		%ResultBadge.add_theme_stylebox_override("panel", Clubhouse.badge(highlight if highlight != Color.WHITE else Color(0, 0, 0, 0)))
	_stats["pitches"] += 1
	_stats["swings"] += int(not timing.is_empty())
	_stats["misses"] += int(kind == "swinging_strike")
	var made_contact := kind in ["foul", "ball_in_play"]
	_stats["contacts"] += int(made_contact)
	_stats["perfect"] += int(timing == "perfect" and kind != "swinging_strike")
	_stats["hits"] += int(outcome in ["single", "double", "triple", "home_run"])
	_stats["home_runs"] += int(outcome == "home_run")
	_stats["appearances"] += int(not outcome.is_empty())
	%Message.text = result_line(pitch_result)
	if live_only:
		%ResultBadge.show()
	else:
		_update_stats()
	_effect.haptic_context = "practice" if _ticket.is_empty() else "direct"
	batting_effect.emit({"kind": kind, "timing": timing, "outcome": outcome,
		"contact_at": pitch_result.get("contact_at", Vector2.ZERO),
		"flight_time": pitch_result.get("flight_time", 0.0), "ticket": _ticket.duplicate(),
		"event_id": "pitch-%d" % _pitch_start})
	if not _ticket.is_empty() and _game.phase == Practice.Phase.COMPLETE:
		%AutoContinue.hide()
		_caption(%Back, tr("RETURN TO MATCH"))
		appearance_completed.emit(_ticket.duplicate(), _game.result())


func _render(elapsed: float, feedback: float) -> void:
	var flying := _game.phase == Practice.Phase.FLIGHT
	if live_only and %Signature.visible:
		%AbilityAction.disabled = _ability_armed or %Charge.value < 100 or _paused_at >= 0 or _game.phase not in [Practice.Phase.PREPARING, Practice.Phase.FLIGHT]
	%Swing.disabled = not flying or _paused_at >= 0
	%Next.visible = not bool(_request.get("continuous_batting", false)) and (_ticket.is_empty() or _game.phase != Practice.Phase.COMPLETE)
	%Next.disabled = not _recorded or _paused_at >= 0
	%Next.text = tr("NEXT AT BAT") if _game.phase == Practice.Phase.COMPLETE else tr("NEXT PITCH")
	var count_key := "%d:%d:%d" % [_game.balls, _game.strikes, _match_outs]
	if str(%Count.get_meta("qa006_count_key", "")) != count_key:
		%Count.set_meta("qa006_count_key", count_key)
		_refresh_count_lights()
	if flying:
		var pitch_text := "%s\n%d km/h" % [tr(_game.pitch["type"].to_upper()), _game.pitch["speed_kmh"]]
		if live_only:
			if %PitchReadout.text != pitch_text:
				%PitchReadout.text = pitch_text
		else:
			var message := tr("%s · %d km/h") % [tr(_game.pitch["type"].to_upper()), _game.pitch["speed_kmh"]]
			if %Message.text != message:
				%Message.remove_theme_color_override("font_color")
				%Message.text = message
	var animate_swing: bool = _recorded and not _game.last["timing"].is_empty()
	%Field.visual_shake = _effect.shake()
	%Field.visual_zoom = _effect.camera_scale()
	%Field.render(_game, elapsed, feedback, feedback if animate_swing else -1.0)


## Live batting shows back and pause as round icons (the caption becomes the tooltip and accessible name);
## practice keeps text buttons.
func _caption(button: Button, caption: String) -> void:
	if not live_only or button not in [%Back, %Pause]:
		button.text = caption
		return
	button.text = ""
	button.tooltip_text = caption
	button.accessibility_name = caption
	if button == %Pause:
		button.icon = Overlay.PLAY if caption == tr("RESUME") else Overlay.PAUSE


## PB-VISUAL-002-R2: the score bar keeps the concept width on wide screens; the swing button scales down on small ones.
func _fit_overlay() -> void:
	var area: Vector2 = %Play.size
	%Dashboard.custom_minimum_size.x = minf(area.x - 28.0, Overlay.SCORE_BAR_WIDTH)
	var diameter := clampf(minf(area.x * 0.34, area.y * 0.3), 96.0, Overlay.SWING_BUTTON)
	if not is_equal_approx(%Swing.custom_minimum_size.x, diameter):
		Overlay.round_button(%Swing, diameter, null, 3)
		%Swing.add_theme_font_size_override("font_size", int(diameter * 0.24))


func _refresh_count_lights() -> void:
	var indicators := PackedStringArray([
		_count_lights("B", _game.balls, 4, "#72efad"),
		_count_lights("S", _game.strikes, 3, "#ffd56f")])
	if _match_outs >= 0:
		indicators.append(_count_lights("O", _match_outs, 3, "#ff9f99"))
	%Count.text = "   ".join(indicators)
	%Count.accessibility_name = tr("%d BALL  ·  %d STRIKE") % [_game.balls, _game.strikes]
	if _match_outs >= 0:
		%Count.accessibility_name += " · " + tr("Outs: %d") % _match_outs


static func _count_lights(key: String, count: int, maximum: int, tint: String) -> String:
	return "[color=%s]%s %s[/color][color=#93a9c4]%s[/color]" % [
		tint, key, "●".repeat(count), "○".repeat(maxi(0, maximum - count))]


func _update_stats() -> void:
	var success := 100.0 * float(_stats["contacts"]) / maxi(_stats["swings"], 1)
	%Stats.text = tr("%d Pitches  ·  %d Swings  ·  %d Misses\n%d Contacts  ·  %d Perfect  ·  %.1f%% Contact\n%d Hits  ·  %d HR  ·  %d At bats finished") % [
		_stats["pitches"], _stats["swings"], _stats["misses"], _stats["contacts"],
		_stats["perfect"], success, _stats["hits"], _stats["home_runs"], _stats["appearances"]]


func _toggle_pause() -> void:
	if _game == null or _app_suspended or _focus_lost or _leaving:
		return
	if _paused_at < 0:
		_pause()
	else:
		var gap := int(clock.call()) - _paused_at
		_pitch_start += gap
		_resolved_at += gap
		_paused_at = -1
		_game.set_paused(false)
		_effect.set_process(_effect._duration > 0.0)
		_caption(%Pause, tr("PAUSE"))
		set_process(true)


func _pause() -> void:
	if _game == null or _paused_at >= 0:
		return
	_paused_at = int(clock.call())
	_game.set_paused(true)
	if live_only:
		%AbilityAction.disabled = true
	_effect.set_process(false)
	_caption(%Pause, tr("RESUME"))
	%Swing.disabled = true
	%Next.disabled = true
	set_process(false)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_app_suspended = true
			_pause()
		NOTIFICATION_APPLICATION_RESUMED:
			_app_suspended = false
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_focus_lost = true
			_pause()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_focus_lost = false


func _auto_continue() -> void:
	if _ticket.is_empty() or _leaving or _app_suspended or _focus_lost or _game.phase == Practice.Phase.COMPLETE:
		return
	_leaving = true
	set_process(false)
	_game.cancel()
	auto_continue_requested.emit(_ticket.duplicate())
	queue_free()


func show_result_error(message: String) -> void:
	%Message.text = message
	if live_only:
		%ResultBadge.show()


func _back() -> void:
	if _leaving or _app_suspended or _focus_lost:
		return
	_leaving = true
	set_process(false)
	if _game != null:
		_game.cancel()
	back_requested.emit()
	queue_free()


func _exit_tree() -> void:
	if _game != null:
		_game.cancel()


static func _seconds(usec: int) -> float:
	return float(usec) / 1000000.0


## PB-GAMEPLAY-002-R1: what the player reads after a pitch: the result in plain words, then how the timing felt
## when there was a swing ("2루타 · 타이밍 완벽", "헛스윙 · 너무 빠름", "볼"). Reads the decided result only.
const RESULT_WORDS := {"single": "Base hit", "double": "Two-base hit", "triple": "Three-base hit",
	"home_run": "Home run!", "out": "Out", "walk": "Walk"}
const TIMING_WORDS := {"perfect": "Right on time", "early": "A bit early", "late": "A bit late",
	"too_early": "Way early", "too_late": "Way late"}


static func result_line(event: Dictionary) -> String:
	var kind: String = event.get("kind", "")
	var outcome: String = event.get("outcome", "")
	var timing: String = event.get("timing", "")
	var main := ""
	match kind:
		"ball_in_play":
			main = RESULT_WORDS.get(outcome, "Out")
		"foul":
			main = "Foul ball"
		"swinging_strike":
			main = "Strikeout swinging" if outcome == "strikeout" else "Swing and miss"
		"called_strike":
			main = "Strikeout looking" if outcome == "strikeout" else "Strike"
		_:
			main = "Walk" if outcome == "walk" else "Ball"
	var line := Presentation.phrase(main)
	if TIMING_WORDS.has(timing) and outcome != "home_run":
		line += "  ·  " + Presentation.phrase(TIMING_WORDS[timing])
	return line


static func _label(value: String) -> String:
	return Presentation.phrase(value.replace("_", " ").to_upper())



func _show_contact(event: Dictionary) -> void:
	if event["kind"] not in ["ball_in_play", "foul"]:
		return
	if _preview_only or _recorded:
		_effect.show_contact(event, %Field.contact_position(event))
	if _cut_in != null and _recorded and event.get("outcome") == "home_run" and Presentation.current().options["effects"]:
		var bases: Array = _request.get("match_state", {}).get("bases", [])
		var runs := 1 + bases.filter(func(runner: String) -> bool: return not runner.is_empty()).size()
		var info := presentation.duplicate()
		info["home_runs"] = int(info.get("home_runs", 0)) + 1
		info["cut_in_art"] = %Field.batter_cut_in_art()
		_cut_in.play({"kind": "home_run", "outcome": "home_run", "cut_in": true, "motion": 2.08, "hold": 2.8,
			"runs": runs, "half": int(_request.get("match_state", {}).get("half", 1))}, info)



func show_effect_preview() -> void:
	_preview_only = true
	%Title.text = tr("Effect presets")
	%Setup.hide()
	%Play.show()
	%PresetRow.show()
	%Players.hide()
	%Dashboard.hide()
	%Controls.hide()
	%Swing.hide()
	%Stats.hide()
	%Message.hide()


func _select_stadium(index: int) -> void:
	%Field.set_venue(index, LIVE_ZOOM)
	_effect.clear()
	%Field.queue_redraw()


func _preview_effect(home_run: bool) -> void:
	if not _preview_only:
		return
	_effect.preset_id = Effect.IDS[%Preset.selected]
	_show_contact({"kind": "ball_in_play", "timing": "perfect",
		"outcome": "home_run" if home_run else "single", "contact_at": Vector2.ZERO})



func _preview_perfect() -> void:
	_preview_effect(false)


func _preview_homer() -> void:
	_preview_effect(true)
