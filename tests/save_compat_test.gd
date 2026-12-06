extends SceneTree
## PB-CLAUDE-002-R1: saves written by PB-SYSTEM-001 (3fc6a81) open in this build without losing data.
## Fixtures in tests/fixtures/pb_system_001 were produced by that build: a profile with completed 1/5/10 packs,
## and a profile whose 10-card recruitment journal was staged when the profile write was interrupted.

const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Codec = preload("res://scripts/infrastructure/profile_codec.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Lobby = preload("res://scripts/ui/lobby.gd")
const FIXTURES := "res://tests/fixtures/pb_system_001"
const PREFIX := "user://test-save-compat-"
## Phone, fold cover and fold open windows.
const SIZES := [Vector2i(720, 1280), Vector2i(720, 1600), Vector2i(720, 1840), Vector2i(1068, 1280)]

var _catalog := Catalog.new()
var _failures := 0
var _directories: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not _catalog.load_files():
		printerr(_catalog.last_error)
		quit(1)
		return
	_test_codec()
	_test_pending_ten()
	_test_fresh_install()
	await _test_update_install()
	for directory in _directories:
		var absolute := ProjectSettings.globalize_path(directory)
		for name in DirAccess.get_files_at(absolute):
			DirAccess.remove_absolute(absolute.path_join(name))
		DirAccess.remove_absolute(absolute)
	if _failures == 0:
		print("Save compatibility: PB-SYSTEM-001 10-card saves and journals load, every lobby route returns, layouts fit.")
	quit(1 if _failures else 0)


## Both copies of the PB-SYSTEM-001 profile hold a 10-card operation; the previous rule rejected both.
func _test_codec() -> void:
	for name in ["profile.json", "profile.backup.json"]:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURES.path_join("ten_pack").path_join(name)))
		_check(data is Dictionary and data["extensions"]["recruitment"]["operations"]["fx-ten"].size() == 10,
			"Fixture is missing the 10-card operation: " + name)
		_check(Codec.valid_profile(data), "PB-SYSTEM-001 profile rejected: " + name)
		var six: Dictionary = data.duplicate(true)
		six["extensions"]["recruitment"]["operations"]["fx-ten"].pop_back()
		_check(not Codec.valid_profile(six), "A pack size other than 1, 5 or 10 should still be rejected")


## The interrupted 10-card pack completes once on the next launch, with the cost stored in the journal.
func _test_pending_ten() -> void:
	var directory := _copy_fixture("pending_ten")
	var store := Store.new(_catalog, directory)
	_check(store.open_profile() and store.club != null, "Interrupted 10-card profile did not open: " + store.status)
	if store.club == null:
		return
	var operations: Dictionary = store.snapshot()["extensions"].get("recruitment", {}).get("operations", {})
	_check(operations.has("fx-pending-ten") and operations["fx-pending-ten"].size() == 10,
		"Pending 10-card journal was not applied: " + store.status)
	_check(store.club.card_ids().size() == 23 and store.gold() == 1001000 - 3000,
		"Pending pack added %d cards and left %d GOLD" % [store.club.card_ids().size(), store.gold()])
	_check(not store.has_pending_recruitment() and not FileAccess.file_exists(directory.path_join("recruitment.pending.json")),
		"Journal was not cleared after the pack was saved")
	var again := Store.new(_catalog, directory)
	_check(again.open_profile() and again.club.card_ids().size() == 23 and again.gold() == 998000,
		"Reopening changed the cards or GOLD of the completed pack")
	_check(again.recruit("fx-pending-ten", PackedStringArray()) and again.club.card_ids().size() == 23,
		"Replaying the saved operation id should return the stored result without adding cards")


func _test_fresh_install() -> void:
	var directory := PREFIX + Crypto.new().generate_random_bytes(8).hex_encode()
	_directories.append(directory)
	var store := Store.new(_catalog, directory)
	_check(store.open_profile() and store.club != null and store.gold() == 1000
		and store.snapshot()["matches"]["completed"] == 0, "Fresh install did not create a profile: " + store.status)
	_check(store.recruit("fresh-one", PackedStringArray(_catalog.player_ids().slice(0, 1))) and store.gold() == 700,
		"Fresh install could not open a 1-card pack: " + store.status)
	var again := Store.new(_catalog, directory)
	_check(again.open_profile() and again.club.card_ids().size() == store.club.card_ids().size(),
		"Fresh install profile did not reopen")


