extends MarginContainer

signal back_requested
signal appearance_completed(ticket: Dictionary, result_data: Dictionary)
signal auto_continue_requested(ticket: Dictionary)
signal batting_effect(event: Dictionary)

const Practice = preload("res://scripts/domain/batting_practice.gd")
const Club = preload("res://scripts/domain/club.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const CONTACT_SOUND = preload("res://assets/audio/bat_contact.wav")
const Growth = preload("res://scripts/domain/player_growth.gd")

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
var _contact_audio: AudioStreamPlayer
var _paused_at := -1
var _recorded := false
var _leaving := false
var _app_suspended := false
var _focus_lost := false


func _ready() -> void:
	for type in ["random"] + Practice.PITCH_TYPES:
		%Pitch.add_item("RANDOM PITCH" if type == "random" else type.to_upper())
		%Pitch.set_item_metadata(%Pitch.item_count - 1, type)
	for level in Practice.DIFFICULTIES:
		%Difficulty.add_item(level.capitalize())
		%Difficulty.set_item_metadata(%Difficulty.item_count - 1, level)
	%Difficulty.select(1)
	%Swing.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	_contact_audio = AudioStreamPlayer.new()
	_contact_audio.stream = CONTACT_SOUND
	_contact_audio.volume_db = -9.0
	add_child(_contact_audio)
	set_process(false)
	resized.connect(_safe_area)
	_safe_area.call_deferred()


func setup(club: Club, catalog: Catalog, growth: Growth) -> void:
	_config = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
	for id in club.card_ids():
		var card := club.find_card(id)
		var player := catalog.find_player(card.player_id)
		if player["role"] == "batter":
			_batters.append({"name": player["name"], "card_id": id,
				"skills": growth.effective_skills(player, card.level)})
			%Batter.add_item("%s · Lv %d · %s" % [player["name"], card.level, id.right(6)])
	for id in catalog.player_ids():
		var player := catalog.find_player(id)
		if player["role"] == "pitcher":
			_pitchers.append({"name": player["name"], "skills": player["skills"]})
			%Pitcher.add_item(player["name"])
	%Start.disabled = _batters.is_empty() or _pitchers.is_empty() or not Practice.valid_config(_config)
	if %Start.disabled:
		%SetupStatus.text = "Practice settings or players are unavailable."


func setup_match(request: Dictionary) -> bool:
	if _game != null or request.get("ticket") is not Dictionary or request["ticket"].is_empty():
		return false
	_config = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
	_request = request.duplicate(true)
	_ticket = request["ticket"].duplicate()
	if not _new_appearance():
		return false
	var snapshot: Dictionary = request["match_state"]
	%Title.text = "LIVE BATTING"
	var occupied := PackedStringArray()
	for index in 3:
		if not snapshot["bases"][index].is_empty():
			occupied.append("%dB" % (index + 1))
	var context := "AWAY %d · HOME %d  /  %s %d  /  %d OUT\n%s  /  %s" % [
		snapshot["away_score"], snapshot["home_score"], "TOP" if snapshot["half"] == 0 else "BOTTOM",
		snapshot["inning"], snapshot["outs"], "Bases empty" if occupied.is_empty() else "Runners " + ", ".join(occupied),
		str(request["tactic"]).to_upper()]
	%MatchContext.text = context
	%MatchContext.show()
	%Players.text = "%s  vs  %s" % [request["batter_name"], request["pitcher_name"]]
	%Stats.hide()
	%Back.text = "CANCEL BATTING"
	%AutoContinue.show()
	%Setup.hide()
	%Play.show()
	_next()
	return true


func _start() -> void:
	if %Start.disabled or _game != null or _app_suspended or _focus_lost:
		return
	var batter: Dictionary = _batters[%Batter.selected]
	var pitcher: Dictionary = _pitchers[%Pitcher.selected]
	_request = {"card_id": batter["card_id"], "batter_skills": batter["skills"],
		"pitcher_skills": pitcher["skills"], "pitch_type": %Pitch.get_selected_metadata(),
		"difficulty": %Difficulty.get_selected_metadata()}
	%Players.text = "%s  vs  %s" % [batter["name"], pitcher["name"]]
	if not _new_appearance():
		%SetupStatus.text = "Unable to start this practice session."
		return
	%Setup.hide()
	%Play.show()
	_next()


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
	_pitch_start = int(clock.call())
	%Message.text = "%s · Pitcher preparing" % _game.pitch["type"].to_upper()
	_render(0.0, 0.0)
	set_process(true)


func _process(_delta: float) -> void:
	var now := int(clock.call())
	var elapsed := _seconds(now - _pitch_start)
	_game.advance(elapsed)
	_record(now)
	var feedback := _seconds(now - _resolved_at) if _recorded else 0.0
	_render(elapsed, feedback)
	if _recorded and feedback >= 0.75:
		set_process(false)


func _swing() -> void:
	if _game == null or _recorded or _paused_at >= 0 or _app_suspended or _focus_lost or _leaving:
		return
	var now := int(clock.call())
	var elapsed := _seconds(now - _pitch_start)
	_game.swing(elapsed)
	_record(now)
	_render(elapsed, 0.0)


func _record(now: int) -> void:
	if _recorded or _game.last.is_empty():
		return
	_recorded = true
	_resolved_at = now
	var pitch_result := _game.last
	var timing: String = pitch_result["timing"]
	var kind: String = pitch_result["kind"]
	var outcome: String = pitch_result["outcome"]
	_stats["pitches"] += 1
	_stats["swings"] += int(not timing.is_empty())
	_stats["misses"] += int(kind == "swinging_strike")
	var made_contact := kind in ["foul", "ball_in_play"]
	_stats["contacts"] += int(made_contact)
	if made_contact and DisplayServer.get_name() != "headless":
		_contact_audio.play()
		if OS.has_feature("android"):
			Input.vibrate_handheld(25, 0.35)
	_stats["perfect"] += int(timing == "perfect" and kind != "swinging_strike")
	_stats["hits"] += int(outcome in ["single", "double", "triple", "home_run"])
	_stats["home_runs"] += int(outcome == "home_run")
	_stats["appearances"] += int(not outcome.is_empty())
	var result_text := _label(kind)
	if not outcome.is_empty():
		result_text += " · %s" % _label(outcome)
	if not timing.is_empty():
		result_text = "%s · %s" % [_label(timing), result_text]
	%Message.text = result_text
	_update_stats()
	batting_effect.emit({"kind": kind, "timing": timing, "outcome": outcome,
		"contact_at": pitch_result.get("contact_at", Vector2.ZERO), "ticket": _ticket.duplicate()})
	if not _ticket.is_empty() and _game.phase == Practice.Phase.COMPLETE:
		%AutoContinue.hide()
		%Back.text = "RETURN TO MATCH"
		appearance_completed.emit(_ticket.duplicate(), _game.result())


func _render(elapsed: float, feedback: float) -> void:
	var flying := _game.phase == Practice.Phase.FLIGHT
	%Swing.disabled = not flying or _paused_at >= 0
	%Next.visible = _ticket.is_empty() or _game.phase != Practice.Phase.COMPLETE
	%Next.disabled = not _recorded or _paused_at >= 0
	%Next.text = "NEXT AT BAT" if _game.phase == Practice.Phase.COMPLETE else "NEXT PITCH"
	%Count.text = "%d BALL  ·  %d STRIKE" % [_game.balls, _game.strikes]
	if flying:
		%Message.text = "%s · In flight" % _game.pitch["type"].to_upper()
	var animate_swing: bool = _recorded and not _game.last["timing"].is_empty()
	%Field.render(_game, elapsed, feedback, feedback if animate_swing else -1.0)


func _update_stats() -> void:
	var success := 100.0 * float(_stats["contacts"]) / maxi(_stats["swings"], 1)
	%Stats.text = "%d Pitches  ·  %d Swings  ·  %d Misses\n%d Contacts  ·  %d Perfect  ·  %.1f%% Contact\n%d Hits  ·  %d HR  ·  %d At bats finished" % [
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
		%Pause.text = "PAUSE"
		set_process(true)


func _pause() -> void:
	if _game == null or _paused_at >= 0:
		return
	_paused_at = int(clock.call())
	_game.set_paused(true)
	_contact_audio.stop()
	%Pause.text = "RESUME"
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


func _safe_area() -> void:
	var margins := Vector4(22, 22, 22, 22)
	if OS.has_feature("android"):
		var viewport := get_viewport()
		var logical := viewport.get_visible_rect()
		var pixels := Rect2(DisplayServer.get_display_safe_area())
		if pixels.has_area():
			var safe := logical.intersection(viewport.get_screen_transform().affine_inverse() * pixels)
			if safe.has_area():
				margins += Vector4(safe.position.x - logical.position.x, safe.position.y - logical.position.y,
					logical.end.x - safe.end.x, logical.end.y - safe.end.y)
	for index in 4:
		var edge: String = ["left", "top", "right", "bottom"][index]
		add_theme_constant_override("margin_" + edge, ceili(margins[index]))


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


static func _label(value: String) -> String:
	return value.replace("_", " ").to_upper()
