extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene"))) != OK:
		printerr("Main scene did not load.")
		quit(1)
		return

	await scene_changed
	var button := current_scene.get_node_or_null("%SystemCheck") as Button
	var status := current_scene.get_node_or_null("%Status") as Label
	if button == null or status == null or button.text != "SYSTEM CHECK" or not status.text.is_empty():
		printerr("Main scene controls did not match the initial state.")
		quit(1)
		return

	button.pressed.emit()
	if status.text != "System check passed.":
		printerr("System check button did not update the status.")
		quit(1)
		return

	print("Main scene and system check button passed.")
	quit(0)
