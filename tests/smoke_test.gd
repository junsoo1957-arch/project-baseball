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

	var my_team := current_scene.get_node_or_null("%MyTeam") as Button
	if my_team == null:
		printerr("MY TEAM is missing.")
		quit(1)
		return
	my_team.pressed.emit()
	var team := current_scene.get_node_or_null("TeamScreen") as Control
	if team == null or not team.visible or team.get_node("%ClubName").text != "Ember Harbor Foxes":
		printerr("Test team failed to open.")
		quit(1)
		return
	var lineup := team.get_node("%LineupRows")
	var cards := team.get_node("%CardRows")
	if lineup.get_child_count() != 10 or cards.get_child_count() != 13:
		printerr("The team screen did not display the full lineup and roster.")
		quit(1)
		return
	lineup.get_child(0).pressed.emit()
	team.get_node("%MoveDown").pressed.emit()
	if not lineup.get_child(1).text.begins_with("▶ 2 · SS"):
		printerr("Batting order change did not update the team screen.")
		quit(1)
		return
	for row in cards.get_children():
		if row.text.begins_with("Flint Wren"):
			row.pressed.emit()
			break
	if team.get_node("%TeamStatus").text == "SS updated." or "already" not in team.get_node("%TeamStatus").text:
		printerr("Invalid selection did not show an error.")
		quit(1)
		return
	for row in cards.get_children():
		if row.text.begins_with("Thorn Lark"):
			row.pressed.emit()
			break
	if "Thorn Lark" not in lineup.get_child(1).text:
		printerr("Bench substitution did not update the team screen.")
		quit(1)
		return
	team.get_node("%Back").pressed.emit()
	if team.visible or not my_team.is_visible_in_tree():
		printerr("Back did not restore the main screen.")
		quit(1)
		return
	my_team.pressed.emit()
	if "Thorn Lark" not in lineup.get_child(1).text:
		printerr("The lineup should persist while the app is open.")
		quit(1)
		return

	print("Main scene, system check, player preview and team navigation passed.")
	quit(0)
