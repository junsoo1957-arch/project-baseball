extends SceneTree
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
class TestStore extends Store:
	var blocked := false
	func _rename(from: String, to: String) -> Error:
		if blocked and to.ends_with("/profile.json"):
			return ERR_CANT_CREATE
		return super._rename(from, to)
	func seed_duplicates() -> bool:
		var inventory := equipment_snapshot()
		for id in ["test-bat-a", "test-bat-b"]:
			inventory["items"].append({"id": id, "slot": "bat", "grade": "common", "upgrade": 0, "locked": false})
		return _save_transaction("", "", 0, false, {}, [], inventory)
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)
func _initialize() -> void:
	var catalog := Catalog.new()
	var directory := "user://craft-test-" + Crypto.new().generate_random_bytes(8).hex_encode()
	if not catalog.load_files():
		quit(1)
		return
	var store := TestStore.new(catalog, directory)
	if not store.open_profile() or not store.initialize_equipment() or not store.seed_duplicates():
		quit(1)
		return
	var gold := store.gold()
	var ids := PackedStringArray(["starter-bat", "test-bat-a", "test-bat-b"])
	check(store.set_equipment_lock("starter-bat", true), "lock")
	check(not store.salvage_item("starter-bat") and not store.fuse_items(ids), "lock protects")
	check(store.set_equipment_lock("starter-bat", false), "unlock")
	var batter := store.club.starter_id(store.club.batting_order()[0])
	check(store.equip_item("starter-bat", batter), "equip")
	check(not store.salvage_item("starter-bat") and not store.fuse_items(ids), "equipped protected")
	check(store.unequip_item("starter-bat"), "unequip")
	check(not store.fuse_items(PackedStringArray(["starter-bat", "starter-bat", "test-bat-a"])), "duplicate rejected")
	store.blocked = true
	check(not store.salvage_item("starter-helmet") and not store.fuse_items(ids), "failed save rejected")
	check(store.equipment_snapshot()["items"].size() == 8 and store.equipment_snapshot().get("materials", 0) == 0, "failed save unchanged")
	store.blocked = false
	check(store.salvage_item("starter-helmet") and not store.salvage_item("starter-helmet"), "salvage once")
	check(store.fuse_items(ids) and not store.fuse_items(ids), "fusion once")
	var reopened := Store.new(catalog, directory)
	check(reopened.open_profile(), "reopen")
	var inventory := reopened.equipment_snapshot()
	check(inventory["items"].size() == 5 and inventory.get("materials", 0) == 5, "craft saved")
	var count := 0
	for item in inventory["items"]:
		if item["slot"] == "bat" and item["grade"] == "uncommon":
			count += 1
	check(count == 1 and reopened.gold() == gold, "one output and wallet unchanged")
	var absolute := ProjectSettings.globalize_path(directory)
	for name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute)
	print("Equipment crafting failures: ", failures)
	quit(0 if failures == 0 else 1)
