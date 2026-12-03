extends RefCounted
## Validates player data before publishing it for lookup.

const PlayerCard = preload("res://scripts/domain/player_card.gd")
const TEST_PLAYERS = "res://data/players/test_players.json"
const TEST_SCHEMA = "res://data/config/player_schema.json"

var last_error: String = ""
var _players: Dictionary = {}
var _signature_players: Dictionary = {}


func load_files(players_path: String = TEST_PLAYERS, schema_path: String = TEST_SCHEMA) -> bool:
	var schema: Variant = _read_json(schema_path)
	if schema == null:
		return false
	var data: Variant = _read_json(players_path)
	if data == null:
		return false
	return load_data(data, schema)


func load_data(data: Variant, schema: Variant) -> bool:
	last_error = ""
	if not _valid_schema(schema):
		return _fail("Invalid player schema.")
	if data is not Dictionary or not _is_integer(data.get("schema_version")) \
			or data.get("schema_version") != 1 or data.get("players") is not Array:
		return _fail("Invalid player data format.")

	var validated: Dictionary = {}
	for index in data["players"].size():
		var player: Variant = data["players"][index]
		var problem := _validate_player(player, schema)
		if not problem.is_empty():
			return _fail("Player %d: %s" % [index + 1, problem])
		var player_id: String = player["player_id"]
		if validated.has(player_id):
			return _fail("Duplicate player ID: %s" % player_id)
		validated[player_id] = player.duplicate(true)

	_players = validated
	_signature_players.clear()
	return true


func find_player(player_id: String) -> Dictionary:
	var player: Dictionary = _players.get(player_id, _signature_players.get(player_id, {}))
	return player.duplicate(true)


func player_ids() -> PackedStringArray:
	return PackedStringArray(_players.keys())


func create_card(player_id: String) -> PlayerCard:
	if not _players.has(player_id) and not _signature_players.has(player_id):
		return null
	var random_bytes := Crypto.new().generate_random_bytes(16)
	if random_bytes.size() != 16:
		return null
	return PlayerCard.new(random_bytes.hex_encode(), player_id)


# Explicit opt-in; ordinary player_ids() remains unchanged.
func enable_signatures() -> bool:
	var data: Variant = _read_json("res://data/players/signature_players.json")
	var schema: Variant = _read_json(TEST_SCHEMA)
	if not _valid_schema(schema) or data is not Dictionary or data.get("schema_version") != 1 or data.get("players") is not Array or data["players"].size() != 6:
		return _fail("Invalid signature catalog.")
	var validated: Dictionary = {}
	for player in data["players"]:
		if not _validate_player(player, schema).is_empty():
			return _fail("Invalid signature player.")
		var id: String = player["player_id"]
		var ability: Variant = player.get("signature")
		if not id.begins_with("signature-") or _players.has(id) or validated.has(id) or player["grade"] != "A" or ability is not Dictionary:
			return _fail("Invalid signature identity.")
		var bonus: Variant = ability.get("bonus")
		if ability.size() != 4 or ability.get("name") is not String or str(ability["name"]).strip_edges().is_empty() or not player["skills"].has(ability.get("skill")) or ability.get("theme") not in ["fire", "gold", "wind", "ice", "lightning", "shadow"] or not _is_integer(bonus) or bonus < 1 or bonus > 15:
			return _fail("Invalid signature ability.")
		validated[id] = player.duplicate(true)
	_signature_players = validated
	return true


func signature_ids() -> PackedStringArray:
	return PackedStringArray(_signature_players.keys())


func _read_json(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_fail("Cannot read %s." % path)
		return null

	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK or parser.data == null:
		_fail("Invalid JSON in %s at line %d." % [path, parser.get_error_line()])
		return null
	return parser.data


func _valid_schema(schema: Variant) -> bool:
	if schema is not Dictionary or not _is_integer(schema.get("schema_version")) \
			or schema.get("schema_version") != 1:
		return false
	if not _is_integer(schema.get("skill_min")) or not _is_integer(schema.get("skill_max")) \
			or schema["skill_min"] > schema["skill_max"] or not _valid_names(schema.get("grades")):
		return false
	var roles: Variant = schema.get("roles")
	if roles is not Dictionary or roles.size() != 2:
		return false
	for role in ["batter", "pitcher"]:
		var fields: Variant = roles.get(role)
		if fields is not Dictionary or not _valid_names(fields.get("positions")) \
				or not _valid_names(fields.get("skills")):
			return false
	return true


func _validate_player(player: Variant, schema: Dictionary) -> String:
	if player is not Dictionary:
		return "expected a player object."
	for field in ["player_id", "name", "role", "position", "grade"]:
		var value: Variant = player.get(field)
		if value is not String or value.is_empty() or value != value.strip_edges():
			return "invalid %s." % field

	var role: Variant = schema["roles"].get(player["role"])
	if role == null:
		return "invalid role."
	if player["position"] not in role["positions"]:
		return "invalid position for role."
	if player["grade"] not in schema["grades"]:
		return "invalid grade."

	var skills: Variant = player.get("skills")
	if skills is not Dictionary or skills.size() != role["skills"].size():
		return "invalid skills for role."
	for skill in role["skills"]:
		var value: Variant = skills.get(skill)
		if not _is_integer(value) or value < schema["skill_min"] or value > schema["skill_max"]:
			return "invalid ability: %s." % skill
	return ""


func _valid_names(values: Variant) -> bool:
	if values is not Array or values.is_empty():
		return false
	var seen: Dictionary = {}
	for value in values:
		if value is not String or value.is_empty() or value != value.strip_edges() or seen.has(value):
			return false
		seen[value] = true
	return true


func _is_integer(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floor(value))


func _fail(message: String) -> bool:
	last_error = message
	return false
