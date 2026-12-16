extends SceneTree
## PB-UI-008: every management screen opened from the real lobby on phone, tall phone, Galaxy Fold cover, Fold
## unfolded, split and small landscape-ish windows. Checks per window and screen:
## - the screen fills the window and nothing visible lies outside it;
## - every visible, enabled button that is on screen is at least 56 px tall (touch target);
## - visible text is at least 15 px and carries no outline (the approved flat look);
## - wide windows switch card lists to two columns and the equipment panel beside its grid; phones keep one column;
## - the back button returns to the lobby.

const Card = preload("res://scripts/domain/player_card.gd")
## Physical window sizes (the project stretches them onto a 720 x 1280 minimum canvas).
const WINDOWS := {
	"phone-360x800": Vector2i(360, 800),
	"phone-720x1280": Vector2i(720, 1280),
	"fold-cover-360x922": Vector2i(360, 922),
	"fold-open-600x720": Vector2i(600, 720),
	"split-412x450": Vector2i(412, 450),
	"tablet-540x720": Vector2i(540, 720),
}
const SCREENS := [
	["recruit", "%RecruitPlayers", "recruit_screen.gd"],
	["collection", "%PlayerCollection", "collection_screen.gd"],
	["team", "%MyTeam", "team_screen.gd"],
	["growth", "%PlayerGrowth", "growth_screen.gd"],
	["equipment", "%EquipmentShortcut", "equipment_screen.gd"],
	["facilities", "%FacilitiesShortcut", "facilities_screen.gd"],
	["league", "%LeagueTab", "league_screen.gd"],
	["missions", "%MissionsShortcut", "missions_screen.gd"],
	["rewards", "%OfflineRewards", "offline_screen.gd"],
	["tactics", "%TeamTactics", "tactics_screen.gd"],
	["tutorial", "%TutorialShortcut", "tutorial_screen.gd"],
]
## Screens rebuilt in PB-UI-008 must also pass the text checks; the card art screens draw their own captions.
const FLAT := ["equipment", "facilities", "missions", "rewards", "tactics", "tutorial"]

var _main: Control
var _failures := 0
var _checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	TranslationServer.set_locale("ko")
	_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	_main.save_directory = "user://test-ui008-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(_main)
	await process_frame
	_seed()
	for window in WINDOWS:
		root.size = WINDOWS[window]
		await _settle()
		for entry in SCREENS:
			var screen := await _open(entry)
			if screen == null:
				_fail("%s did not open at %s" % [entry[0], window])
				continue
			_check_screen(entry[0], screen, window)
			await _back(entry[0], screen, window)
	var folder: String = _main.save_directory
	_main.queue_free()
	await process_frame
	_clean(folder)
	print("PB-UI-008 management screens on %d windows: checks=%d failures=%d" % [WINDOWS.size(), _checks, _failures])
	quit(1 if _failures else 0)


func _check_screen(id: String, screen: Control, window: String) -> void:
	var view := root.get_visible_rect()
	_expect(screen.get_global_rect().size.x >= view.size.x - 1.0 and screen.get_global_rect().size.y >= view.size.y - 1.0,
		"%s does not fill %s" % [id, window])
	for node in screen.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree() or _clipped(control):
			continue
		var rect := control.get_global_rect()
		if rect.size.x < 1.0 or rect.size.y < 1.0:
			continue
		if not view.grow(1.0).encloses(rect):
			_fail("%s: %s lies outside %s %s" % [id, control.name, window, rect])
			continue
		if control is BaseButton and not (control as BaseButton).disabled and control.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			_expect(rect.size.y >= 56.0, "%s: button %s is %.0f px tall at %s" % [id, control.name, rect.size.y, window])
		if id in FLAT and control is Label and not (control as Label).text.is_empty():
			var label := control as Label
			_expect(label.get_theme_font_size("font_size") >= 15, "%s: text '%s' under 15 px" % [id, label.text.left(16)])
			_expect(label.get_theme_constant("outline_size") == 0, "%s: text '%s' has an outline" % [id, label.text.left(16)])
	var wide := view.size.x >= 1000.0
	match id:
		"facilities", "missions":
			# Card lists turn to two columns once the list itself is 900 px across (Kit.columns).
			var grid := screen.find_children("*", "GridContainer", true, false)[0] as GridContainer
			_expect(grid.columns == (2 if grid.size.x >= 900.0 else 1), "%s: %d columns at %s" % [id, grid.columns, window])
			if view.size.x <= 720.0:
				_expect(grid.columns == 1, "%s: phone shows %d columns at %s" % [id, grid.columns, window])
		"equipment":
			var split: BoxContainer = screen.get("_split")
			_expect(split.vertical != wide, "equipment: panel placement wrong at " + window)


## True when the control sits inside a scroll area and is scrolled out of its visible part.
func _clipped(control: Control) -> bool:
	var parent := control.get_parent()
	while parent != null and parent is Control:
		if parent is ScrollContainer or (parent as Control).clip_contents:
			if not (parent as Control).get_global_rect().grow(1.0).encloses(control.get_global_rect()):
				return true
		parent = parent.get_parent()
	return false


func _open(entry: Array) -> Control:
	_main.get_node("%Lobby").get_node(entry[1]).pressed.emit()
	await _settle()
	for child in _main.get_children():
		var script: Script = child.get_script()
		if child is Control and child.visible and script != null and script.resource_path.ends_with(entry[2]):
			return child
	return null


## Presses the screen's own back button (the header button named Back) and expects the lobby again.
func _back(id: String, screen: Control, window: String) -> void:
	var back: Button = null
	for node in screen.find_children("Back", "Button", true, false):
		if (node as Button).is_visible_in_tree():
			back = node
			break
	_expect(back != null, "%s has no visible back button at %s" % [id, window])
	if back != null:
		back.pressed.emit()
	await _settle()
	if is_instance_valid(screen) and screen.is_inside_tree() and screen.visible:
		_fail("%s stayed open after back at %s" % [id, window])
		screen.get_parent().remove_child(screen)
		screen.queue_free()
		_main.get_node("Margins").show()
		await _settle()
	_expect(_main.get_node("%Lobby").is_visible_in_tree(), "%s: lobby not shown after back at %s" % [id, window])


func _seed() -> void:
	var store = _main._store
	var catalog = _main._catalog
	var owned: PackedStringArray = store.club.card_ids()
	var picks: Array[String] = []
	for player_id in catalog.signature_ids().slice(0, 2):
		picks.append(player_id)
	for index in 2:
		picks.append(store.club.find_card(owned[index]).player_id)
	for index in picks.size():
		var card := Card.new("ui008-seed-%02d" % index, picks[index])
		store.club.register_card(card, catalog.find_player(picks[index]))


func _clean(folder: String) -> void:
	var absolute := ProjectSettings.globalize_path(folder)
	if DirAccess.dir_exists_absolute(absolute):
		for name in DirAccess.get_files_at(absolute):
			DirAccess.remove_absolute(absolute.path_join(name))
		DirAccess.remove_absolute(absolute)


func _settle() -> void:
	for frame in 6:
		await process_frame


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_fail(message)


func _fail(message: String) -> void:
	_failures += 1
	if _failures <= 60:
		printerr("FAIL " + message)
