extends SceneTree
## Renders the real main scene and saves lobby captures for several portrait windows.
## Usage: xvfb-run -a godot --path . --script res://tests/lobby_capture.gd -- --capture-dir=/abs/dir [--prefix=after]

const WINDOWS := {
	"720x1280": Vector2i(720, 1280),
	"360x800": Vector2i(360, 800),
	"320x568": Vector2i(320, 568),
	"412x915": Vector2i(412, 915),
	"540x720": Vector2i(540, 720),
	# PB-UI-007: Fold cover, Fold unfolded and split-screen windows.
	"fold-cover-360x922": Vector2i(360, 922),
	"fold-open-600x720": Vector2i(600, 720),
	"split-412x450": Vector2i(412, 450),
}

var _capture_dir := ""
var _prefix := "lobby"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			_capture_dir = argument.trim_prefix("--capture-dir=")
		elif argument.begins_with("--prefix="):
			_prefix = argument.trim_prefix("--prefix=")
	if _capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		printerr("Lobby capture needs --capture-dir and a display (for example xvfb-run).")
		quit(1)
		return
	TranslationServer.set_locale("ko")
	var main: Control = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	main.save_directory = "user://test-lobby-capture-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(main)
	var failures := 0
	for id in WINDOWS:
		DisplayServer.window_set_size(WINDOWS[id])
		root.size = WINDOWS[id]
		for frame in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		var path := _capture_dir.path_join("%s-%s.png" % [_prefix, id])
		if shot == null or shot.save_png(path) != OK:
			printerr("Capture failed: " + path)
			failures += 1
		else:
			print("Captured %s (%s logical)" % [path, root.get_visible_rect().size])
	main.queue_free()
	# Component state preview with supplied values: claimable offline reward and a large wallet.
	DisplayServer.window_set_size(WINDOWS["720x1280"])
	root.size = WINDOWS["720x1280"]
	var preview: Control = load("res://scenes/lobby/lobby.tscn").instantiate()
	root.add_child(preview)
	preview.present("엠버 하버 폭스", tr("%d W  /  %d L  /  %d D") % [12, 7, 1], "71.4", 1248000, 360)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var state := _capture_dir.path_join("%s-state-reward.png" % _prefix)
	if root.get_texture().get_image().save_png(state) != OK:
		failures += 1
	preview.queue_free()
	await process_frame
	quit(failures)
