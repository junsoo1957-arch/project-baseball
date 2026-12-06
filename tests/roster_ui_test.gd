extends SceneTree
## Player management UI (PB-CLAUDE-002): card grid, filters and sorting, detail, lineup, training and layout.
## Runs the real main scene headless with a throwaway save; seeds extra cards in memory only.

const Card = preload("res://scripts/domain/player_card.gd")
const Kit = preload("res://scripts/ui/roster_kit.gd")
const Tile = preload("res://scripts/ui/player_card_tile.gd")
const SIZES := [Vector2i(720, 1280), Vector2i(720, 1600), Vector2i(720, 1840), Vector2i(1068, 1280), Vector2i(360, 800)]

var _failures := 0
var _main: Control
var _store
var _catalog


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	_main.save_directory = "user://test-roster-ui-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(_main)
	await process_frame
	_store = _main._store
	_catalog = _main._catalog
	_seed()
	await _test_collection()
	await _test_team()
	await _test_growth()
	await _test_layouts()
	_main.queue_free()
	await process_frame
	if _failures == 0:
		print("Roster UI: card grid, grade/position filters, sorting, detail, lineup, training and layouts passed.")
	quit(1 if _failures else 0)


## A-grade, signature and duplicate cards so every grade style and the copy count are on screen.
func _seed() -> void:
	var picks: Array[String] = []
	for player_id in _catalog.player_ids():
		if _catalog.find_player(player_id)["grade"] == "A" and picks.size() < 2:
			picks.append(player_id)
	picks.append(_catalog.signature_ids()[0])
	var reserve: String = _store.club.reserve_ids()[0]
	picks.append(_store.club.find_card(reserve).player_id)
	for index in picks.size():
		var card := Card.new("roster-ui-%02d" % index, picks[index])
		_store.club.register_card(card, _catalog.find_player(picks[index]))


func _open(button: String, screen: String) -> Control:
	_main.get_node("%Lobby").get_node("%" + button).pressed.emit()
	await process_frame
	await process_frame
	return _main.get_node(screen)


