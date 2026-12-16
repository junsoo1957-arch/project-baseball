extends SceneTree
## Lobby tour for the run video. Runs the real main scene, shows the lobby, then taps lobby routes with mouse events
## (PB-UI-007-R2: the three primary cards, then secondary menus and tabs) and returns to the lobby after each.
## Use with Godot's movie writer:
##   godot --path . --rendering-driver opengl3 --fixed-fps 30 --write-movie <out.avi> \
##     --resolution 720x1280 --script res://tests/lobby_tour_capture.gd
## The project's window override (360x640) wins over --resolution: for another size, put a temporary, untracked
## override.cfg with window/size/window_width_override and window_height_override next to project.godot.

const FPS := 30
const STOPS := ["Career", "AutoMatch", "PlayMatch", "MissionsShortcut", "PlayerCollection", "LeagueTab"]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	TranslationServer.set_locale("ko")
	var main: Control = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	main.save_directory = "user://lobby-tour-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(main)
	var lobby: Control = main.get_node("%Lobby")
	await _wait(4.0)
	for id in STOPS:
		var existing := main.get_children()
		await _tap(lobby.get_node("%" + id))
		await _wait(2.2)
		for child in main.get_children():
			if child not in existing and child is Control and child.has_signal("back_requested"):
				await _go_back(child)
		await _wait(1.6)
	await _wait(2.0)
	quit()


## Taps the screen's own back button ("‹ ..."), as a player would; frees it if none is found.
func _go_back(screen: Control) -> void:
	for button in screen.find_children("*", "BaseButton", true, false):
		if button.is_visible_in_tree() and str(button.get("text")).begins_with("‹"):
			await _tap(button)
			await _wait(0.3)
			if not is_instance_valid(screen) or screen.is_queued_for_deletion() or not screen.is_visible_in_tree():
				return
	screen.back_requested.emit()
	screen.queue_free()


func _tap(target: Control) -> void:
	var point := target.get_global_rect().get_center()
	var at := root.get_final_transform() * point
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = at
	press.global_position = at
	press.pressed = true
	Input.parse_input_event(press)
	await _wait(0.2)
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	Input.parse_input_event(release)
	await process_frame


func _wait(seconds: float) -> void:
	for frame in int(seconds * FPS):
		await process_frame
