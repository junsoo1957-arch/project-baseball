extends SceneTree

const PlayerCatalog = preload("res://scripts/infrastructure/player_catalog.gd")
const TestClubLoader = preload("res://scripts/infrastructure/test_club_loader.gd")

var _failures: int = 0


func _initialize() -> void:
	var catalog := PlayerCatalog.new()
	if not catalog.load_files():
		printerr(catalog.last_error)
		quit(1)
		return
	var club := TestClubLoader.load_club(catalog)
	if club == null:
		printerr("Test club could not be created.")
		quit(1)
		return

	_check(club.club_id == "test-ember-harbor" and club.club_name == "Ember Harbor Foxes",
		"Club identity was not loaded.")
	var positions := club.batting_order()
	_check(positions.size() == 9 and club.card_ids().size() == 13 and club.reserve_ids().size() == 3,
		"Expected nine batters, one pitcher and three reserves.")
	var starters: Dictionary = {}
	for position in positions + PackedStringArray([club.pitcher_position]):
		var card := club.find_card(club.starter_id(position))
		_check(card != null and catalog.find_player(card.player_id).get("position") == position,
			"Expected a starter matching %s." % position)
		if card != null:
			_check(not starters.has(card.player_id), "Player appeared twice in the starting lineup.")
			starters[card.player_id] = true

	var old_shortstop := club.starter_id("SS")
	var duplicate := ""
	var replacement := ""
	var pitcher := ""
	for id in club.reserve_ids():
		match club.find_card(id).player_id:
			"test-cinder-01": duplicate = id
			"test-thorn": replacement = id
			"test-cedar": pitcher = id
	_check(not duplicate.is_empty() and duplicate != old_shortstop, "Expected a distinct duplicate card.")
	_check("card is already" in club.assign_starter("CF", old_shortstop), "Repeated instance was accepted.")
	_check("player is already" in club.assign_starter("CF", duplicate), "Repeated player was accepted.")
	_check("Choose a card" in club.assign_starter("C", replacement), "Wrong position was accepted.")
	_check(club.assign_starter("SP", replacement) != "", "Batter was accepted as starting pitcher.")
	_check(club.assign_starter("SS", "unowned") != "", "Unowned card was accepted.")
	_check(club.assign_starter("XX", replacement) != "", "Invalid lineup position was accepted.")
	_check(club.starter_id("CF") != old_shortstop and club.starter_id("SS") == old_shortstop,
		"Invalid changes altered the lineup.")

	_check(club.assign_starter("SS", replacement).is_empty() and club.starter_id("SS") == replacement,
		"Shortstop substitution failed.")
	_check(old_shortstop in club.reserve_ids() and replacement not in club.reserve_ids(),
		"Reserves did not reflect the substitution.")
	_check(club.assign_starter("SP", pitcher).is_empty() and club.starter_id("SP") == pitcher,
		"Pitcher substitution failed.")
	_check(club.move_batter(0, 8) and club.batting_order()[8] == positions[0]
		and club.batting_order()[0] == positions[1], "Batting order move failed.")
	_check(not club.move_batter(-1, 0) and not club.move_batter(0, 9), "Invalid batting index was accepted.")

	var player := catalog.find_player("test-cinder-01")
	var new_card := catalog.create_card("test-cinder-01")
	_check(club.register_card(new_card, player), "Duplicate source player card should register.")
	_check(not club.register_card(new_card, player), "Repeated instance registration should fail.")
	_check(not club.register_card(catalog.create_card("test-cinder-01"), catalog.find_player("test-cedar")),
		"Mismatched player registration should fail.")

	if _failures == 0:
		print("Club registration, starting lineup, batting order and substitutions passed.")
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
