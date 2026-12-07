extends SceneTree
## One real profile exercises both integration routes and reopens the combined save.

const Main = preload("res://scenes/main/main.tscn")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Auto = preload("res://scripts/services/auto_match.gd")

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr(message)


func run() -> void:
	var directory := "user://test-match-free-recruit-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var main: Control = Main.instantiate()
	main.save_directory = directory
	root.add_child(main)
	await process_frame
	var store: Store = main._store
	if store == null or store.club == null:
		quit(1)
		return
	var original_gold := store.gold()
	var original_cards := store.club.card_ids().size()

	main.get_node("%Lobby").get_node("%RecruitPlayers").pressed.emit()
	await process_frame
	var recruit: Control = main._recruit_screen
	recruit.get_node("%FreeDaily").pressed.emit()
	await process_frame
	await process_frame
	check(store.gold() == original_gold and store.club.card_ids().size() == original_cards + 1,
		"Daily pack from the lobby must add exactly one card for zero GOLD")
	if store.last_recruitment.is_empty():
		quit(1)
		return
	var id: String = store.last_recruitment[0]["card_instance_id"]
	recruit.close_results()
	recruit.get_node("%Back").pressed.emit()
	await process_frame

	main.get_node("%Lobby").get_node("%AutoMatch").pressed.emit()
	await process_frame
	var play: Control = main._play_screen
	check(play._game.phase == Auto.Phase.AUTO and play._director != null,
		"The automatic route must launch the presentation director")
	play._game._rng.seed = 11
	play.get_node("%Finish").pressed.emit()
	for frame in 1000:
		if play._game.phase == Auto.Phase.FINAL:
			break
		await process_frame
	check(play._game.phase == Auto.Phase.FINAL and play.get_node("%BoxScore").visible,
		"Fast finish in the integrated match must reach the final screen")
	var snapshot := store.snapshot()
	var matches: Dictionary = snapshot["matches"]
	var match_id: String = play._game.state()["match_id"]
	check(matches["completed"] == 1 and matches["applied_ids"].has(match_id)
		and store.gold() > original_gold, "Match result and GOLD must be saved exactly once")
	var experiences := 0
	for card in snapshot["club"]["cards"]:
		experiences += int(card["experience"])
	check(experiences > 0, "Completed match did not save player XP")

	var reopened := Store.new(main._catalog, directory)
	check(reopened.open_profile() and reopened.club.find_card(id) != null
		and reopened.gold() == store.gold() and reopened.snapshot()["matches"]["completed"] == 1
		and not reopened.claim_free_recruitment("daily"),
		"The reloaded profile must keep the free card, daily lock, and match reward")
	check(reopened.record_result(matches["recent"][0], play._game.completed_home_participants())
		and reopened.gold() == store.gold() and reopened.snapshot()["matches"]["completed"] == 1,
		"Replaying the database request must not add another match reward")
	main.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)
	print("Match and free recruitment integration failures: ", failures)
	quit(int(failures != 0))
