extends SceneTree
## PB-VISUAL-002 whole-screen cost through the real main scene at 720x1280: the lobby, the automatic match broadcast
## (dusk ballpark plate and frame-sprite figures) and the direct batting screen (prerendered batter and pitcher frames
## in the dusk ballpark). Ported from the PB-VISUAL-001 tool. For each screen: mean and 95th-percentile frame time over FRAMES
## frames, draw calls and primitives per frame, and texture / video memory. Needs a display (xvfb-run); on a software
## GL driver the frame times are relative, not phone figures. The same file runs on an older checkout for the before.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tools/visual2/measure_screens.gd -- [--out=/abs.json]

const FRAMES := 300
var _main: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	DisplayServer.window_set_size(Vector2i(720, 1280))
	root.size = Vector2i(720, 1280)
	TranslationServer.set_locale("ko")
	_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	_main.save_directory = "user://perf-screens-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(_main)
	for frame in 30:
		await process_frame
	var results := {}
	results["lobby"] = await _measure("lobby")
	_main._on_lobby_route(&"auto")
	var auto: Control = _main._play_screen
	for frame in 30:
		await process_frame
	results["auto_match"] = await _measure("auto_match")
	auto._back()
	for frame in 10:
		await process_frame
	_main._on_lobby_route(&"manual")
	var screen: Control = _main._play_screen
	for guard in 900:
		await process_frame
		if is_instance_valid(screen._batting_screen):
			break
	for frame in 30:
		await process_frame
	results["direct_batting"] = await _measure("direct_batting")
	if not out.is_empty():
		var file := FileAccess.open(out, FileAccess.WRITE)
		file.store_string(JSON.stringify(results, "  ", false) + "\n")
		file.close()
	_main.queue_free()
	await process_frame
	quit()


func _measure(label: String) -> Dictionary:
	var times := PackedFloat32Array()
	var calls := 0.0
	var primitives := 0.0
	await RenderingServer.frame_post_draw
	var last := Time.get_ticks_usec()
	for frame in FRAMES:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		last = now
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	times.sort()
	var mean := 0.0
	for value in times:
		mean += value
	mean /= times.size()
	var row := {
		"frame_ms_mean": snappedf(mean, 0.01),
		"frame_ms_p95": snappedf(times[int(times.size() * 0.95)], 0.01),
		"draw_calls": snappedf(calls / FRAMES, 0.1),
		"primitives": snappedf(primitives / FRAMES, 1.0),
		"texture_mb": snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, 0.01),
		"video_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.01),
		"static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.01),
	}
	print("SCREEN %-15s frame %6.2f ms (p95 %6.2f)  calls %6.1f  prims %7d  tex %7.2f MB  video %7.2f MB  static %7.2f MB" % [
		label, row["frame_ms_mean"], row["frame_ms_p95"], row["draw_calls"], int(row["primitives"]), row["texture_mb"],
		row["video_mb"], row["static_mb"]])
	return row
