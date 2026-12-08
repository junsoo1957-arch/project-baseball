extends SceneTree
## PB-ANIM-001 pitch and swing capture on a frame clock (1/30 s per frame), the same on every run.
##   practice: batting practice from the main scene, fixed seed
##   direct:   the manual match route's first direct at-bat (fixed match seed)
## Swings at the plate time at pitches in the zone (the same _swing() input as a tap), or takes every pitch with
## --take. Prints "PITCH_START frame=N" per pitch. --stills=<dir> saves the frames at --at=<frames> (relative to
## the start of pitch --pitch=N) as <mode>-<frame>.png. Display only; separate test save folder.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --fixed-fps 30 [--write-movie out.avi] \
##     --script res://tests/pitch_motion_capture.gd -- --mode=practice|direct [--pitches=3] [--seed=7] [--take] \
##     [--stills=/abs/dir --pitch=2 --at=-12,-6,0,6,12,19,24,30]

const FRAME_USEC := 33333

var _mode := "practice"
var _pitches := 3
var _seed := 7
var _take := false
var _stills := ""
var _pitch := 2
var _at: Array[int] = []
var _now := 1000000
var _frame := 0
var _main: Control
var _starts: Array[int] = []


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--mode="):
			_mode = argument.trim_prefix("--mode=")
		elif argument.begins_with("--pitches="):
			_pitches = int(argument.trim_prefix("--pitches="))
		elif argument.begins_with("--seed="):
			_seed = int(argument.trim_prefix("--seed="))
		elif argument == "--take":
			_take = true
		elif argument.begins_with("--stills="):
			_stills = argument.trim_prefix("--stills=")
		elif argument.begins_with("--pitch="):
			_pitch = int(argument.trim_prefix("--pitch="))
		elif argument.begins_with("--at="):
			for item in argument.trim_prefix("--at=").split(","):
				_at.append(int(item))
	_run.call_deferred()


func _run() -> void:
	TranslationServer.set_locale("ko")
	DisplayServer.window_set_size(Vector2i(720, 1280))
	root.size = Vector2i(720, 1280)
	if not _stills.is_empty():
		DirAccess.make_dir_recursive_absolute(_stills)
	_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	_main.save_directory = "user://profile-dev/test-pitch-capture-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(_main)
	await process_frame
	var batting: Control = _practice() if _mode == "practice" else await _direct()
	if batting != null:
		await _play(batting)
	var folder := ProjectSettings.globalize_path(_main.save_directory)
	_main.queue_free()
	await process_frame
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)
	quit()


func _practice() -> Control:
	_main._on_batting_practice_pressed()
	var batting: Control = _main._batting_screen
	batting.clock = func() -> int: return _now
	# As BattingScreen._start(), with a fixed seed.
	var batter: Dictionary = batting._batters[0]
	batting._request = {"card_id": batter["card_id"], "batter_skills": batter["skills"],
		"pitcher_skills": batting._pitchers[0]["skills"], "pitch_type": batting.get_node("%Pitch").get_selected_metadata(),
		"difficulty": batting.get_node("%Difficulty").get_selected_metadata(), "seed": _seed}
	batting.get_node("%Field").hitstop_ms = 0
	if not batting._new_appearance():
		printerr("Practice did not start")
		return null
	batting.get_node("%Setup").hide()
	batting.get_node("%Play").show()
	batting._next()
	return batting


func _direct() -> Control:
	_main._on_lobby_route(&"manual")
	var screen: Control = _main._play_screen
	screen._game.match_seed = 11
	screen._game._rng.seed = 11
	screen._set_speed(2)
	for guard in 30 * 120:
		await process_frame
		if is_instance_valid(screen._batting_screen) and screen._batting_screen.is_visible_in_tree():
			var batting: Control = screen._batting_screen
			batting.clock = func() -> int: return _now
			batting._pitch_start = _now
			batting._game._rng.seed = _seed
			return batting
	printerr("Direct batting did not open")
	return null


func _play(batting: Control) -> void:
	var started := -1
	for frame in 30 * 4 * _pitches:
		if not is_instance_valid(batting) or batting._leaving:
			break
		var game: Object = batting._game
		if batting._pitch_start != started:
			started = batting._pitch_start
			_starts.append(_frame)
			if _starts.size() > _pitches:
				break
			print("PITCH_START frame=%d pitch=%d type=%s" % [_frame, _starts.size(), game.pitch.get("type", "")])
		if not _take and game.phase == game.Phase.FLIGHT and not batting._recorded:
			var flight_time: float = float(_now - batting._pitch_start) / 1000000.0 - game.preparation()
			if game.in_zone(game.pitch["target"]) and flight_time >= float(game.pitch["flight"]):
				batting._swing()
		await process_frame
		if not _stills.is_empty():
			await _maybe_still()
		_now += FRAME_USEC
		_frame += 1


## Frames before pitch N starts are counted from the previous pitch's start plus its known spacing.
func _maybe_still() -> void:
	var base := -1
	if _starts.size() >= _pitch:
		base = _starts[_pitch - 1]
	elif _starts.size() == _pitch - 1 and _starts.size() >= 2:
		base = _starts[-1] + (_starts[-1] - _starts[-2])
	if base < 0:
		return
	var offset := _frame - base
	if offset in _at:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_stills.path_join("%s-%+04d.png" % [_mode, offset]))
