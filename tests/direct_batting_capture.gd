extends SceneTree
## PB-CHAR-ASSET-002 direct batting capture: plays the manual route's direct at-bats with a fixed swing policy on a
## frame clock (1/30 s per frame), so a run with --write-movie and --fixed-fps 30 is the same every time.
## Policy: swing at the exact plate time at pitches in the zone, take the rest. Display only; the engine and its
## odds are untouched (the swing goes through the same _swing() input as a tap).
## Stills: xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/direct_batting_capture.gd --
##   --capture-dir=/abs/dir [--size=720x1280] [--seed=N] [--player-skin=test-cinder-01:encore] [--appearances=N]
##   [--until-home-run] [--seek-home-run] [--pitch-stills] [--frame-usec=8333 with --fixed-fps 120: 0.25x]
## Probe (headless, no captures): ... -- --probe --seed=N   prints each pitch's result.
## PB-ANIM-005-R1 trace: ... -- --trace=/abs/file.csv  writes the batter's and the pitcher's joints every frame as the
## game shows them (tests/motion_trace.gd), with the frame, the pitch and the result of each swing.
## --pitcher=<original player id>: recording only, dresses the opposing pitcher as that player once each direct screen
## opens (e.g. signature-frost-ace for the signature high kick). Looks and motion only; pitches and judging unchanged.

const Skins := preload("res://scripts/ui/characters/character_skins.gd")
const Trace := preload("res://tests/motion_trace.gd")
## Clock step per frame (--frame-usec=N); 8333 with --fixed-fps 120 encoded at 30 fps gives a 0.25x video.
var FRAME_USEC := 33333

var _capture_dir := ""
var _seed := 0
var _appearances := 1
var _until_home_run := false
var _probe := false
## Demo only: before a swing, pick the RNG seed under which this exact swing (same pitch, same timing) is judged a
## home run by the unchanged engine, so the ceremony can be recorded. The odds and the judge are not touched.
var _seek_home_run := false
var _size := Vector2i.ZERO
var _match_seed := 11
## Judgement comparison: swing offsets from the plate time (seconds) cycled per pitch, "take" for no swing. Each
## pitch and each finished appearance adds a line to a digest printed at the end (run the same on two commits).
var _offsets: Array = []
var _pitch_counter := 0
var _digest := PackedStringArray()
## --perf: wall time between frames while a direct screen is open, and memory monitors at the end.
var _perf := false
## --pitch-stills: also capture each pitch's start and mid-flight (before/after comparison of the same pitch).
var _pitch_stills := false
var _frame_usec := PackedInt64Array()
var _last_tick := 0
var _peak := {}
var _now := 0
var _main: Control
var _shots := 0
var _home_runs := 0
var _trace_path := ""
var _trace := PackedStringArray()
var _frame := 0
var _mark := ""
var _pitcher_id := ""


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			_capture_dir = argument.trim_prefix("--capture-dir=")
		elif argument.begins_with("--seed="):
			_seed = int(argument.trim_prefix("--seed="))
		elif argument.begins_with("--appearances="):
			_appearances = int(argument.trim_prefix("--appearances="))
		elif argument == "--until-home-run":
			_until_home_run = true
		elif argument.begins_with("--size="):
			var parts := argument.trim_prefix("--size=").split("x")
			_size = Vector2i(int(parts[0]), int(parts[1]))
		elif argument.begins_with("--match-seed="):
			_match_seed = int(argument.trim_prefix("--match-seed="))
		elif argument.begins_with("--offsets="):
			for item in argument.trim_prefix("--offsets=").split(","):
				_offsets.append(null if item == "take" else float(item))
		elif argument.begins_with("--frame-usec="):
			FRAME_USEC = int(argument.trim_prefix("--frame-usec="))
		elif argument.begins_with("--pitcher="):
			_pitcher_id = argument.trim_prefix("--pitcher=")
		elif argument.begins_with("--trace="):
			_trace_path = argument.trim_prefix("--trace=")
		elif argument == "--perf":
			_perf = true
		elif argument == "--pitch-stills":
			_pitch_stills = true
		elif argument == "--seek-home-run":
			_seek_home_run = true
		elif argument == "--probe":
			_probe = true
		elif argument.begins_with("--player-skin="):
			var pair := argument.trim_prefix("--player-skin=").split(":")
			Skins.register({"players": {pair[0]: pair[1]}})
	call_deferred("_run")


