extends SceneTree
## PB-CLAUDE-003 recruitment UI: products and prices, 1/5/10 packs with one payment each, pack opening,
## skip and fast reveal, result grid with best card, grade counts and NEW/duplicate marks, retry of an
## unsaved draw, automatic recruitment progress and result, and layouts on phone and foldable windows.
## Draws are fixed through a RecruitPack subclass so grades are known; prices and saving are the real ones.

const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Pack = preload("res://scripts/services/recruit_pack.gd")
const Recruit = preload("res://scenes/recruit/recruit_screen.tscn")
const Economy = preload("res://scripts/domain/gold_economy.gd")
const Codec = preload("res://scripts/infrastructure/profile_codec.gd")
const Kit = preload("res://scripts/ui/roster_kit.gd")
const Tokens = preload("res://scripts/ui/lobby_tokens.gd")
const SIZES := [Vector2i(720, 1280), Vector2i(720, 1600), Vector2i(720, 1840), Vector2i(1068, 1280), Vector2i(360, 800)]


## Fixed draws: 10 cards with one signature, one A, B and C cards and two players the club already owns.
class FixedDraw extends Pack:
	var plan: Dictionary = {}

	func draw(count: int, _rng: RandomNumberGenerator) -> PackedStringArray:
		return PackedStringArray(plan.get(count, []))


class InterruptibleStore extends Store:
	var reject_primary := false

	func _rename(from: String, to: String) -> Error:
		if reject_primary and to.ends_with("/profile.json"):
			return ERR_CANT_CREATE
		return super._rename(from, to)


var _failures := 0
var _main: Control
var _store
var _catalog
var _draw: FixedDraw
var _directories: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	_main.save_directory = _directory()
	root.add_child(_main)
	await process_frame
	_store = _main._store
	_catalog = _main._catalog
	_draw = _plan()
	var presentation := root.get_node("Presentation")
	presentation.options["effects"] = false
	await _test_products()
	await _test_purchases()
	presentation.options["effects"] = true
	await _test_reveal()
	presentation.options["effects"] = false
	await _test_auto()
	await _test_layouts()
	_main.queue_free()
	await process_frame
	await _test_unsaved_draw()
	for directory in _directories:
		var absolute := ProjectSettings.globalize_path(directory)
		for name in DirAccess.get_files_at(absolute):
			DirAccess.remove_absolute(absolute.path_join(name))
		DirAccess.remove_absolute(absolute)
	if _failures == 0:
		print("Recruit UI: products, 1/5/10 packs, single payment, reveal and skip, results, retry, automatic run and layouts passed.")
	quit(1 if _failures else 0)


func _plan() -> FixedDraw:
	var by_grade := {"C": [], "B": [], "A": []}
	for id in _catalog.player_ids():
		var grade: String = _catalog.find_player(id)["grade"]
		if by_grade.has(grade):
			by_grade[grade].append(id)
	var owned: Array = []
	for card_id in _store.club.card_ids():
		owned.append(_store.club.find_card(card_id).player_id)
	var fresh: Array = by_grade["C"].filter(func(id: String) -> bool: return id not in owned)
	var draw := FixedDraw.new()
	draw.plan[1] = [by_grade["A"][0]]
	draw.plan[5] = [fresh[0], by_grade["B"][0], owned[0], fresh[1], by_grade["B"][1]]
	draw.plan[10] = [fresh[2], by_grade["B"][2], fresh[3], _catalog.signature_ids()[0], by_grade["A"][1],
		owned[1], fresh[4], by_grade["B"][3], fresh[5], owned[2]]
	return draw


func _open_screen() -> Control:
	_main.get_node("%Lobby").get_node("%RecruitPlayers").pressed.emit()
	await process_frame
	await process_frame
	var screen: Control = _main.get_node("RecruitScreen")
	var configured: bool = _draw.configure(JSON.parse_string(FileAccess.get_file_as_string(Pack.CONFIG)), _catalog)
	_check(configured, "Fixed draw could not read the pack configuration")
	screen._pack = _draw
	return screen


func _close(screen: Control) -> void:
	screen.get_node("%Back").pressed.emit()
	await process_frame
	await process_frame


