extends RefCounted

const Club = preload("res://scripts/domain/club.gd")
const PlayerCatalog = preload("res://scripts/infrastructure/player_catalog.gd")
const CONFIG = "res://data/config/test_club.json"


static func load_club(catalog: PlayerCatalog) -> Club:
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	if config is not Dictionary or config.get("schema_version") != 1:
		return null
	for field in ["club_id", "name", "starting_pitcher_position", "duplicate_player_id"]:
		if config.get(field) is not String or config[field].strip_edges().is_empty():
			return null
	if config.get("batting_positions") is not Array or config["batting_positions"].size() != 9:
		return null

	if config.get("starter_pool") is not Array or config["starter_pool"].is_empty():
		return null
	var roles: Dictionary = {}
	for player_id in catalog.player_ids():
		var player := catalog.find_player(player_id)
		roles[player["position"]] = player["role"]
	var positions := PackedStringArray()
	for position in config["batting_positions"]:
		if position is not String or position in positions or roles.get(position) != "batter":
			return null
		positions.append(position)
	var pitcher_position: String = config["starting_pitcher_position"]
	if roles.get(pitcher_position) != "pitcher":
		return null

	var club := Club.new(config["club_id"], config["name"], positions, pitcher_position)
	var player_ids := PackedStringArray(config["starter_pool"])
	player_ids.append(config["duplicate_player_id"])
	for player_id in player_ids:
		var card := catalog.create_card(player_id)
		var player := catalog.find_player(player_id)
		if not club.register_card(card, player):
			return null
		var position: String = player["position"]
		if (position in positions or position == pitcher_position) and club.starter_id(position).is_empty():
			if not club.assign_starter(position, card.card_instance_id).is_empty():
				return null
	return club