func _run() -> void:
	TranslationServer.set_locale("ko")
	if _size != Vector2i.ZERO:
		DisplayServer.window_set_size(_size)
		root.size = _size
	if not _capture_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(_capture_dir)
	_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	_main.save_directory = "user://test-direct-capture-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(_main)
	await process_frame
	_main._on_lobby_route(&"manual")
	var screen: Control = _main._play_screen
	# The match's own RNG (other at-bats) on a fixed seed, as in match_capture.gd.
	screen._game.match_seed = _match_seed
	screen._game._rng.seed = _match_seed
	var played := 0
	var guard := 0
	while played < _appearances and guard < 40:
		guard += 1
		var batting := await _batting(screen)
		if batting == null:
			break
		var home_run := await _appearance(batting, played)
		played += 1
		var state: Dictionary = screen._game.state()
		var bases := ""
		for runner in state.get("bases", []):
			bases += "1" if not str(runner).is_empty() else "0"
		_digest.append("state inning=%s half=%s outs=%s score=%d:%d bases=%s" % [state.get("inning"), state.get("half"),
			state.get("outs"), screen._game.score(0), screen._game.score(1), bases])
		if _until_home_run and home_run:
			break
	print("DIRECT_CAPTURE appearances=%d home_runs=%d" % [played, _home_runs])
	if not _trace_path.is_empty():
		var file := FileAccess.open(_trace_path, FileAccess.WRITE)
		file.store_string("frame,pitch,mark," + ",".join(Trace.HEADER) + "\n" + "\n".join(_trace) + "\n")
		print("DIRECT_TRACE rows=%d %s" % [_trace.size(), _trace_path])
	if _perf and _frame_usec.size() > 10:
		var sorted := _frame_usec.duplicate()
		sorted.sort()
		var total := 0
		for value in sorted:
			total += value
		print("DIRECT_PERF frames=%d mean_ms=%.2f median_ms=%.2f p95_ms=%.2f fps_mean=%.1f peak_static_mb=%.1f peak_texture_mb=%.1f peak_video_mb=%.1f peak_nodes=%d" % [
			sorted.size(), total / 1000.0 / sorted.size(), sorted[sorted.size() / 2] / 1000.0,
			sorted[floori(0.95 * (sorted.size() - 1))] / 1000.0, 1000000.0 * sorted.size() / total,
			_peak["static"] / 1048576.0, _peak["texture"] / 1048576.0, _peak["video"] / 1048576.0, int(_peak["nodes"])])
	if not _offsets.is_empty():
		for line in _digest:
			print("DIGEST_LINE ", line)
		print("DIRECT_DIGEST %s lines=%d" % ["\n".join(_digest).sha256_text().substr(0, 16), _digest.size()])
	_main.queue_free()
	await process_frame
	quit()


func _batting(screen: Control) -> Control:
	for guard in 900:
		await process_frame
		if is_instance_valid(screen._batting_screen) and screen._batting_screen.is_visible_in_tree():
			var batting: Control = screen._batting_screen
			batting.clock = func() -> int: return _now
			# The first pitch began on the real clock: restart its count on the frame clock.
			batting._pitch_start = _now
			if not _pitcher_id.is_empty():
				var field: Node = batting.get_node("%Field")
				field.set_pitcher(_pitcher_id, field.pitcher().kit())
			if _seed > 0:
				batting._game._rng.seed = _seed
				_seed += 1
			return batting
	printerr("Direct batting did not open")
	return null


