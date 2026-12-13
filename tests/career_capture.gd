extends SceneTree
## Movie Maker fixture using the actual lobby, career screen and match scene.

const Main = preload("res://scenes/main/main.tscn")
const FPS := 30


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(360, 640)
	var main := Main.instantiate()
	main.save_directory = "user://career-capture-manager"
	main.career_directory = "user://career-capture"
	root.add_child(main)
	await _hold(1.0)
	await _press(main.get_node("%Lobby"), "Career")
	var screen: Control = main._career_screen
	if "--resume" in OS.get_cmdline_user_args():
		var complete: bool = screen._store.state().get("stage") == "complete"
		print("New Godot process loaded the completed career: ", complete)
		await _hold(2.5)
		quit(int(not complete))
		return
	await _hold(1.3)
	await _press(screen, "OpeningNext")
	await _hold(3.15)
	await _press(screen, "OpeningNext")
	await _hold(1.4)
	await _press(screen, "OpeningNext")
	await _hold(1.35)
	await _press(screen, "OpeningNext")
	var athlete := screen.find_child("AthleteName", true, false) as LineEdit
	athlete.text = "김해준"
	var style := screen.find_child("AthleteAppearance", true, false) as OptionButton
	style.select(1)
	style.item_selected.emit(1)
	await _hold(1.6)
	await _scroll_to(screen.find_child("AthleteAppearance", true, false))
	await _hold(1.1)
	await _scroll_to(screen.find_child("RegisterAthlete", true, false))
	await _hold(1.25)
	await _press(screen, "RegisterAthlete")
	await _hold(1.9)
	await _press(screen, "Training_power")
	await _hold(1.8)
	await _press(screen, "PrepareMatch")
	await _press(screen, "Story_friend")
	await _hold(1.4)
	await _press(screen, "LaunchCareerMatch")
	var match_screen: Control = screen._match_screen
	await _hold(2.5)
	await _press(match_screen, "Finish")
	for frame in 90:
		if screen._store.state().get("stage") == "complete":
			break
		await process_frame
	var saved: bool = screen._store.state().get("stage") == "complete"
	await _hold(2.0)
	await _press(match_screen, "Back")
	await _hold(2.25)
	await _press(screen, "LeaveCareer")
	await _hold(1.0)
	saved = saved and main.get_node("%Lobby").is_visible_in_tree()
	print("Career match saved: ", saved)
	quit(int(not saved))


func _hold(seconds: float) -> void:
	for frame in roundi(seconds * FPS):
		await process_frame


func _press(parent: Node, id: String) -> void:
	var button := parent.find_child(id, true, false) as BaseButton
	if button == null:
		push_error("Capture could not find button " + id)
		quit(1)
		return
	await _scroll_to(button)
	button.pressed.emit()
	await process_frame


func _scroll_to(node: Control) -> void:
	var parent := node.get_parent()
	while parent != null and parent is not ScrollContainer:
		parent = parent.get_parent()
	if parent != null:
		parent.ensure_control_visible(node)
	await process_frame