func _test_collection() -> void:
	var collection := await _open("PlayerCollection", "CollectionScreen")
	var grid: GridContainer = collection.get_node("%Cards")
	var owned: int = _store.club.card_ids().size()
	_check(grid.get_child_count() == owned, "Collection grid should show every owned card on one page")
	for tile in grid.get_children():
		_check(tile is Tile and tile.get_node("Portrait").texture != null, "Card tile without portrait")
		_check(tile.find_children("*", "PanelContainer", true, false).is_empty()
			and tile.find_children("*", "Button", true, false).is_empty(), "Card tile nests another card or button")
		var card = _store.club.find_card(tile.card_id)
		var player: Dictionary = _catalog.find_player(card.player_id)
		var skills: Dictionary = _store.growth.effective_skills(player, card.level, tile.card_id, _store.club.club_id)
		_check(tile.rating == Kit.ovr(skills) and tile.level == card.level and tile.position_code == player["position"],
			"Tile values differ from the card: " + tile.accessibility_name)
	var duplicate := _tile_for(grid, "roster-ui-03")
	_check(duplicate != null and duplicate.copies == 2 and " · x2" in duplicate.accessibility_name, "Duplicate count is not shown")
	var signature := _tile_for(grid, "roster-ui-02")
	_check(signature != null and signature.grade == "SIG" and "SIG" in signature.accessibility_name, "Signature card is not distinct")
	_check(_ordered(grid, func(a: Tile, b: Tile) -> bool: return a.rating >= b.rating), "Ability sort is not descending")
	var sort: OptionButton = collection.get_node("%Sort")
	sort.select(1)
	sort.item_selected.emit(1)
	_check(_ordered(grid, func(a: Tile, b: Tile) -> bool: return Kit.GRADE_ORDER.find(a.grade) >= Kit.GRADE_ORDER.find(b.grade)),
		"Grade sort is not descending")
	for grade in ["A", "SIG", "C"]:
		collection.get_node("%GradeChips").get_node("Grade" + grade).pressed.emit()
		var all_match := grid.get_child_count() > 0
		for tile in grid.get_children():
			all_match = all_match and tile.grade == grade
		_check(all_match, "Grade chip did not filter: " + grade)
	collection.get_node("%GradeChips").get_node("GradeAll").pressed.emit()
	collection.get_node("%Duplicates").button_pressed = true
	var only_copies := _tile_for(grid, "roster-ui-03") != null
	for tile in grid.get_children():
		only_copies = only_copies and tile.copies >= 2
	_check(only_copies, "Duplicate filter should keep only repeated players")
	collection.get_node("%Duplicates").button_pressed = false

	# Detail: OVR, stats and training through the same store transaction as the growth screen.
	var target := "roster-ui-00"
	_tile_for(grid, target).pressed.emit()
	await process_frame
	var detail: Control = collection.find_child("PlayerDetail", true, false)
	_check(detail != null and not collection.get_node("%Margins").visible, "Tapping a card did not open the detail")
	var card = _store.club.find_card(target)
	var overall: Label = detail.find_child("Overall", true, false)
	_check(overall.text == str(_tile_rating(target)), "Detail OVR differs from the card tile")
	_check(detail.find_child("StatRows", true, false).get_child_count() == 12, "Detail should list three skills with gauges")
	var gold: int = _store.gold()
	var xp: int = card.experience
	var train: Button = detail.find_child("DetailTrain", true, false)
	train.pressed.emit()
	train.pressed.emit()
	_check(_store.gold() == gold - _store.economy.training_cost and card.experience > xp,
		"Detail training did not spend gold once and add XP")
	_check("+%d" % (card.experience - xp) in detail.find_child("DetailStatus", true, false).text, "Training result not shown")
	await process_frame
	while card.level < 2 and _store.gold() >= _store.economy.training_cost:
		train.pressed.emit()
		await process_frame
	var banner: Label = detail.find_child("LevelUp", true, false)
	_check(card.level >= 2 and banner != null and banner.visible and "→" in banner.text, "Level-up feedback missing")

	# Lineup from the detail: a bench card replaces the starter at its own position.
	var bench := "roster-ui-03"
	var position: String = detail.lineup_position(bench)
	collection.open_detail(bench)
	detail = collection.find_child("PlayerDetail", true, false)
	var assign: Button = detail.find_child("AssignStarter", true, false)
	_check(not position.is_empty() and not assign.disabled, "Bench card cannot be set as a starter")
	assign.pressed.emit()
	_check(_store.club.starter_id(position) == bench and assign.disabled, "Detail lineup assignment failed")
	collection.close_detail()
	_check(collection.get_node("%Margins").visible, "Closing the detail did not return to the grid")
	collection.get_node("%Back").pressed.emit()
	await process_frame


func _test_team() -> void:
	var team := await _open("MyTeam", "TeamScreen")
	var lineup: GridContainer = team.get_node("%LineupRows")
	var bench: GridContainer = team.get_node("%CardRows")
	_check(lineup.get_child_count() == 10 and bench.get_child_count() == _store.club.reserve_ids().size(),
		"Starters and bench are not separated")
	for tile in bench.get_children():
		_check(tile.card_id in _store.club.reserve_ids(), "Starter listed on the bench")
	var slot: Tile = lineup.get_child(0)
	var position: String = _store.club.batting_order()[0]
	slot.pressed.emit()
	_check(lineup.get_child(0).selected and not lineup.get_child(1).selected, "Selected slot is not highlighted")
	var seen_other := false
	for tile in bench.get_children():
		var fits: bool = tile.position_code == position
		_check(fits != tile.dimmed, "Bench eligibility shading is wrong for " + tile.accessibility_name)
		_check(not (fits and seen_other), "Eligible bench cards should come first")
		seen_other = seen_other or not fits
	team.get_node("%MoveDown").pressed.emit()
	_check(_store.club.batting_order()[1] == position and lineup.get_child(1).accessibility_name.begins_with("▶ 2 · " + position),
		"Batting order move failed")
	team.get_node("%MoveUp").pressed.emit()
	_check(_store.club.batting_order()[0] == position, "Batting order move up failed")
	team.get_node("%Inspect").pressed.emit()
	var detail: Control = team.find_child("PlayerDetail", true, false)
	_check(detail != null and detail.card_id == _store.club.starter_id(position), "Inspect did not open the starter")
	team.close_detail()
	team.get_node("%AutoLineup").pressed.emit()
	team.get_node("%AutoLineup").pressed.emit()
	_check("이미" in team.get_node("%TeamStatus").text, "Auto lineup is not idempotent")
	team.get_node("%Back").pressed.emit()
	await process_frame