## Prices, odds and gold come from the economy and pack configuration; an unaffordable pack says why.
func _test_products() -> void:
	var screen := await _open_screen()
	for entry in [[1, "%OpenOne"], [5, "%OpenFive"], [10, "%OpenTen"]]:
		var product: Button = screen.get_node(entry[1])
		_check(product.cost == _store.facility_recruit_cost(entry[0]), "Product price differs for %d" % entry[0])
		_check(Tokens.grouped(product.cost) in product.accessibility_name, "Price missing from " + product.accessibility_name)
	_check(not screen.get_node("%OpenOne").disabled and screen.get_node("%OpenFive").disabled
		and screen.get_node("%OpenTen").disabled, "Starting gold should afford only one card")
	_check(screen.get_node("%OpenTen").note == "골드 부족", "Unaffordable pack does not say why")
	_check(screen.get_node("%Wallet").text == Tokens.grouped(_store.gold()), "Wallet chip does not show the gold")
	var odds: Dictionary = screen._pack.grade_probabilities()
	_check(("A %.1f%%" % (float(odds["A"]) * 100.0)) in screen.get_node("%Odds").text
		and ("%.2f%%" % (float(odds["SIGNATURE"]) * 100.0)) in screen.get_node("%Odds").text, "Odds text missing")
	screen.get_node("%OddsInfo").pressed.emit()
	_check(screen.get_node("%OddsLayer").visible and screen.get_node("%OddsRows").get_child_count() == 4,
		"Odds detail did not list C, B, A and signature")
	screen.get_node("%OddsLayer").hide()
	await _close(screen)


func _test_purchases() -> void:
	_check(Economy.post(_store._data["extensions"]["currency"], 30000, "test", "recruit-ui-funds"), "Seed gold")
	var screen := await _open_screen()
	screen._render()
	for entry in [[1, "%OpenOne"], [5, "%OpenFive"], [10, "%OpenTen"]]:
		var gold: int = _store.gold()
		var cards: int = _store.club.card_ids().size()
		var button: Button = screen.get_node(entry[1])
		button.pressed.emit()
		button.pressed.emit()
		var spent: int = _store.facility_recruit_cost(entry[0])
		_check(_store.gold() == gold - spent and _store.club.card_ids().size() == cards + entry[0],
			"%d-card pack did not charge exactly once" % entry[0])
		_check(screen.get_node("%ResultLayer").visible and screen.get_node("%Results").get_child_count() == entry[0],
			"%d-card results not shown" % entry[0])
		_check_results(screen, entry[0])
		await process_frame
		screen.close_results()
		_check(not screen.get_node("%ResultLayer").visible and screen.get_node("%Margins").visible, "Results did not close")
		_check(screen.get_node("%RecentCards").get_child_count() == entry[0], "Recent strip missing")
	# Again repeats the last pack size with one payment.
	screen.get_node("%RecentOpen").pressed.emit()
	var before: int = _store.gold()
	screen.get_node("%Again").pressed.emit()
	screen.get_node("%Again").pressed.emit()
	_check(_store.gold() == before - _store.facility_recruit_cost(10) and screen.get_node("%Results").get_child_count() == 10,
		"Again did not repeat the ten-card pack once")
	await process_frame
	await _close(screen)


func _check_results(screen: Control, count: int) -> void:
	var items: Array = _store.last_recruitment
	var grid: GridContainer = screen.get_node("%Results")
	var best_rank := -1
	var counts := {}
	for index in grid.get_child_count():
		var card = grid.get_child(index)
		_check(card.card_id == items[index]["card_instance_id"] and card.is_new == not items[index]["duplicate"],
			"Result card %d differs from the saved draw" % index)
		_check(card.face_up, "Result card left face down without effects")
		best_rank = maxi(best_rank, Kit.GRADE_ORDER.find(card.grade))
		counts[card.grade] = int(counts.get(card.grade, 0)) + 1
	var marked := 0
	for card in grid.get_children():
		if card.best:
			marked += 1
			_check(Kit.GRADE_ORDER.find(card.grade) == best_rank, "Best mark is not on the highest grade")
	_check(marked == (1 if count > 1 else 0), "There should be one best card for multi-card packs")
	var chips: Array = screen.get_node("%GradeResults").get_children()
	_check(chips.size() == 7, "Grade summary should list five grades and new/duplicate counts")
	for index in Kit.GRADE_ORDER.size():
		var grade: String = Kit.GRADE_ORDER[index]
		_check(str(counts.get(grade, 0)) in chips[index].get_child(0).text, "Grade count wrong for " + grade)
	if count == 10:
		_check(counts.get("SIG", 0) == 1 and screen.get_node("%Spotlight").get_child_count() > 0
			and screen.get_node("%Spotlight").get_node("Row/Card").grade == "SIG", "Ten-card best card is not the signature")
		var duplicates := 0
		for item in items:
			duplicates += 1 if item["duplicate"] else 0
		_check(duplicates >= 2 and ("중복 %d" % duplicates) in chips[6].get_child(0).text, "Duplicate count missing")


