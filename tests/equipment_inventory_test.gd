extends SceneTree
const Equipment = preload("res://scripts/domain/equipment_inventory.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Codec = preload("res://scripts/infrastructure/profile_codec.gd")
class FailedStore extends Store:
	var block_primary := false
	func _rename(from: String, to: String) -> Error:
		if block_primary and to.ends_with("/profile.json"):
			return ERR_CANT_CREATE
		return super._rename(from, to)
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)
func _initialize() -> void:
	var catalog := Catalog.new()
	if not catalog.load_files():
		quit(1)
		return
	var directory := "user://equipment-test-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var store := FailedStore.new(catalog, directory)
	if not store.open_profile():
		quit(1)
		return
	var original: Dictionary = JSON.parse_string(JSON.stringify(store.snapshot()))
	check(Codec.valid_profile(original) and store.equipment_snapshot().is_empty(), "legacy save compatible")
	var starter := Equipment.starter()
	check(Equipment.valid(starter) and starter["items"].size() == 6, "starter valid")
	check(Equipment.base_bonus("legendary") == 7 and Equipment.base_bonus("invalid") == 0, "grade table")
	var invalid := starter.duplicate(true)
	invalid["items"].append(invalid["items"][0].duplicate(true))
	check(not Equipment.valid(invalid), "duplicate ID rejected")
	invalid = starter.duplicate(true)
	invalid["items"][0]["upgrade"] = 16
	check(not Equipment.valid(invalid), "upgrade overflow rejected")
	invalid = starter.duplicate(true)
	invalid["items"][0]["grade"] = "unknown"
	check(not Equipment.valid(invalid), "unknown grade rejected")
	store.block_primary = true
	check(not store.initialize_equipment() and store.equipment_snapshot().is_empty(), "failed save does not publish")
	store.block_primary = false
	check(store.initialize_equipment() and store.initialize_equipment(), "idempotent initialization")
	var reopened := Store.new(catalog, directory)
	check(reopened.open_profile(), "reopen")
	check(JSON.stringify(JSON.parse_string(JSON.stringify(starter))) == JSON.stringify(reopened.equipment_snapshot()), "inventory persisted")
	check(reopened.initialize_equipment() and reopened.equipment_snapshot()["items"].size() == 6, "no duplicate starter items")
	var current: Dictionary = JSON.parse_string(JSON.stringify(reopened.snapshot()))
	for key in ["club", "matches"]:
		check(JSON.stringify(current[key]) == JSON.stringify(original[key]), "unchanged " + key)
	check(JSON.stringify(current["extensions"]["currency"]) == JSON.stringify(original["extensions"]["currency"]), "wallet unchanged")
	var broken := reopened.snapshot()
	broken["extensions"]["equipment"] = invalid
	check(not Codec.valid_profile(broken), "invalid inventory rejected by codec")
	var absolute := ProjectSettings.globalize_path(directory)
	for name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute)
	print("Equipment inventory failures: ", failures)
	quit(0 if failures == 0 else 1)
