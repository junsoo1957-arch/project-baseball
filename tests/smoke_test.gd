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

	team.get_node("%Back").pressed.emit()
	var match_button := current_scene.get_node_or_null("%MatchTest") as Button
	if match_button == null:
		printerr("MATCH TEST is missing.")
		quit(1)
		return
	match_button.pressed.emit()
	var match_screen := current_scene.get_node_or_null("MatchScreen") as Control
	if match_screen == null or not match_screen.visible \
			or "INNING 1 · TOP · OUT 0" not in match_screen.get_node("%Situation").text \
			or "Thorn Lark" not in match_screen.get_node("%Order").text:
		printerr("Match screen did not open with the edited home lineup.")
		quit(1)
		return
	match_screen.get_node("%Sample").pressed.emit()
	if "BOTTOM · OUT 1" not in match_screen.get_node("%Situation").text \
			or "◆" not in match_screen.get_node("%FirstBase").text \
			or "Plate Appearances: 0" not in match_screen.get_node("%Records").text:
		printerr("Sample match state was not displayed.")
		quit(1)
		return
	var before_match: Array = []
	for path in ["%Score", "%Situation", "%FirstBase", "%SecondBase", "%ThirdBase", "%Order", "%Players", "%Records"]:
		before_match.append(match_screen.get_node(path).text)
	if "%" not in match_screen.get_node("%Expected").text \
			or "Contact" not in match_screen.get_node("%Abilities").text \
			or "Stamina" not in match_screen.get_node("%Abilities").text:
		printerr("Plate appearance preview is missing.")
		quit(1)
		return
	match_screen.get_node("%Simulate").pressed.emit()
	match_screen.get_node("%RunBatch").pressed.emit()
	if "Result:" not in match_screen.get_node("%AtBatResult").text \
			or "Recent:" not in match_screen.get_node("%Recent").text \
			or "1,000 trials" not in match_screen.get_node("%BatchResult").text:
		printerr("Plate appearance test results are missing.")
		quit(1)
		return
	var after_match: Array = []
	for path in ["%Score", "%Situation", "%FirstBase", "%SecondBase", "%ThirdBase", "%Order", "%Players", "%Records"]:
		after_match.append(match_screen.get_node(path).text)
	match_screen.get_node("%ClearTests").pressed.emit()
	if before_match != after_match or not match_screen.get_node("%BatchResult").text.is_empty() \
			or not match_screen.get_node("%Recent").text.is_empty() \
			or not match_screen.get_node("%AtBatResult").text.is_empty():
		printerr("Plate appearance testing modified the match or did not clear results.")
		quit(1)
		return
	match_screen.get_node("%ForcedOutcome").select(6)
	match_screen.get_node("%ForceResult").pressed.emit()
	if "FORCED TEST" not in match_screen.get_node("%GameLog").text \
			or "Home Run" not in match_screen.get_node("%GameLog").text \
			or "Ember Harbor Foxes   4" not in match_screen.get_node("%Score").text:
		printerr("Forced home run did not score both runners and the batter.")
		quit(1)
		return
	match_screen.get_node("%PlayNext").pressed.emit()
	if not match_screen.get_node("%GameLog").text.begins_with("RANDOM") \
			or "FORCED TEST" not in match_screen.get_node("%GameLog").text:
		printerr("Probability-based play and forced play were not distinguished.")
		quit(1)
		return
	match_screen.get_node("%Reset").pressed.emit()
	match_screen.get_node("%Back").pressed.emit()
	if match_screen.visible or not match_button.is_visible_in_tree() \
			or "TOP · OUT 0" not in match_screen.get_node("%Situation").text \
			or "◇" not in match_screen.get_node("%FirstBase").text \
			or not match_screen.get_node("%GameLog").text.is_empty():
		printerr("Match reset or back navigation failed.")
		quit(1)
		return

	print("Main scene, system check, player preview, team editor and match screen passed.")
	quit(0)
