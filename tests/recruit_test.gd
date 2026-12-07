extends SceneTree

const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Pack = preload("res://scripts/services/recruit_pack.gd")
const Card = preload("res://scripts/domain/player_card.gd")
const Collection = preload("res://scenes/roster/collection_screen.tscn")
const PREFIX := "user://test-recruit-"

class FailedStore extends Store:
	var block := false

	func _rename(from: String, to: String) -> Error:
		return ERR_CANT_CREATE if block and to.ends_with("/profile.json") else super._rename(from, to)

var _catalog := Catalog.new()
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not _catalog.load_files():
		printerr(_catalog.last_error)
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--recover" and args[1].begins_with(PREFIX):
		var recovered := Store.new(_catalog, args[1])
		var success := recovered.open_profile()
		quit(0 if success and recovered.club.card_ids().size() == 19
			and recovered.last_recruitment.size() == 5 else 1)
		return
	_test_distribution()
	_test_saves()
	if _failures == 0:
		print("Player pools, recruitment transactions, restart and large collection passed.")
	quit(1 if _failures else 0)


func _test_distribution() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Pack.CONFIG))
	var pack := Pack.new()
	if not pack.configure(config, _catalog):
		_check(false, "Could not configure recruitment.")
		return
	var positions: Dictionary = {}
	var grades: Dictionary = {}
	var pool_sizes := {"A": 0, "B": 0, "C": 0}
	var counts: Dictionary = {}
	for id in _catalog.player_ids():
		var player := _catalog.find_player(id)
		var grade: String = player["grade"]
		grades[id] = grade
		pool_sizes[grade] += 1
		positions[player["position"]] = positions.get(player["position"], 0) + 1
		counts[id] = 0
	_check(grades.size() == 62 and positions.size() == 10, "Unexpected catalog size or positions.")
	for count in positions.values():
		_check(count >= 6, "Position was underrepresented.")
	var rng := RandomNumberGenerator.new()
	var replay := RandomNumberGenerator.new()
	rng.seed = 12012
	replay.seed = 12012
	for index in 40:
		_check(pack.draw(5, rng) == pack.draw(5, replay), "Seeded pool draw diverged.")
	rng.seed = 12012
	var observed := {"A": 0, "B": 0, "C": 0}
	for batch in 20000:
		for id in pack.draw(5, rng):
			observed[grades[id]] += 1
			counts[id] += 1
	var weights := pack.grade_probabilities()
	for grade in weights:
		var expected: float = weights[grade] * 100000
		_check(absf(observed[grade] - expected) < 6 * sqrt(expected * (1 - weights[grade])),
			"Grade distribution outside tolerance.")
	for id in counts:
		var grade: String = grades[id]
		var expected: float = float(observed[grade]) / pool_sizes[grade]
		_check(absf(counts[id] - expected) < 6 * sqrt(expected),
			"Within-grade distribution outside tolerance.")
	print("100,000 draws · seed 12012 · C %d · B %d · A %d · pools %s" % [
		observed["C"], observed["B"], observed["A"], pool_sizes])
	config["test_defaults"]["grade_probabilities"]["A"] = -0.1
	_check(not pack.configure(config, _catalog), "Invalid odds accepted.")
	var empty := Catalog.new()
	_check(not pack.configure(JSON.parse_string(FileAccess.get_file_as_string(Pack.CONFIG)), empty)
		and pack.draw(2, rng).is_empty(), "Empty pool or unsupported pack accepted.")