## Opening, flips, signature moment, skip and the fast reveal never change saved cards or gold.
func _test_reveal() -> void:
	var screen := await _open_screen()
	screen.get_node("%OpenTen").pressed.emit()
	var saved := _snapshot()
	_check(screen.get_node("%Skip").visible and screen.get_node("%Opening").visible, "Pack opening did not start")
	var faces := 0
	for card in screen.get_node("%Results").get_children():
		faces += 1 if card.face_up else 0
	_check(faces == 0, "Cards were face up before the flip")
	var gold: int = _store.gold()
	screen.get_node("%OpenTen").pressed.emit()
	screen._again()
	_check(_store.gold() == gold, "A pack was bought during the reveal")
	var signature_seen := false
	var frames := 0
	while screen.get_node("%Skip").visible and frames < 2400:
		signature_seen = signature_seen or screen.get_node("%SignatureMoment").visible
		await process_frame
		frames += 1
	_check(signature_seen, "Signature card had no special moment")
	_check(not screen.get_node("%Skip").visible and screen.get_node("%ResultActions").visible, "Reveal did not finish")
	for card in screen.get_node("%Results").get_children():
		_check(card.face_up and card.scale == Vector2.ONE, "Card not settled after the reveal")
	_check(_snapshot() == saved, "The reveal changed saved data")
	# Skip in the middle.
	screen.get_node("%Again").pressed.emit()
	saved = _snapshot()
	for frame in 12:
		await process_frame
	screen.get_node("%Skip").pressed.emit()
	_check(not screen.get_node("%Skip").visible and not screen.get_node("%Opening").visible
		and not screen.get_node("%SignatureMoment").visible and screen._reveal == null and not screen._busy,
		"Skip did not finish the reveal")
	for card in screen.get_node("%Results").get_children():
		_check(card.face_up and card.modulate == Color.WHITE, "Skip left a card hidden")
	_check(_snapshot() == saved, "Skip changed saved data")
	await process_frame
	# Fast reveal: the next packs open straight to the result.
	screen.get_node("%QuickReveal").button_pressed = true
	screen.get_node("%Again").pressed.emit()
	_check(not screen.get_node("%Skip").visible and screen.get_node("%Results").get_child(0).face_up,
		"Fast reveal still played the opening")
	screen.get_node("%QuickReveal").button_pressed = false
	await process_frame
	await _close(screen)


func _test_auto() -> void:
	var screen := await _open_screen()
	screen._auto_action()
	_check(screen._auto_confirm.visible and not screen._auto_active, "Auto setup did not open or started early")
	var draws = screen._auto_draw_limit
	draws.find_child("Decrease", true, false).pressed.emit()
	_check(draws.value == 9, "Draw limit stepper did not decrease")
	draws.value = 6
	screen._auto_budget_limit.value = 999999
	screen._auto_target.select(1)
	_check("6회" in screen.get_node("%AutoEstimate").text, "Estimate does not follow the limits")
	var gold: int = _store.gold()
	screen.get_node("%AutoStart").pressed.emit()
	_check(not screen._auto_confirm.visible and screen._auto_active and screen.get_node("%AutoProgress").visible
		and screen.get_node("%AutoStop").visible, "Auto run did not start with a stop button")
	_check(screen.get_node("%OpenOne").disabled and screen.get_node("%OpenTen").disabled, "Packs open during auto")
	screen._auto_timer.stop()
	# The fixed one-card draw is A, so "A or better" stops after the first card.
	screen._auto_step()
	_check(not screen._auto_active and screen._auto_count == 1 and "목표" in screen.get_node("%AutoSummary").text,
		"Target grade did not stop the run")
	screen._auto_target.select(0)
	screen._start_auto()
	screen._auto_timer.stop()
	for step in 3:
		screen._auto_step()
		screen._auto_timer.stop()
	_check(screen.get_node("%AutoDrawsValue").text == "3 / 6회" and screen.get_node("%AutoDrawsBar").value == 3
		and screen.get_node("%AutoGoldValue").text.begins_with(Tokens.grouped(3 * _store.facility_recruit_cost(1))),
		"Progress meters wrong")
	_check(screen.get_node("%AutoCards").get_child_count() == 3, "Acquired cards not listed")
	screen.get_node("%AutoStop").pressed.emit()
	_check(not screen._auto_active and screen._auto_timer.is_stopped() and screen.get_node("%AutoClose").visible
		and screen.get_node("%AutoAgain").visible and not screen.get_node("%AutoStop").visible, "Stop did not end the run")
	_check(_store.gold() == gold - 4 * _store.facility_recruit_cost(1), "Auto spending differs from the draws")
	_check(screen.get_node("%AutoTitle").text == "자동 영입 결과", "Auto result title missing")
	var best := 0
	for card in screen.get_node("%AutoCards").get_children():
		best += 1 if card.best else 0
	_check(best == 1, "Auto result does not highlight one best card")
	screen.get_node("%AutoClose").pressed.emit()
	_check(not screen.get_node("%AutoProgress").visible and not screen.get_node("%OpenOne").disabled, "Auto result did not close")
	await _close(screen)


