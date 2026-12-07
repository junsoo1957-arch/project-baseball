extends SceneTree
## Captures the current match screens (spectator and direct batting) through the real main scene.
## Design reference only: it drives the screens the way a player does and changes no game state rules.
## Usage: xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/match_capture.gd -- \
##   --capture-dir=/abs/dir [--prefix=before]

const WINDOWS := {
	"720x1280": Vector2i(720, 1280),
	"360x800": Vector2i(360, 800),
	"fold-open-1068x1280": Vector2i(1068, 1280),
}

var _capture_dir := ""
var _prefix := "match"
var _main: Control
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		for key in ["capture-dir", "prefix"]:
			if argument.begins_with("--%s=" % key):
				set("_" + key.replace("-", "_"), argument.trim_prefix("--%s=" % key))
	if _capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		printerr("Match capture needs --capture-dir and a display (for example xvfb-run).")
		quit(1)
		return
	TranslationServer.set_locale("ko")
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	_main.save_directory = "user://test-match-capture-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(_main)
	await process_frame
	await _spectator()
	await _direct()
	_main.queue_free()
	await process_frame
	quit(1 if _failures else 0)


func _spectator() -> void:
	_resize(WINDOWS["720x1280"])
	_main._on_lobby_route(&"auto")
	await _frames(6)
	var screen: Control = _main._play_screen
	await _shot("auto-start-720x1280")
	# Wait for a hit with runner motion, then catch it mid-animation.
	var seen := -1
	for guard in 2400:
		await process_frame
		var events: Array = screen._game.recent_events()
		if events.is_empty() or screen._game.plate_appearances == seen:
			continue
		seen = screen._game.plate_appearances
		var latest: Dictionary = events[0]
		if latest.get("outcome", "") in ["double", "triple", "home_run"] and screen._game.plate_appearances > 6:
			await _frames(5)
			await _shot("auto-hit-720x1280")
			break
	for id in ["360x800", "fold-open-1068x1280"]:
		_resize(WINDOWS[id])
		await _frames(4)
		await _shot("auto-" + id)
	_resize(WINDOWS["720x1280"])
	await _frames(4)
	screen._view.get_node("%LogToggle").button_pressed = true
	await _frames(4)
	await _shot("auto-log-720x1280")
	screen._finish()
	for guard in 600:
		await process_frame
		if screen._game.phase == screen.AutoMatch.Phase.FINAL and not screen._finishing:
			break
	await _frames(6)
	await _shot("auto-final-720x1280")
	screen._back()
	await _frames(4)


func _direct() -> void:
	_resize(WINDOWS["720x1280"])
	_main._on_lobby_route(&"manual")
	var screen: Control = _main._play_screen
	var batting: Control
	for guard in 900:
		await process_frame
		if is_instance_valid(screen._batting_screen):
			batting = screen._batting_screen
			break
	if batting == null:
		printerr("Direct batting did not open")
		_failures += 1
		return
	await _frames(8)
	await _shot("direct-prepare-720x1280")
	# Catch the ball in flight, then swing near the plate so the contact effect shows.
	var swung := false
	for guard in 600:
		await process_frame
		var game = batting._game
		if game == null or game.phase != game.Phase.FLIGHT:
			continue
		var flight := float(game.pitch["flight"])
		var time: float = batting._seconds(int(batting.clock.call()) - batting._pitch_start) - game.preparation()
		if time > flight * .5 and not swung:
			await _shot("direct-flight-720x1280")
			swung = true
		if swung and time >= flight - .02:
			batting._swing()
			break
	await _frames(4)
	await _shot("direct-contact-720x1280")
	await _frames(14)
	await _shot("direct-result-720x1280")
	for id in ["360x800", "fold-open-1068x1280"]:
		_resize(WINDOWS[id])
		await _frames(4)
		await _shot("direct-" + id)
	_resize(WINDOWS["720x1280"])


func _resize(size: Vector2i) -> void:
	DisplayServer.window_set_size(size)
	root.size = size


func _frames(count: int) -> void:
	for index in count:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := _capture_dir.path_join("%s-%s.png" % [_prefix, name])
	if root.get_texture().get_image().save_png(path) != OK:
		printerr("Capture failed: " + path)
		_failures += 1
	else:
		print("Captured ", path)