func _test_saves() -> void:
	var directory := PREFIX + Crypto.new().generate_random_bytes(8).hex_encode()
	var store := FailedStore.new(_catalog, directory)
	if not store.open_profile():
		_check(false, "Failed to create starter profile.")
		return
	var club := store.club
	var starter := club.find_card(club.starter_id("SS"))
	starter.level = 3
	starter.experience = 100
	var match_result := {"match_id": "legacy", "opponent": "Legacy", "result": "WIN",
		"runs_for": 1, "runs_against": 0}
	_check(store.record_result(match_result), "Old-format save fixture failed.")
	var baseline := store.snapshot()
	_check(baseline["extensions"]["recruitment"].get("operations", {}).is_empty()
		and baseline["schema_version"] == 1 and club.card_ids().size() == 13,
		"Fresh profile must keep v1 and have no applied recruitment operations.")
	_check(store.recruit("one", PackedStringArray(["draft-ss-01"]), true) and club.card_ids().size() == 14
		and not store.last_recruitment[0]["duplicate"]
		and club.starter_id("SS") == starter.card_instance_id, "One recruit failed or displaced the starter.")
	var recruits := PackedStringArray(["test-cinder-01", "draft-ss-02", "draft-ss-02", "draft-sp-01", "draft-c-01"])
	var path := directory.path_join("profile.json")
	var previous_data := FileAccess.get_file_as_string(path)
	store.block = true
	_check(not store.recruit("five", recruits, true) and store.has_pending_recruitment()
		and club.card_ids().size() == 14 and FileAccess.get_file_as_string(path) == previous_data,
		"Failed pack was partially saved.")
	_check(not store.recruit("other", PackedStringArray(["draft-ss-03"]), true), "A new draw replaced the pending pack.")
	var output: Array = []
	var exit_code := OS.execute(OS.get_executable_path(), ["--headless", "--path",
		ProjectSettings.globalize_path("res://"), "--script", "res://tests/recruit_test.gd",
		"--", "--recover", directory], output, true)
	_check(exit_code == 0, "New process failed to restore exact pending draw: %s" % str(output))
	var reopened := Store.new(_catalog, directory)
	if not reopened.open_profile():
		_check(false, "Could not reopen the committed pack.")
		return
	_check(reopened.recruit("five", recruits, true) and reopened.club.card_ids().size() == 19
		and reopened.last_recruitment[0]["duplicate"] and not reopened.last_recruitment[1]["duplicate"]
		and reopened.last_recruitment[2]["duplicate"], "Operation dedup or duplicate labels failed.")
	var journal_path := directory.path_join("recruitment.pending.json")
	var journal := FileAccess.open(journal_path, FileAccess.WRITE)
	journal.store_string(JSON.stringify({"user_id": baseline["user_id"], "operation_id": "five",
		"players": Array(recruits), "cost": 0}))
	journal.close()
	_check(reopened.open_profile() and reopened.club.card_ids().size() == 19
		and not FileAccess.file_exists(journal_path), "Already committed journal awarded the pack twice.")
	for index in recruits.size():
		var card := reopened.club.find_card("recruit-five-%d" % index)
		_check(card != null and card.player_id == recruits[index] and card.level == 1 and card.experience == 0,
			"Recruited card or instance ID did not restore.")
	var saved: Dictionary = reopened.snapshot()["matches"]
	_check(saved["completed"] == 1 and saved["wins"] == 1 and saved["runs_for"] == 1
		and saved["applied_ids"].has("legacy") and saved["recent"][0]["match_id"] == "legacy"
		and reopened.club.find_card(starter.card_instance_id).experience == 100
		and reopened.club.find_card(starter.card_instance_id).level == 3, "Existing records were changed.")
	_check(reopened.club.assign_starter("SS", "recruit-five-1").is_empty()
		and reopened.train_card("recruit-five-1")
		and reopened.club.find_card("recruit-five-1").experience == 30
		and reopened.club.find_card("recruit-five-2").experience == 0, "Recruit assignment or independent training failed.")

	for index in 1000:
		reopened.club.register_card(Card.new("load-test-%d" % index, "draft-ss-01"), _catalog.find_player("draft-ss-01"))
	var collection := Collection.instantiate()
	root.add_child(collection)
	var started := Time.get_ticks_usec()
	collection.setup(reopened, _catalog)
	var elapsed := Time.get_ticks_usec() - started
	var list: GridContainer = collection.get_node("%Cards")
	_check(list.get_child_count() == 100 and "1019 cards" in collection.get_node("%Summary").text
		and not collection.get_node("%Next").disabled, "Large collection was not paginated.")
	collection.get_node("%Next").pressed.emit()
	_check(collection.get_node("%Page").text.begins_with("101"), "Collection next page failed.")
	var positions: OptionButton = collection.get_node("%Position")
	for index in positions.item_count:
		if positions.get_item_text(index) == "SP":
			positions.select(index)
			positions.item_selected.emit(index)
			break
	_check(list.get_child_count() == 3 and " · SP · " in list.get_child(0).accessibility_name, "Position filtering was incorrect.")
	var sort: OptionButton = collection.get_node("%Sort")
	sort.select(1)
	sort.item_selected.emit(1)
	_check(" · A · " in list.get_child(0).accessibility_name, "Grade order was incorrect.")
	print("1,019 cards: page setup %.1f ms, capped at 100 visible rows" % (elapsed / 1000.0))
	collection.queue_free()
	var absolute := ProjectSettings.globalize_path(directory)
	for name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
