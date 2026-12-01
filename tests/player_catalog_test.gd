extends SceneTree

const PlayerCatalog = preload("res://scripts/infrastructure/player_catalog.gd")

var _failures: int = 0


func _initialize() -> void:
	var catalog := PlayerCatalog.new()
	_check(catalog.load_files(), catalog.last_error)
	var ids := catalog.player_ids()
	_check(ids.size() == 12, "Expected twelve fictional players.")
	if ids.size() != 12:
		quit(1)
		return

	var batter := catalog.find_player(ids[0])
	var pitcher := catalog.find_player(ids[1])
	_check(batter.get("role") == "batter" and pitcher.get("role") == "pitcher",
		"Both roles should load.")
	_check(catalog.find_player("unknown").is_empty(), "Unknown player should not resolve.")
	_check(catalog.create_card("unknown") == null, "Unknown player should not get a card.")
	var first := catalog.create_card(ids[0])
	var second := catalog.create_card(ids[0])
	_check(first != null and second != null, "Two cards should be creatable.")
	if first != null and second != null:
		_check(first.player_id == second.player_id and first.player_id == ids[0],
			"Duplicate cards should reference the same player.")
		_check(not first.card_instance_id.is_empty() and not second.card_instance_id.is_empty()
			and first.card_instance_id != second.card_instance_id, "Card IDs should be unique.")
		first.level += 1
		first.experience += 12
		_check(second.level == 1 and second.experience == 0, "Growth state should be independent.")

	var schema: Variant = JSON.parse_string(FileAccess.get_file_as_string(PlayerCatalog.TEST_SCHEMA))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PlayerCatalog.TEST_PLAYERS))
	for invalid_skill in [0, 101, 55.5, "55", true]:
		data["players"][0]["skills"]["power"] = invalid_skill
		_check(not catalog.load_data(data, schema) and catalog.last_error.contains("invalid ability"),
			"Invalid skill was accepted: %s." % str(invalid_skill))
	data["players"][0]["skills"]["power"] = 55
	data["players"][0]["position"] = "SP"
	_check(not catalog.load_data(data, schema) and catalog.last_error.contains("invalid position"),
		"Pitcher position was accepted for a batter.")
	data["players"][0]["position"] = "SS"
	data["players"][0]["grade"] = "unknown"
	_check(not catalog.load_data(data, schema) and catalog.last_error.contains("invalid grade"),
		"Unknown grade was accepted.")
	data["players"][0]["grade"] = "B"
	data["players"].append(data["players"][0].duplicate(true))
	_check(not catalog.load_data(data, schema) and catalog.last_error.contains("Duplicate player ID"),
		"Duplicate catalog player ID was accepted.")
	_check(catalog.find_player(ids[0]) == batter, "Failed load should preserve the catalog.")
	batter["skills"]["power"] = 2
	_check(catalog.find_player(ids[0])["skills"]["power"] == 55, "Lookup should return a copy.")

	if _failures == 0:
		print("Player catalog, validation and duplicate cards passed.")
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