## Update install: the PB-SYSTEM-001 profile opens in the real main scene with club, gold and record intact,
## every lobby destination opens and returns, and the lobby fits phone and foldable windows.
func _test_update_install() -> void:
	var directory := _copy_fixture("ten_pack")
	var main: Control = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	main.save_directory = directory
	root.add_child(main)
	await process_frame
	var store = main._store
	_check(store.club != null, "PB-SYSTEM-001 profile did not open: " + str(store.status))
	if store.club == null:
		main.queue_free()
		await process_frame
		return
	var record: Dictionary = store.snapshot()["matches"]
	_check(store.club.card_ids().size() == 29 and store.gold() == 996425 and record["completed"] == 3
		and record["wins"] == 1 and record["losses"] == 1 and record["draws"] == 1,
		"Club data changed on load: %d cards, %d GOLD, %s" % [store.club.card_ids().size(), store.gold(), record])
	var lobby: Control = main.get_node("%Lobby")
	_check(lobby.get_node("%ClubName").text == tr(store.club.club_name) and lobby.get_node("%ClubName").text != "PROJECT BASEBALL",
		"Lobby club name missing")
	_check(lobby.get_node("%Wallet").text == "996,425", "Lobby gold missing: " + lobby.get_node("%Wallet").text)
	_check("1" in lobby.get_node("%ClubRecord").text and lobby.get_node("%ClubRecord").text != "—", "Lobby record missing")
	_check(lobby.get_node("%PowerGauge").value > 0.0, "Lobby lineup rating missing")
	_check(not lobby.get_node("%Notice").visible, "Lobby shows a save notice: " + lobby.get_node("%Notice").text)
	var before: Dictionary = store.snapshot()["club"]
	await _visit_routes(main, lobby)
	_check(store.snapshot()["club"] == before and store.gold() == 996425, "Visiting the lobby routes changed the club or gold")
	await _check_layouts(lobby)
	main.queue_free()
	await process_frame


func _visit_routes(main: Control, lobby: Control) -> void:
	var margins: Control = main.get_node("Margins")
	for id in Lobby.BUTTON_ROUTES:
		if id in ["HomeTab", "Settings"]:
			continue
		var visible := _shown(main)
		lobby.get_node("%" + id).pressed.emit()
		for frame in 2:
			await process_frame
		var opened: Control = null
		for child in _shown(main):
			if child not in visible:
				opened = child
		_check(opened != null and not margins.visible, "Lobby button did not open a screen: " + id)
		if opened == null:
			continue
		# Use the screen's own back button, as a player would; screens without one emit back_requested.
		var back := _back_button(opened)
		if back != null:
			back.pressed.emit()
		elif opened.has_signal("back_requested"):
			opened.back_requested.emit()
		else:
			_check(false, "No way back from %s (%s)" % [id, opened.name])
		for frame in 2:
			await process_frame
		_check(margins.visible and lobby.is_visible_in_tree(), "Lobby did not return from: " + id)
	lobby.get_node("%Settings").pressed.emit()
	await process_frame
	lobby.get_node("%Settings").pressed.emit()
	await process_frame
	_check(margins.visible and lobby.is_visible_in_tree(), "Settings did not close")


func _back_button(screen: Control) -> Button:
	for node in screen.find_children("Back", "Button", true, false):
		if node.is_visible_in_tree() and not node.disabled:
			return node
	return null


func _shown(main: Control) -> Array[Control]:
	var shown: Array[Control] = []
	for child in main.get_children():
		if child is Control and child.visible and child.name != "Margins":
			shown.append(child)
	return shown


func _check_layouts(lobby: Control) -> void:
	var previous := root.size
	for resolution in SIZES:
		root.size = resolution
		for frame in 3:
			await process_frame
		var visible := root.get_visible_rect()
		var navigation: Control = lobby.get_node("%Navigation")
		_check(visible.encloses(navigation.get_global_rect()), "Bottom navigation clipped at %s: %s" % [resolution, navigation.get_global_rect()])
		for tab in ["HomeTab", "MatchTab", "MyTeam", "RecruitPlayers", "PlayerGrowth", "LeagueTab"]:
			var button: Control = lobby.get_node("%" + tab)
			_check(visible.encloses(button.get_global_rect()) and button.size.y >= 56.0, "%s clipped at %s" % [tab, resolution])
		_check(visible.encloses(lobby.get_node("%ClubName").get_global_rect()), "Club name off screen at %s" % resolution)
	root.size = previous
	await process_frame


func _copy_fixture(name: String) -> String:
	var directory := PREFIX + Crypto.new().generate_random_bytes(8).hex_encode()
	_directories.append(directory)
	var target := ProjectSettings.globalize_path(directory)
	DirAccess.make_dir_recursive_absolute(target)
	var source := FIXTURES.path_join(name)
	for file in DirAccess.get_files_at(source):
		var bytes := FileAccess.get_file_as_bytes(source.path_join(file))
		var output := FileAccess.open(target.path_join(file), FileAccess.WRITE)
		output.store_buffer(bytes)
		output.close()
	return directory


func _check(valid: bool, message: String) -> void:
	if not valid:
		printerr(message)
		_failures += 1
