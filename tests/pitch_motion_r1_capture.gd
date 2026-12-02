extends SceneTree

const Practice = preload("res://scripts/domain/batting_practice.gd")
const FPS := 30
const PITCHES := [[100, "changeup", 1], [130, "fastball", 41], [160, "fastball", 100]]
const HITS := [["GROUND BALL", "out", "early", "ball_in_play"], ["LINE DRIVE", "double", "perfect", "ball_in_play"],
	["FLY BALL", "out", "perfect", "ball_in_play"], ["HOME RUN", "home_run", "perfect", "ball_in_play"],
	["FOUL", "", "late", "foul"]]
var _dir := ""
var _clock := 1000000
var _screen: Control
var _caption: Label
var _settings: Dictionary


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			_dir = arg.trim_prefix("--capture-dir=")
	if _dir.is_empty() or DisplayServer.get_name() == "headless":
		quit(1)
		return
	_settings = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
	var scene: PackedScene = load("res://scenes/batting/batting_screen.tscn")
	_screen = scene.instantiate()
	root.add_child(_screen)
	_screen.clock = func() -> int: return _clock
	_screen.get_node("%Setup").hide()
	_screen.get_node("%Play").show()
	_screen.get_node("%Players").text = "R1 MOTION TEST · TEMPORARY ART"
	_caption = _screen.get_node("%Title")
	_caption.add_theme_font_size_override("font_size", 31)
	_caption.add_theme_color_override("font_color", Color("#f7d17b"))
	if not await _pitches() or not await _hits(false) or not await _hits(true):
		quit(1)
		return
	await create_timer(.65).timeout
	print("Rendered three speeds, five trajectory types and paired hitstop.")
	quit()


func _new_pitch(type: String, rating: int) -> Practice:
	var game := Practice.new()
	game.begin(_settings, {"seed": 193, "pitch_type": type, "difficulty": "standard",
		"batter_skills": {"contact": 50, "power": 50, "discipline": 50},
		"pitcher_skills": {"velocity": rating, "control": 50, "stamina": 50}})
	_screen._game = game
	_screen._next()
	game.pitch["target"] = Vector2.ZERO
	_screen.set_process(false)
	return game


func _pitches() -> bool:
	var index := 0
	for item in PITCHES:
		var game := _new_pitch(item[1], item[2])
		_caption.text = "%d km/h · %.3f s" % [game.pitch["speed_kmh"], game.pitch["flight"]]
		for frame in 56:
			_clock = _screen._pitch_start + roundi(float(frame) / FPS * 1000000.0)
			_screen._process(0.0)
			if not await _save("pitch", index):
				return false
			index += 1
	return true


func _hits(compare: bool) -> bool:
	var index := 0
	for item in ([[0], [45]] if compare else HITS):
		var game := _new_pitch("fastball", 41)
		var hold: int = item[0] if compare else 0
		var pose: Array = HITS[1] if compare else item
		_screen.get_node("%Field").hitstop_ms = hold
		_caption.text = "HITSTOP %d ms · SAME INPUT" % hold if compare else str(pose[0])
		var arrival: float = game.preparation() + game.pitch["flight"]
		var contact_frame := ceili(arrival * FPS)
		for frame in range(contact_frame - 11, contact_frame + 28):
			_clock = _screen._pitch_start + roundi(float(frame) / FPS * 1000000.0)
			if frame == contact_frame:
				# A presentation-only fixture chooses the engine's resolved result.
				game._resolve(pose[3], pose[2], pose[1])
				game.last["contact_at"] = Vector2.ZERO
				game.last["flight_time"] = game.pitch["flight"]
			_screen._process(0.0)
			if not await _save("ab" if compare else "hit", index):
				return false
			index += 1
	return true


func _save(category: String, index: int) -> bool:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null:
		return false
	image.resize(450, 800, Image.INTERPOLATE_BILINEAR)
	return image.save_jpg(_dir.path_join("%s%03d.jpg" % [category, index]), .78) == OK
