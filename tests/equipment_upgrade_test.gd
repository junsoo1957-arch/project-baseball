extends SceneTree
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Equipment = preload("res://scripts/domain/equipment_inventory.gd")
class FixedStore extends Store:
	var blocked := false
	func _upgrade_roll() -> int:
		return 99
	func _rename(from: String, to: String) -> Error:
		if blocked and to.ends_with("/profile.json"):
			return ERR_CANT_CREATE
		return super._rename(from, to)
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)
func _initialize() -> void:
	var catalog := Catalog.new()
	var directory := "user://equipment-upgrade-" + Crypto.new().generate_random_bytes(8).hex_encode()
	if not catalog.load_files():
		quit(1)
		return
	var store := FixedStore.new(catalog, directory)
	if not store.open_profile() or not store.initialize_equipment():
		quit(1)
		return
	# Fund the material requirement using an actual salvage operation.
	check(store.salvage_item("starter-helmet"), "material funding")
	var gold := store.gold()
	var id := "starter-bat"
	check(not store.upgrade_item("unknown", "missing"), "unknown item rejected")
	store.blocked = true
	check(not store.upgrade_item(id, "first") and store.gold() == gold and store.equipment_snapshot()["items"][0]["upgrade"] == 0, "atomic failure")
	store.blocked = false
	for target in range(1, 4):
		check(store.upgrade_item(id, str(target)) and store.last_upgrade.get("success", false), "guaranteed low upgrade")
		gold -= Equipment.upgrade_cost("common", target)
	check(store.gold() == gold, "gold debited")
	check(store.upgrade_item(id, "3") and store.gold() == gold, "duplicate operation not charged")
	check(not store.upgrade_item("starter-helmet", "3"), "operation collision rejected")
	check(store.upgrade_item(id, "fail1") and not store.last_upgrade.get("success", true), "failure retained")
	gold -= Equipment.upgrade_cost("common", 4)
	check(store.equipment_snapshot()["pity"].get(id, 0) == 1, "pity recorded")
	check(store.equipment_snapshot().get("materials", 0) == 4, "material debited")
	var resumed := FixedStore.new(catalog, directory)
	if not resumed.open_profile():
		quit(1)
		return
	check(resumed.gold() == gold and resumed.equipment_snapshot()["pity"].get(id, 0) == 1, "restart restores pity and wallet")
	check(resumed.upgrade_item(id, "fail2") and not resumed.last_upgrade.get("success", true), "second failure")
	check(resumed.upgrade_item(id, "pity3") and resumed.last_upgrade.get("success", false), "third attempt guaranteed")
	check(resumed.equipment_snapshot()["items"][0]["upgrade"] == 4 and not resumed.equipment_snapshot()["pity"].has(id), "pity resets on success")
	check(resumed.gold() == gold - 2 * Equipment.upgrade_cost("common", 4), "all attempts charged once")
	for target in range(1, 16):
		check(Equipment.upgrade_result(target, Equipment.pity_limit(target) - 1, 99), "guarantee at target %d" % target)
	check(Equipment.upgrade_bonus(15) == 6, "max upgrade bonus")
	var absolute := ProjectSettings.globalize_path(directory)
	for name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute)
	print("Equipment upgrade failures: ", failures)
	quit(0 if failures == 0 else 1)
