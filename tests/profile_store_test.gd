extends SceneTree

const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Codec = preload("res://scripts/infrastructure/profile_codec.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const TEST_PREFIX := "user://test-profile-"

class FailedReplaceStore extends Store:
	var block_primary := false

	func _rename(from: String, to: String) -> Error:
		if block_primary and to.ends_with("/profile.json"):
			return ERR_CANT_CREATE
		return super._rename(from, to)


var _catalog := Catalog.new()
var _failures := 0


func _initialize() -> void:
	if not _catalog.load_files():
		printerr(_catalog.last_error)
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--verify-relaunch" and args[1].begins_with(TEST_PREFIX):
		call_deferred("_verify_relaunch", args[1])
		return
	var directory := TEST_PREFIX + Crypto.new().generate_random_bytes(8).hex_encode()
	_test_roundtrip(directory)
	_test_failures(directory)
	_test_recovery_and_versions(directory)
	var absolute := ProjectSettings.globalize_path(directory)
	for name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute)
	if _failures == 0:
		print("Profile creation, restart, transactions, deduplication, recovery and version protection passed.")
	quit(1 if _failures > 0 else 0)


func _test_roundtrip(directory: String) -> void:
	var store := Store.new(_catalog, directory)
	if not store.open_profile():
		_check(false, "Could not create new save: " + store.status)
		return
	var first := store.snapshot()
	_check(not first["user_id"].is_empty() and not store.club.club_id.is_empty()
		and first["matches"]["completed"] == 0 and first["schema_version"] == 1,
		"Invalid new profile.")
	var club := store.club
	var initial_ids := club.card_ids()
	var replacement := ""
	for id in club.reserve_ids():
		if club.find_card(id).player_id == "test-thorn":
			replacement = id
	_check(club.assign_starter("SS", replacement).is_empty() and club.move_batter(0, 8),
		"Could not edit lineup.")
	club.find_card(replacement).level = 5
	club.find_card(replacement).experience = 777
	_check(store.club_changed(), "Lineup autosave failed.")

	var reopened := Store.new(_catalog, directory)
	_check(reopened.open_profile() and reopened.snapshot()["user_id"] == first["user_id"]
		and reopened.club.card_ids() == initial_ids and reopened.club.starter_id("SS") == replacement
		and reopened.club.batting_order()[8] == "SS" and reopened.club.find_card(replacement).level == 5
		and reopened.club.find_card(replacement).experience == 777, "IDs, lineup or growth failed to restore.")
	var copies := 0
	for id in reopened.club.card_ids():
		copies += int(reopened.club.find_card(id).player_id == "test-cinder-01")
	_check(copies == 2, "Duplicate player cards were lost.")
	for index in 22:
		_check(reopened.record_result(_result(str(index))), "Could not save match %d." % index)
	_check(reopened.record_result(_result("0")), "Old match retry failed.")
	var stats: Dictionary = reopened.snapshot()["matches"]
	_check(stats["completed"] == 22 and stats["wins"] == 22 and stats["runs_for"] == 88
		and stats["recent"].size() == 20 and stats["recent"][0]["match_id"] == "21"
		and stats["applied_ids"].has("0"), "Match history or deduplication is wrong.")
	var output: Array = []
	var exit_code := OS.execute(OS.get_executable_path(), ["--headless", "--path",
		ProjectSettings.globalize_path("res://"), "--script", "res://tests/profile_store_test.gd",
		"--", "--verify-relaunch", directory], output, true)
	_check(exit_code == 0, "New-process reload failed: %s" % str(output))


func _verify_relaunch(directory: String) -> void:
	var scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	var main := scene.instantiate()
	main.save_directory = directory
	root.add_child(main)
	main.get_node("%SaveData").pressed.emit()
	var screen := main.get_node_or_null("SaveScreen")
	_check(screen != null and "Completed: 22" in screen.get_node("%Details").text,
		"Restart could not restore persisted data into SAVE DATA.")
	if screen != null:
		screen.get_node("%Back").pressed.emit()
	main.get_node("%Lobby").get_node("%MyTeam").pressed.emit()
	var team := main.get_node_or_null("TeamScreen")
	_check(team != null and "9 · SS · Thorn Lark" in team.get_node("%LineupRows").get_child(8).text.replace("\n", " · "),
		"Restart could not restore the lineup into MY TEAM.")
	quit(1 if _failures > 0 else 0)