## Plays one appearance; true when it ended in a home run.
func _appearance(batting: Control, index: int) -> bool:
	var home_run := false
	var logged := -1
	var open_frames := 0
	for frame in 30 * 90:
		await _tick()
		if not is_instance_valid(batting) or batting._leaving:
			break
		var game = batting._game
		if game == null:
			continue
		if not _trace_path.is_empty():
			_trace_row(batting, game._pitches)
		if batting._recorded and game._pitches != logged and not _offsets.is_empty():
			logged = game._pitches
			_pitch_counter += 1
			var last: Dictionary = game.last
			_digest.append("pitch %d kind=%s timing=%s outcome=%s contact=%s flight_time=%.4f open_frames=%d" % [
				_pitch_counter, last.get("kind"), last.get("timing", ""), last.get("outcome", ""),
				str(last.get("contact_at", Vector2.ZERO).snapped(Vector2(0.0001, 0.0001))), float(last.get("flight_time", -1.0)),
				open_frames])
			open_frames = 0
		if game.phase == game.Phase.FLIGHT and not batting._recorded:
			open_frames += int(not batting.get_node("%Swing").disabled)
			var flight_time: float = float(_now - batting._pitch_start) / 1000000.0 - game.preparation()
			if _pitch_stills:
				var mark := "ready" if not batting.has_meta("still_ready_%d" % game._pitches) else ""
				if mark.is_empty() and flight_time >= 0.6 * float(game.pitch["flight"]):
					mark = "flight" if not batting.has_meta("still_flight_%d" % game._pitches) else ""
				if not mark.is_empty():
					batting.set_meta("still_%s_%d" % [mark, game._pitches], true)
					await _shot("pitch", mark)
			var swing_now: bool = game.in_zone(game.pitch["target"]) and flight_time >= float(game.pitch["flight"])
			if not _offsets.is_empty():
				var offset: Variant = _offsets[_pitch_counter % _offsets.size()]
				swing_now = offset != null and flight_time >= float(game.pitch["flight"]) + float(offset)
			if swing_now:
				if _seek_home_run:
					_seed_home_run(game, float(_now - batting._pitch_start) / 1000000.0)
				batting._swing()
				var last: Dictionary = game.last
				_mark = "swing:%s:%s" % [last.get("kind", ""), last.get("outcome", "")]
				if _probe:
					print("PITCH appearance=%d kind=%s timing=%s outcome=%s" % [index, last.get("kind"), last.get("timing"), last.get("outcome", "")])
				home_run = last.get("outcome", "") == "home_run"
				_home_runs += int(home_run)
				await _stills(batting, last)
		elif _probe and batting._recorded and not batting.has_meta("probe_logged_%d" % game._pitches):
			batting.set_meta("probe_logged_%d" % game._pitches, true)
			print("PITCH appearance=%d kind=%s" % [index, game.last.get("kind")])
	return home_run


func _trace_row(batting: Control, pitch: int) -> void:
	var field: Node = batting.get_node("%Field")
	for who in ["batter", "pitcher"]:
		var actor: Object = field._batter if who == "batter" else field._pitcher
		if actor == null or actor._pose.is_empty():
			continue
		_trace.append("%d,%d,%s,%s" % [_frame, pitch, _mark, Trace.line(Trace.row(who, actor._pose, actor.driver, actor.rig))])
	_mark = ""


func _seed_home_run(game: Object, elapsed: float) -> void:
	var keys := ["phase", "balls", "strikes", "last", "_outcome", "_timing", "_pitches"]
	var saved := {}
	for key in keys:
		var value: Variant = game.get(key)
		saved[key] = value.duplicate(true) if value is Dictionary else value
	for trial in range(1, 5000):
		game._rng.seed = trial
		game.swing(elapsed)
		var found: bool = game.last.get("outcome", "") == "home_run"
		for key in keys:
			game.set(key, saved[key].duplicate(true) if saved[key] is Dictionary else saved[key])
		if found:
			game._rng.seed = trial
			print("SEEK_HOME_RUN seed=%d" % trial)
			return


func _tick() -> void:
	await process_frame
	_now += FRAME_USEC
	_frame += 1
	if _perf:
		var tick := Time.get_ticks_usec()
		if _last_tick > 0:
			_frame_usec.append(tick - _last_tick)
		_last_tick = tick
		for key in ["static", "texture", "video", "nodes"]:
			var monitor: int = {"static": Performance.MEMORY_STATIC, "texture": Performance.RENDER_TEXTURE_MEM_USED,
				"video": Performance.RENDER_VIDEO_MEM_USED, "nodes": Performance.OBJECT_NODE_COUNT}[key]
			_peak[key] = maxf(float(_peak.get(key, 0.0)), Performance.get_monitor(monitor))


## Stills after a swing: contact (+0.07 s), follow-through (+0.4 s) and, for a home run, the ceremony and cut-in.
func _stills(batting: Control, last: Dictionary) -> void:
	if _capture_dir.is_empty() or _probe:
		return
	var tag: String = last.get("outcome", "") if not str(last.get("outcome", "")).is_empty() else last.get("kind", "")
	var marks := [[2, "contact"], [12, "follow"]]
	if tag == "home_run":
		marks += [[30, "ceremony"], [52, "cut-in"], [80, "cut-in-late"]]
	var frame := 0
	for mark in marks:
		while frame < int(mark[0]):
			await _tick()
			frame += 1
		await _shot(tag, mark[1])


func _shot(tag: String, mark: String) -> void:
	if _capture_dir.is_empty() or _probe:
		return
	await RenderingServer.frame_post_draw
	_shots += 1
	var path := _capture_dir.path_join("direct-%02d-%s-%s.png" % [_shots, tag, mark])
	root.get_texture().get_image().save_png(path)
	print("Captured ", path)