func _test_layouts() -> void:
	var previous := root.size
	var screen := await _open_screen()
	screen.get_node("%OpenTen").pressed.emit()
	await process_frame
	for resolution in SIZES:
		root.size = resolution
		for frame in 4:
			await process_frame
		var visible := root.get_visible_rect()
		screen.close_results()
		await process_frame
		for id in ["%Back", "%OpenOne", "%OpenFive", "%OpenTen", "%Collection", "%AutoRecruit"]:
			var target: Control = screen.get_node(id)
			_check(visible.encloses(target.get_global_rect()) and target.size.y >= 56.0, "%s clipped at %s" % [id, resolution])
		_check(visible.encloses(screen.get_node("%Products").get_global_rect()), "Products off screen at %s" % resolution)
		screen.get_node("%RecentOpen").pressed.emit()
		for frame in 3:
			await process_frame
		for id in ["%Close", "%Again", "%QuickReveal"]:
			var target: Control = screen.get_node(id)
			_check(visible.encloses(target.get_global_rect()) and target.size.y >= 56.0, "%s clipped at %s" % [id, resolution])
		var scroll: ScrollContainer = screen.get_node("%ResultScroll")
		var grid: GridContainer = screen.get_node("%Results")
		_check(grid.columns == 5 and grid.get_child(0).size.x >= 84.0, "Ten cards not in five columns at %s" % resolution)
		_check(grid.get_global_rect().end.x <= scroll.get_global_rect().end.x + 0.5, "Result grid wider than the screen")
		screen._auto_action()
		await process_frame
		for id in ["%AutoStart", "%AutoCancel"]:
			var target: Control = screen.get_node(id)
			_check(visible.encloses(target.get_global_rect()) and target.size.y >= 56.0, "%s clipped at %s" % [id, resolution])
		screen._auto_confirm.hide()
	root.size = previous
	await process_frame
	await _close(screen)


## A failed save keeps the pending draw: nothing is revealed or charged until the same draw is saved.
func _test_unsaved_draw() -> void:
	var directory := _directory()
	var store := InterruptibleStore.new(_catalog, directory)
	_check(store.open_profile(), "Interrupt store did not open")
	Economy.post(store._data["extensions"]["currency"], 5000, "test", "unsaved-funds")
	var screen := Recruit.instantiate()
	root.add_child(screen)
	screen.setup(store, _catalog)
	screen._pack = _draw
	var gold: int = store.gold()
	store.reject_primary = true
	screen.get_node("%OpenFive").pressed.emit()
	await process_frame
	_check(store.has_pending_recruitment() and store.gold() == gold and screen.get_node("%Results").get_child_count() == 0
		and screen.get_node("%ResultStatus").visible, "Failed save revealed cards or charged gold")
	_check(screen.get_node("%Retry").visible and screen.get_node("%OpenOne").disabled, "Retry missing for the pending draw")
	store.reject_primary = false
	screen.get_node("%Again").pressed.emit()
	await process_frame
	_check(not store.has_pending_recruitment() and store.gold() == gold - store.facility_recruit_cost(5)
		and screen.get_node("%Results").get_child_count() == 5 and not screen.get_node("%Retry").visible,
		"Retry did not settle the same draw once")
	var reopened := Store.new(_catalog, directory)
	_check(reopened.open_profile() and reopened.gold() == store.gold()
		and reopened.club.card_ids() == store.club.card_ids(), "Restart lost the retried draw")
	screen.queue_free()
	await process_frame


func _snapshot() -> Dictionary:
	return {"gold": _store.gold(), "club": Codec.encode_club(_store.club)}


func _directory() -> String:
	var directory := "user://test-recruit-ui-" + Crypto.new().generate_random_bytes(8).hex_encode()
	_directories.append(directory)
	return directory


func _check(valid: bool, message: String) -> void:
	if not valid:
		printerr(message)
		_failures += 1