func _test_growth() -> void:
	var growth := await _open("PlayerGrowth", "GrowthScreen")
	var strip: HBoxContainer = growth.get_node("%Cards")
	var target: Tile = strip.get_child(strip.get_child_count() - 1)
	var id: String = target.card_id
	target.pressed.emit()
	_check(growth._ids[growth._selected] == id and strip.get_child(strip.get_child_count() - 1).selected, "Strip selection failed")
	var card = _store.club.find_card(id)
	_check("+%d" % _store.facility_training_xp(id) in growth.get_node("%Compare").text, "Training preview missing")
	_check(str(_store.economy.training_cost) in growth.get_node("%Cost").text, "Training cost and balance missing")
	var gold: int = _store.gold()
	var level: int = card.level
	var xp: int = card.experience
	growth.get_node("%Train").pressed.emit()
	growth.get_node("%Train").pressed.emit()
	_check(_store.gold() == gold - _store.economy.training_cost, "Growth training was not guarded against a double tap")
	var compare: String = growth.get_node("%Compare").text
	_check(("Lv %d" % level) in compare and str(xp) in compare and str(card.experience) in compare, "Before/after XP missing")
	_check(growth.get_node("%Wallet").text == "%s" % _grouped(_store.gold()), "Wallet did not update")
	growth.get_node("%Back").pressed.emit()
	await process_frame


func _test_layouts() -> void:
	var previous := root.size
	for screen in [["MyTeam", "TeamScreen", ["%Back", "%MoveUp", "%MoveDown", "%Inspect", "%AutoLineup"]],
			["PlayerCollection", "CollectionScreen", ["%Back", "%Position", "%Sort", "%Duplicates"]],
			["PlayerGrowth", "GrowthScreen", ["%Back", "%Train"]]]:
		var view := await _open(screen[0], screen[1])
		for resolution in SIZES:
			root.size = resolution
			for frame in 3:
				await process_frame
			var visible := root.get_visible_rect()
			_check(visible.encloses(view.get_global_rect().grow(-0.5)), "%s overflowed at %s" % [screen[1], resolution])
			for id in screen[2]:
				var target: Control = view.get_node(id)
				_check(visible.encloses(target.get_global_rect()) and target.size.y >= 56.0,
					"%s %s clipped or short at %s" % [screen[1], id, resolution])
			var content: Control = view.get_node("%Margins")
			_check(content.size.x <= visible.size.x + 0.5, "%s content wider than the screen at %s" % [screen[1], resolution])
			for tile in view.find_children("*", "Button", true, false):
				if tile is Tile and tile.is_visible_in_tree():
					_check(tile.size.x >= 90.0 and tile.size.y >= 120.0, "Card too small at %s" % resolution)
					break
		view.get_node("%Back").pressed.emit()
		await process_frame
	root.size = previous
	await process_frame


func _tile_for(grid: Node, card_id: String) -> Tile:
	for tile in grid.get_children():
		if tile.card_id == card_id:
			return tile
	return null


func _tile_rating(card_id: String) -> int:
	var card = _store.club.find_card(card_id)
	return Kit.ovr(_store.growth.effective_skills(_catalog.find_player(card.player_id), card.level, card_id, _store.club.club_id))


func _ordered(grid: Node, comes_first: Callable) -> bool:
	for index in grid.get_child_count() - 1:
		if not comes_first.call(grid.get_child(index), grid.get_child(index + 1)):
			return false
	return true


func _grouped(value: int) -> String:
	return preload("res://scripts/ui/lobby_tokens.gd").grouped(value)


func _check(valid: bool, message: String) -> void:
	if not valid:
		printerr(message)
		_failures += 1
