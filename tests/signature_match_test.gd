extends SceneTree
const Auto = preload("res://scripts/services/auto_match.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Special = preload("res://scripts/domain/signature_catalog.gd")
const Card = preload("res://scripts/domain/player_card.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)
func read_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
func _initialize() -> void:
	var catalog := Catalog.new()
	var special := Special.new()
	if not catalog.load_files() or not special.load_files():
		quit(1)
		return
	var home = Loader.load_club(catalog)
	var away = Loader.load_club(catalog)
	away.club_id = "away"
	var player := special.find_player("signature-thunder-volt")
	var card := Card.new("special-test-pitcher", player["player_id"])
	check(home.register_card(card, player), "register special pitcher")
	check(home.assign_starter("SP", card.card_instance_id).is_empty(), "assign special pitcher")
	var game := Auto.new()
	var rules := read_json("res://data/config/match_config.json")
	var probabilities := read_json("res://data/config/plate_appearance_config.json")
	var schema := read_json(Catalog.TEST_SCHEMA)
	if not game.start_match(home, away, catalog, rules, probabilities, schema, 125):
		printerr(game.error_text)
		quit(1)
		return
	var id := card.card_instance_id
	check(game.signature_charge(id) == 0, "initial charge")
	check(game.player_skills(id) == game.signature_skills(id), "inactive skills")
	var fired := false
	while game.is_active():
		var state := game.state()
		var active: bool = state["pitcher_id"] == id and game.signature_charge(id) == 100
		if active:
			check(int(game.signature_skills(id)["velocity"]) == 93, "boost applied")
			check(int(game.player_skills(id)["velocity"]) == 85, "base unchanged")
			var before := game.signature_charge(id)
			game.current_probabilities()
			game.current_probabilities()
			check(game.signature_charge(id) == before, "preview must not consume")
		if not game.next_at_bat():
			check(false, game.error_text)
			break
		if active:
			fired = true
			check(game.signature_charge(id) < 100, "consumed once")
			check(game.recent_events()[0].has("signature_abilities"), "activation event")
	check(fired, "pitcher must activate in seeded game")
	check(game.phase == Auto.Phase.FINAL and game.signature_charge(id) == 0, "final reset")
	print("Signature match failures: ", failures)
	quit(0 if failures == 0 else 1)
