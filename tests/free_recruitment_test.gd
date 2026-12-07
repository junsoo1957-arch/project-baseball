extends SceneTree

const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Codec = preload("res://scripts/infrastructure/profile_codec.gd")
const Free = preload("res://scripts/services/free_recruitment.gd")
const Pack = preload("res://scripts/services/recruit_pack.gd")
const Recruit = preload("res://scenes/recruit/recruit_screen.tscn")

class FailingStore extends Store:
	var reject_target := ""

	func _rename(from: String, to: String) -> Error:
		if not reject_target.is_empty() and to.ends_with(reject_target):
			return ERR_CANT_CREATE
		return super._rename(from, to)


var catalog := Catalog.new()
var now := 1780000000
var failures := 0
var paths: Array[String] = []


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, reason: String) -> void:
	if not condition:
		failures += 1
		printerr(reason)


func _path() -> String:
	var directory := "user://free-recruit-test-" + Crypto.new().generate_random_bytes(8).hex_encode()
	paths.append(directory)
	return directory


func _store(directory: String) -> FailingStore:
	return FailingStore.new(catalog, directory, func(): return now)


func _save_text(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		check(false, "Could not write fixture " + path)
		return
	file.store_string(content)
	file.close()


func run() -> void:
	if not catalog.load_files() or not catalog.enable_signatures():
		quit(1)
		return
	_test_policy()
	_test_persistence()
	_test_legacy()
	await _test_ui()
	for path in paths:
		for file in DirAccess.get_files_at(path):
			DirAccess.remove_absolute(path.path_join(file))
		DirAccess.remove_absolute(path)
	print("Free recruitment failures: ", failures)
	quit(int(failures > 0))


func _test_policy() -> void:
	var paid_config: Variant = JSON.parse_string(FileAccess.get_file_as_string(Pack.CONFIG))
	var ordinary := Pack.new()
	var free := Free.new()
	var config := {"schema_version": 1, "packs": {
		"starter": {"claims": 1, "cards": 5}, "daily": {"claims": 2, "cards": 1}}, "odds_override": {}}
	check(ordinary.configure(paid_config, catalog) and free.configure(config, paid_config, catalog),
		"Free pack policy supports separate configurable limits and sizes")
	check(free.pack.grade_probabilities() == ordinary.grade_probabilities(), "Default odds differ from GOLD pack")
	config["odds_override"] = {"grade_probabilities": {"C": 0, "B": 0, "A": 1}, "signature_probability": 0}
	check(free.configure(config, paid_config, catalog), "Free-only odds override rejected")
	check(free.pack.grade_probabilities()["A"] == 1.0 and ordinary.grade_probabilities()["A"] < 1.0,
		"Free-only odds must not change GOLD probabilities")
	config["odds_override"]["signature_probability"] = -1
	check(not free.configure(config, paid_config, catalog), "Invalid odds override accepted")


func _test_persistence() -> void:
	var directory := _path()
	var store := _store(directory)
	check(store.open_profile(), "New profile")
	var gold := store.gold()
	var cards := store.club.card_ids().size()
	var daily_time := now
	check(store.claim_free_recruitment("starter") and store.last_recruitment_is_free(), "Starter claim")
	check(not store.claim_free_recruitment("starter") and store.club.card_ids().size() == cards + 1,
		"Starter must grant one pack only")
	check(store.claim_free_recruitment("daily") and store.gold() == gold, "Daily claim on the first day uses no GOLD")
	check(not store.claim_free_recruitment("daily") and store.club.card_ids().size() == cards + 2,
		"Duplicate daily tap grants no card")
	store = _store(directory)
	check(store.open_profile() and not store.claim_free_recruitment("daily") and not store.claim_free_recruitment("starter"),
		"Restart preserves both claim limits")
	now = daily_time - 86400
	check(store.free_recruitment_offer("daily").get("status") == "clock" and not store.claim_free_recruitment("daily"),
		"Clock rollback must not grant an older day")
	now = (Free.utc_day(daily_time) + 1) * Free.DAY_SECONDS
	store.economy.recruitment_card_limit = cards + 2
	check(store.free_recruitment_offer("daily").get("status") == "full" and not store.claim_free_recruitment("daily"),
		"Capacity rejection must not consume the next claim")
	store.economy.recruitment_card_limit += 10
	store.reject_target = "/recruitment.pending.json"
	var before := JSON.stringify(store.snapshot())
	check(not store.claim_free_recruitment("daily") and store.has_pending_recruitment()
		and JSON.stringify(store.snapshot()) == before, "Journal failure changed saved state")
	store.reject_target = "/profile.json"
	check(not store.save_now() and JSON.stringify(store.snapshot()) == before, "Profile replacement failure partially granted")
	var journal_path := directory.path_join("recruitment.pending.json")
	var journal := FileAccess.get_file_as_string(journal_path)
	var packet: Variant = JSON.parse_string(journal)
	check(packet is Dictionary and packet.get("free_kind") == "daily", "Failed write did not retain the free claim journal")
	if packet is not Dictionary:
		return
	var player_id: String = packet["players"][0]
	var card_id := "recruit-%s-0" % packet["operation_id"]
	# Simulate a process exit with a damaged primary. Recovery must use the old backup and staged draw.
	_save_text(directory.path_join("profile.json"), "{")
	now -= 86400
	store = _store(directory)
	check(store.open_profile() and not store.has_pending_recruitment(), "Journal not recovered with an earlier clock")
	check(store.club.find_card(card_id) != null and store.club.find_card(card_id).player_id == player_id
		and store.club.card_ids().size() == cards + 3 and store.gold() == gold,
		"Recovery must return the same card exactly once with no charge")
	check(store.free_recruitment_offer("daily").get("status") == "clock", "Recovered claim must retain its original timestamp")
	_save_text(journal_path, journal)
	store = _store(directory)
	check(store.open_profile() and store.club.card_ids().size() == cards + 3 and not FileAccess.file_exists(journal_path),
		"Stale journal after a committed write must not replay")
	now = int(packet["claimed_at"])
	check(not store.claim_free_recruitment("daily"), "Recovered daily claim became available again")
	check(not store.recruit(Free.PREFIX + "starter-1", PackedStringArray([player_id])), "GOLD path accepted a reserved ID")
	var price := store.facility_recruit_cost(1)
	check(store.recruit("paid-after-free", PackedStringArray([player_id])) and store.gold() == gold - price,
		"GOLD recruitment price changed after free claim")


func _test_legacy() -> void:
	var directory := _path()
	var store := _store(directory)
	check(store.open_profile(), "Legacy seed profile")
	var legacy := store.snapshot()
	legacy["extensions"]["recruitment"].erase("free")
	_save_text(directory.path_join("profile.json"), JSON.stringify(legacy))
	_save_text(directory.path_join("profile.backup.json"), JSON.stringify(legacy))
	store = _store(directory)
	check(store.open_profile() and store.free_recruitment_offer("starter").is_empty(), "Legacy profile became a new user")
	check(store.claim_free_recruitment("daily") and not store.claim_free_recruitment("starter"),
		"Legacy profile could not take its daily offer")
	var damaged := store.snapshot()
	damaged["extensions"]["recruitment"]["free"]["daily_claims"] = -1
	check(not Codec.valid_profile(damaged), "Codec accepted an invalid free quota")


func _test_ui() -> void:
	var store := _store(_path())
	check(store.open_profile(), "UI test profile")
	root.get_node("Presentation").options["effects"] = false
	var ui: Control = Recruit.instantiate()
	root.add_child(ui)
	ui.setup(store, catalog)
	await process_frame
	var gold := store.gold()
	var daily: Button = ui.get_node("%FreeDaily")
	check(daily.visible and not daily.disabled, "Daily offer not reachable in the recruitment screen")
	daily.pressed.emit()
	await process_frame
	await process_frame
	check(ui.get_node("%ResultLayer").visible and not ui.get_node("%Again").visible and store.gold() == gold,
		"Free result must not offer a paid retry or charge GOLD")
	ui.close_results()
	check(daily.disabled and ui.get_node("%OpenOne").visible and not ui.get_node("%OpenOne").disabled,
		"Free claim did not disable only the daily offer")
	ui.queue_free()
	await process_frame
