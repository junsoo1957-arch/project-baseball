extends SceneTree
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Auto = preload("res://scripts/services/auto_match.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")
class FailedStore extends Store:
	var blocked := false
	func _rename(from: String, to: String) -> Error:
		if blocked and to.ends_with("/profile.json"):
			return ERR_CANT_CREATE
		return super._rename(from, to)
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)
func config(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
func _initialize() -> void:
	var catalog := Catalog.new()
	var directory := "user://equipment-equip-" + Crypto.new().generate_random_bytes(8).hex_encode()
	if not catalog.load_files():
		quit(1)
		return
	var store := FailedStore.new(catalog, directory)
	if not store.open_profile() or not store.initialize_equipment():
		printerr(store.status)
		quit(1)
		return
	var order := store.club.batting_order()
	var id := store.club.starter_id(order[0])
	var other := store.club.starter_id(order[1])
	var pitcher := store.club.starter_id(store.club.pitcher_position)
	var card := store.club.find_card(id)
	var player := catalog.find_player(card.player_id)
	var before := store.growth.effective_skills(player, card.level)
	var gold := store.gold()
	check(not store.equip_item("starter-bat", pitcher), "role mismatch rejected")
	store.blocked = true
	check(not store.equip_item("starter-bat", id), "save failure rejected")
	check(store.growth.effective_skills(player, card.level, id, store.club.club_id) == before, "failed save has no bonus")
	store.blocked = false
	check(store.equip_item("starter-bat", id), "equip succeeds")
	var expected := mini(int(config(Catalog.TEST_SCHEMA)["skill_max"]), int(before["power"]) + 1)
	check(store.growth.effective_skills(player, card.level, id, store.club.club_id)["power"] == expected, "power bonus")
	check(store.growth.effective_skills(player, card.level, id, "opponent") == before, "opponent isolated")
	check(not store.equip_item("starter-bat", other), "duplicate owner rejected")
	var away := Loader.load_club(catalog)
	away.club_id = "equipment-opponent"
	var game := Auto.new(store.growth)
	check(game.start_match(store.club, away, catalog, config("res://data/config/match_config.json"), config("res://data/config/plate_appearance_config.json"), config(Catalog.TEST_SCHEMA), 42), "engine starts")
	check(game.player_skills(id).get("power") == expected, "engine receives bonus")
	var reopened := Store.new(catalog, directory)
	if not reopened.open_profile():
		quit(1)
		return
	check(reopened.growth.effective_skills(player, card.level, id, reopened.club.club_id)["power"] == expected, "bonus restored")
	check(reopened.unequip_item("starter-bat"), "unequip succeeds")
	check(reopened.growth.effective_skills(player, card.level, id, reopened.club.club_id) == before, "bonus removed")
	check(reopened.gold() == gold, "no charge")
	var absolute := ProjectSettings.globalize_path(directory)
	for name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute)
	print("Equipment equip failures: ", failures)
	quit(0 if failures == 0 else 1)