func _test_failures(directory: String) -> void:
	var store := FailedReplaceStore.new(_catalog, directory)
	if not store.open_profile():
		_check(false, "Could not prepare failed-save fixture.")
		return
	var path := directory.path_join("profile.json")
	var original := FileAccess.get_file_as_string(path)
	var temporary := ProjectSettings.globalize_path(path + ".tmp")
	_check(DirAccess.make_dir_absolute(temporary) == OK, "Could not block the temporary file.")
	_check(not store.record_result(_result("pending")) and FileAccess.get_file_as_string(path) == original
		and store.snapshot()["matches"]["completed"] == 22, "Failed temporary write changed the save.")
	DirAccess.remove_absolute(temporary)
	store.block_primary = true
	_check(not store.save_now() and FileAccess.get_file_as_string(path) == original
		and store.snapshot()["matches"]["completed"] == 22, "Failed rename changed the main save.")
	var backup := directory.path_join("profile.backup.json")
	_check(Codec.valid_profile(JSON.parse_string(FileAccess.get_file_as_string(backup))),
		"Failed rename lost the valid backup.")
	store.block_primary = false
	_check(store.flush_if_needed() and store.record_result(_result("pending"))
		and store.snapshot()["matches"]["completed"] == 23, "Retry lost or duplicated the match.")
	_check(store.record_result(_result("loss", 1, 3)) and store.record_result(_result("draw", 2, 2))
		and store.snapshot()["matches"]["losses"] == 1 and store.snapshot()["matches"]["draws"] == 1,
		"Result counts were not saved accurately.")


func _test_recovery_and_versions(directory: String) -> void:
	var path := directory.path_join("profile.json")
	var backup := directory.path_join("profile.backup.json")
	var backup_contents := FileAccess.get_file_as_string(backup)
	_write(path, "{broken")
	var blocked_reset := FailedReplaceStore.new(_catalog, directory)
	blocked_reset.block_primary = true
	_check(not blocked_reset.reset_profile() and FileAccess.get_file_as_string(backup) == backup_contents
		and FileAccess.get_file_as_string(path) == "{broken", "Failed reset damaged the only valid backup.")
	var recovered := Store.new(_catalog, directory)
	_check(recovered.open_profile() and recovered.status.begins_with("Recovered")
		and recovered.snapshot()["matches"]["completed"] == 24
		and FileAccess.get_file_as_string(backup) == backup_contents, "Backup recovery failed.")
	var normal := FileAccess.get_file_as_string(path)
	_write(path, '{"schema_version":2}')
	var future := Store.new(_catalog, directory)
	_check(not future.open_profile() and not future.reset_profile() and not recovered.save_now()
		and FileAccess.get_file_as_string(path) == '{"schema_version":2}'
		and FileAccess.get_file_as_string(backup) == backup_contents, "Future version was overwritten.")
	_write(path, normal)
	_write(backup, '{"schema_version":99}')
	_check(not recovered.save_now() and FileAccess.get_file_as_string(path) == normal
		and FileAccess.get_file_as_string(backup) == '{"schema_version":99}', "Future backup was overwritten.")
	_write(backup, backup_contents)

	var bad: Dictionary = JSON.parse_string(normal)
	bad["club"]["cards"][0]["player_id"] = "unknown"
	_write(path, JSON.stringify(bad))
	bad = JSON.parse_string(backup_contents)
	bad["club"]["lineup"]["SS"] = "unowned-card"
	_write(backup, JSON.stringify(bad))
	var malformed := Store.new(_catalog, directory)
	_check(not malformed.open_profile() and malformed.club == null
		and "unowned-card" in FileAccess.get_file_as_string(backup), "Invalid files triggered automatic reset.")
	_check(malformed.reset_profile() and malformed.snapshot()["matches"]["completed"] == 0,
		"Explicit reset did not create a clean profile.")


func _write(path: String, value: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null and file.store_string(value), "Could not prepare fixture: " + path)
	if file != null:
		file.close()


func _result(id: String, runs_for: int = 4, runs_against: int = 1) -> Dictionary:
	return {"match_id": id, "opponent": "Away Club", "runs_for": runs_for, "runs_against": runs_against,
		"result": "DRAW" if runs_for == runs_against else ("WIN" if runs_for > runs_against else "LOSS")}


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
