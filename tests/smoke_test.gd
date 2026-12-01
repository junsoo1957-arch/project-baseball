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

	var players := current_scene.get_node_or_null("%TestPlayers") as Button
	var details := current_scene.get_node_or_null("%PlayerDetails") as Label
	if players == null or details == null or players.text != "TEST PLAYERS":
		printerr("Player preview controls are missing.")
		quit(1)
		return

	players.pressed.emit()
	if not ("Cinder Vale" in details.text and "SS" in details.text
			and "Grade B" in details.text and "Contact  72" in details.text):
		printerr("Batter preview did not display the expected fields.")
		quit(1)
		return
	players.pressed.emit()
	if not ("Flint Wren" in details.text and "SP" in details.text
			and "Grade A" in details.text and "Velocity  81" in details.text):
		printerr("Pitcher preview did not display the expected fields.")
		quit(1)
		return

	print("Main scene, system check and player preview passed.")
	quit(0)
