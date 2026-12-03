extends SceneTree
const Drop = preload("res://scripts/domain/equipment_drop.gd")
const Equipment = preload("res://scripts/domain/equipment_inventory.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)
func _initialize() -> void:
	var ext := {}
	var item := Drop.season_drop(ext, {"season_id": "test:tier-3", "rank": 1})
	check(item.get("grade") == "legendary", "champion guaranteed legendary")
	check(Equipment.valid(ext["equipment"]), "valid inventory")
	check(Drop.season_drop(ext, {"season_id": "test:tier-3", "rank": 1}).is_empty(), "same item not added twice")
	var winning_id := ""
	for n in range(1000):
		var probe := {}
		if not Drop.match_drop(probe, str(n), "WIN").is_empty():
			winning_id = str(n)
			break
	check(not winning_id.is_empty(), "winning drop seed found")
	var catalog := Catalog.new()
	var directory := "user://equipment-drop-" + Crypto.new().generate_random_bytes(8).hex_encode()
	if not catalog.load_files():
		quit(1)
		return
	var store := Store.new(catalog, directory)
	if not store.open_profile():
		quit(1)
		return
	var result := {"match_id": winning_id, "opponent": "Away Club", "runs_for": 4, "runs_against": 1, "result": "WIN"}
	check(store.record_result(result), "match saved")
	check(store.equipment_snapshot().get("items", []).size() == 7, "match reward granted")
	check(store.record_result(result) and store.equipment_snapshot().get("items", []).size() == 7, "retry does not duplicate")
	var reopened := Store.new(catalog, directory)
	check(reopened.open_profile() and reopened.equipment_snapshot().get("items", []).size() == 7, "match reward restored")
	var full := Equipment.starter()
	for n in range(Equipment.MAX_ITEMS - 6):
		full["items"].append({"id": "filler-" + str(n), "slot": "bat", "grade": "common", "upgrade": 0, "locked": false})
	var overflow := {"equipment": full}
	var converted := Drop.season_drop(overflow, {"season_id": "overflow:tier-3", "rank": 1})
	check(converted.get("materials") == 150 and full["items"].size() == Equipment.MAX_ITEMS and Equipment.valid(full), "overflow converted to materials")
	var absolute := ProjectSettings.globalize_path(directory)
	for name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute)
	print("Equipment drop failures: ", failures)
	quit(0 if failures == 0 else 1)
