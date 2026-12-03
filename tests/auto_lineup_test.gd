extends SceneTree

const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")

func _initialize() -> void:
	var catalog := Catalog.new()
	if not catalog.load_files():
		quit(1)
		return
	var club := Loader.load_club(catalog)
	if club == null:
		quit(1)
		return
	var order := club.batting_order()
	var scores: Dictionary = {}
	for id in club.card_ids():
		scores[id] = 0.0
	var target := ""
	for id in club.reserve_ids():
		if catalog.find_player(club.find_card(id).player_id)["position"] == "SS":
			target = id
			break
	if target.is_empty():
		quit(1)
		return
	scores[target] = 100.0
	var score := func(id: String) -> float: return float(scores[id])
	var changed := club.auto_lineup(score)
	var ok := changed == 1 and club.starter_id("SS") == target and club.batting_order() == order
	ok = ok and club.auto_lineup(score) == 0
	var used: Dictionary = {}
	for position in order + PackedStringArray([club.pitcher_position]):
		var card := club.find_card(club.starter_id(position))
		if card == null:
			ok = false
			continue
		ok = ok and not used.has(card.player_id) and catalog.find_player(card.player_id)["position"] == position
		used[card.player_id] = true
	ok = ok and club.card_ids().size() == 13 and club.reserve_ids().size() == 3
	if not ok:
		printerr("Auto lineup invariants failed")
	else:
		print("Auto lineup selection, ties, positions, uniqueness and roster preservation passed")
	quit(0 if ok else 1)
