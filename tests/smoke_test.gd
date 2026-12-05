extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	var main := scene.instantiate()
	main.save_directory = "user://test-smoke-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(main)
	current_scene = main
	main.get_node("%Lobby").get_node("%Settings").pressed.emit()
	main.get_node("%Developer").pressed.emit()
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

	current_scene.get_node("%Lobby").get_node("%OfflineRewards").pressed.emit()
	var offline := current_scene.get_node_or_null("OfflineScreen")
	if offline == null or not offline.get_node("%Claim").disabled \
			or "Ready to claim: 0 GOLD" not in offline.get_node("%Example").text:
		printerr("Fresh profile did not display the empty offline reward.")
		quit(1)
		return
	offline.get_node("%Back").pressed.emit()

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

	main.get_node("%Lobby").get_node("%HomeTab").pressed.emit()
	var my_team := current_scene.get_node("%Lobby").get_node_or_null("%MyTeam") as Button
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
	if lineup.get_child_count() != 10 or cards.get_child_count() != 3:
		printerr("The team screen did not display the full lineup and roster.")
		quit(1)
		return
	lineup.get_child(0).pressed.emit()
	team.get_node("%MoveDown").pressed.emit()
	if not lineup.get_child(1).accessibility_name.begins_with("▶ 2 · SS"):
		printerr("Batting order change did not update the team screen.")
		quit(1)
		return
	# Starters are no longer listed on the bench; submit a starter card directly to keep the error path covered.
	for row in lineup.get_children():
		if "Flint Wren" in row.accessibility_name:
			team._choose_card(row.card_id)
			break
	if team.get_node("%TeamStatus").text == "SS updated." or "already" not in team.get_node("%TeamStatus").text:
		printerr("Invalid selection did not show an error.")
		quit(1)
		return
	for row in cards.get_children():
		if row.accessibility_name.begins_with("Thorn Lark"):
			row.pressed.emit()
			break
	if "Thorn Lark" not in lineup.get_child(1).accessibility_name:
		printerr("Bench substitution did not update the team screen.")
		quit(1)
		return
	team.get_node("%Back").pressed.emit()
	if team.visible or not my_team.is_visible_in_tree():
		printerr("Back did not restore the main screen.")
		quit(1)
		return
	my_team.pressed.emit()
	if "Thorn Lark" not in lineup.get_child(1).accessibility_name:
		printerr("The lineup should persist while the app is open.")
		quit(1)
		return

	team.get_node("%Back").pressed.emit()
	main.get_node("%Lobby").get_node("%Settings").pressed.emit()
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
	var expected_before: String = match_screen.get_node("%Expected").text
	match_screen.get_node("%TacticsPreview").select(2)
	match_screen.get_node("%TacticsPreview").item_selected.emit(2)
	if match_screen.get_node("%Expected").text == expected_before:
		printerr("MATCH TEST tactic selection did not change probabilities.")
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

	main.get_node("%Lobby").get_node("%HomeTab").pressed.emit()
	var tactics_button := current_scene.get_node("%Lobby").get_node_or_null("%TeamTactics") as Button
	tactics_button.pressed.emit()
	var tactics_screen := current_scene.get_node_or_null("TacticsScreen") as Control
	if tactics_screen == null or "CURRENT · BALANCED" not in tactics_screen.get_node("%Current").text:
		printerr("Team tactics did not open with balanced default.")
		quit(1)
		return
	var profile: OptionButton = tactics_screen.get_node("%Profile")
	profile.select(1)
	profile.item_selected.emit(1)
	tactics_screen.get_node("%Apply").pressed.emit()
	if "CURRENT · CONTACT" not in tactics_screen.get_node("%Current").text:
		printerr("Tactics default was not saved.")
		quit(1)
		return
	tactics_screen.get_node("%Back").pressed.emit()

	var play := current_scene.get_node("%Lobby").get_node_or_null("%MatchTab") as Button
	if play == null:
		printerr("PLAY MATCH is missing.")
		quit(1)
		return
	play.pressed.emit()
	var screen := current_scene.get_node_or_null("PlayMatchScreen") as Control
	if screen == null or not screen.visible or match_screen.visible:
		printerr("Play and test screens were not separated.")
		quit(1)
		return
	var timer: Timer = screen.get_node("%PlayTimer")
	var phase: Label = screen.get_node("%Phase")
	var pause: Button = screen.get_node("%PauseResume")
	var speed: Button = screen.get_node("%Speed")
	screen.get_node("%Start").pressed.emit()
	screen.get_node("%Next").pressed.emit()
	screen.get_node("%Auto").pressed.emit()
	speed.pressed.emit()
	speed.pressed.emit()
	if timer.is_stopped() or not timer.one_shot or not is_equal_approx(timer.wait_time, 0.175):
		printerr("Auto play did not start a single 4× timer.")
		quit(1)
		return
	var before_tick: String = screen.get_node("%Spectator").get_node("%Log").text
	await timer.timeout
	if screen.get_node("%Spectator").get_node("%Log").text == before_tick:
		printerr("Timer did not advance the match.")
		quit(1)
		return
	pause.pressed.emit()
	var change: MenuButton = screen.get_node("%ChangeTactics")
	if change.disabled or "HOME CONTACT / AWAY BALANCED" not in screen.get_node("%TacticsStatus").text:
		printerr("Paused tactic action or starting snapshot is incorrect.")
		quit(1)
		return
	change.get_popup().id_pressed.emit(2)
	if "HOME POWER / AWAY BALANCED" not in screen.get_node("%TacticsStatus").text \
			or "HOME TACTICS · CONTACT → POWER" not in screen.get_node("%Spectator").get_node("%Log").text:
		printerr("Paused tactic or log did not update.")
		quit(1)
		return
	var paused_log: String = screen.get_node("%Spectator").get_node("%Log").text
	await create_timer(0.22).timeout
	if not timer.is_stopped() or phase.text != "Paused" or screen.get_node("%Spectator").get_node("%Log").text != paused_log:
		printerr("Paused match kept advancing.")
		quit(1)
		return
	pause.pressed.emit()
	if timer.is_stopped():
		printerr("Resume did not restart automatic progress.")
		quit(1)
		return
	screen.get_node("%Finish").pressed.emit()
	if not screen.is_processing() or not phase.text.begins_with("Finishing"):
		printerr("Quick finish did not schedule frame slices.")
		quit(1)
		return
	for frame in 180:
		if not screen.is_processing():
			break
		await process_frame
	var result: String = screen.get_node("%Result").text
	var records: String = screen.get_node("%Records").text
	if not timer.is_stopped() or not phase.text.begins_with("Final · Save successful") or result not in ["WIN", "LOSS", "DRAW"] \
			or "Thorn Lark" not in records or "PITCHER" not in records or "HOME RUNS" not in records \
			or "+20 XP" not in screen.get_node("%MatchGrowth").text \
			or "GOLD  +" not in screen.get_node("%MatchGold").text \
			or "CONTACT → POWER · 1 changes" not in screen.get_node("%TacticsStatus").text:
		printerr("The final screen or edited lineup is incorrect.")
		quit(1)
		return
	screen.get_node("%Start").pressed.emit()
	if "HOME CONTACT / AWAY BALANCED" not in screen.get_node("%TacticsStatus").text:
		printerr("In-game tactic leaked into the following match.")
		quit(1)
		return
	screen.get_node("%Auto").pressed.emit()
	if timer.is_stopped() or screen.get_node("%BoxScore").visible:
		printerr("Play again did not start a fresh match.")
		quit(1)
		return
	screen.get_node("%Back").pressed.emit()
	if not timer.is_stopped() or not play.is_visible_in_tree():
		printerr("Leaving the match did not stop the timer.")
		quit(1)
		return
	await process_frame
	if is_instance_valid(screen):
		printerr("The previous play screen and timer were not freed.")
		quit(1)
		return

	main.get_node("%Lobby").get_node("%Settings").pressed.emit()
	var balance := current_scene.get_node_or_null("%BalanceTest") as Button
	if balance == null:
		printerr("BALANCE TEST is missing.")
		quit(1)
		return
	balance.pressed.emit()
	var balance_screen := current_scene.get_node_or_null("BalanceScreen") as Control
	if balance_screen == null or not balance_screen.visible:
		printerr("Balance screen did not open.")
		quit(1)
		return
	var progress: ProgressBar = balance_screen.get_node("%Progress")
	balance_screen.get_node("%Run1000").pressed.emit()
	for frame in 10:
		await process_frame
		if progress.value > 0:
			break
	if not balance_screen.is_processing() or progress.value <= 0 or progress.value >= 1000:
		printerr("Balance batch did not yield with partial progress.")
		quit(1)
		return
	balance_screen.get_node("%Cancel").pressed.emit()
	var canceled_at := progress.value
	await process_frame
	if balance_screen.is_processing() or progress.value != canceled_at \
			or not balance_screen.get_node("%Status").text.begins_with("Canceled"):
		printerr("Canceled batch kept running.")
		quit(1)
		return
	balance_screen.get_node("%Run100").pressed.emit()
	for frame in 600:
		if not balance_screen.is_processing():
			break
		await process_frame
	if progress.value != 100 or "ERRORS  0" not in balance_screen.get_node("%Results").text:
		printerr("Balance batch did not complete with statistics.")
		quit(1)
		return
	balance_screen.get_node("%Back").pressed.emit()
	if not balance.is_visible_in_tree():
		printerr("Balance screen did not restore the main screen.")
		quit(1)
		return

	main.get_node("%Lobby").get_node("%HomeTab").pressed.emit()
	var growth_button := current_scene.get_node("%Lobby").get_node_or_null("%PlayerGrowth") as Button
	growth_button.pressed.emit()
	var growth_screen := current_scene.get_node_or_null("GrowthScreen") as Control
	if growth_screen == null:
		printerr("PLAYER GROWTH did not open.")
		quit(1)
		return
	for tile in growth_screen.get_node("%Cards").get_children():
		if "Thorn Lark" in tile.accessibility_name:
			tile.pressed.emit()
			break
	var train: Button = growth_screen.get_node("%Train")
	train.pressed.emit()
	train.pressed.emit()
	if "Level 2 · 50 XP" not in growth_screen.get_node("%Details").text \
			or "LEVEL UP" not in growth_screen.get_node("%Status").text:
		printerr("Training result, level-up or duplicate tap guard was incorrect.")
		quit(1)
		return
	growth_screen.get_node("%Back").pressed.emit()
	main.get_node("%Lobby").get_node("%Settings").pressed.emit()
	var save_button := current_scene.get_node_or_null("%SaveData") as Button
	save_button.pressed.emit()
	var save_screen := current_scene.get_node_or_null("SaveScreen") as Control
	if save_screen == null or "Completed: 1" not in save_screen.get_node("%Details").text:
		printerr("Only the completed user match should have been recorded.")
		quit(1)
		return
	save_screen.get_node("%SaveNow").pressed.emit()
	save_screen.get_node("%Reload").pressed.emit()
	if "Completed: 1" not in save_screen.get_node("%Details").text:
		printerr("Completed match was not reloaded.")
		quit(1)
		return
	save_screen.get_node("%Reset").pressed.emit()
	var confirm: ConfirmationDialog = save_screen.get_node("%ConfirmReset")
	if not confirm.visible or "Completed: 1" not in save_screen.get_node("%Details").text:
		printerr("Reset did not require confirmation.")
		quit(1)
		return
	confirm.hide()
	confirm.confirmed.emit()
	if "Completed: 0" not in save_screen.get_node("%Details").text:
		printerr("Confirmed reset did not clear history.")
		quit(1)
		return
	save_screen.get_node("%Back").pressed.emit()
	if not save_button.is_visible_in_tree():
		printerr("Save screen did not restore the main screen.")
		quit(1)
		return
	main.get_node("%Lobby").get_node("%HomeTab").pressed.emit()
	var recruit_button := current_scene.get_node("%Lobby").get_node_or_null("%RecruitPlayers") as Button
	recruit_button.pressed.emit()
	var recruit := current_scene.get_node_or_null("RecruitScreen") as Control
	if recruit == null or "60.0%" not in recruit.get_node("%Odds").text:
		printerr("Recruit screen or published odds were missing.")
		quit(1)
		return
	if not recruit.get_node("%OpenFive").disabled:
		printerr("Starter GOLD must not afford five packs.")
		quit(1)
		return
	recruit.get_node("%OpenOne").pressed.emit()
	recruit.get_node("%OpenOne").pressed.emit()
	if recruit.get_node("%Results").get_child_count() != 1 \
			or recruit.get_node("%Owned").text != "GOLD: 700  ·  Owned cards: 14":
		printerr("Pack cards were not displayed atomically or the same-frame guard failed.")
		quit(1)
		return
	recruit.get_node("%Collection").pressed.emit()
	var collection := current_scene.get_node_or_null("CollectionScreen") as Control
	if collection == null or "14 cards" not in collection.get_node("%Summary").text \
			or "62 players" not in collection.get_node("%Summary").text:
		printerr("Collection is missing newly acquired cards.")
		quit(1)
		return
	collection.get_node("%Duplicates").button_pressed = true
	var shown := collection.get_node("%Cards")
	if shown.get_child_count() == 0 or " · x2" not in shown.get_child(0).accessibility_name:
		printerr("Duplicate filter did not show the repeated player.")
		quit(1)
		return
	collection.get_node("%Back").pressed.emit()
	if not recruit_button.is_visible_in_tree():
		printerr("Collection did not return to the main screen.")
		quit(1)
		return
	var directory := ProjectSettings.globalize_path(current_scene.save_directory)
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)

	print("Main scene, developer tools, playable match, save, growth and recruitment passed.")
	quit(0)
