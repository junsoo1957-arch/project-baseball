extends RefCounted
## Separate catalog; no changes to ordinary recruitment or save files.
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const PATH := "res://data/players/signature_players.json"
const THEMES := ["fire", "gold", "wind", "ice", "lightning", "shadow"]
var _catalog := Catalog.new()
var last_error := ""

func load_files() -> bool:
	last_error = ""
	var candidate := Catalog.new()
	if not candidate.load_files(PATH, Catalog.TEST_SCHEMA):
		last_error = candidate.last_error
		return false
	if candidate.player_ids().size() != 6:
		last_error = "Expected six signature players."
		return false
	for id in candidate.player_ids():
		var player := candidate.find_player(id)
		var ability: Variant = player.get("signature")
		if not id.begins_with("signature-") or player.get("grade") != "A" or not valid_ability(ability, player.get("skills", {})):
			last_error = "Invalid signature player: " + id
			return false
	_catalog = candidate
	return true

static func valid_ability(ability: Variant, skills: Dictionary) -> bool:
	if ability is not Dictionary or ability.size() != 4:
		return false
	var title: Variant = ability.get("name")
	var bonus: Variant = ability.get("bonus")
	return title is String and not title.strip_edges().is_empty() and skills.has(ability.get("skill")) and ability.get("theme") in THEMES and (bonus is int or bonus is float) and bonus == floor(bonus) and bonus >= 1 and bonus <= 15

func player_ids() -> PackedStringArray:
	return _catalog.player_ids()

func find_player(id: String) -> Dictionary:
	return _catalog.find_player(id)
