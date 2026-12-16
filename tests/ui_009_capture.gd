extends SceneTree
## PB-UI-009: renders every lobby screen (PB-UI-008 list plus batting practice, settings and save data) and the
## growth training flow on phone, tall, fold cover, fold open and split windows, with one in-memory seed.
## Usage: xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/ui_009_capture.gd -- \
##   --capture-dir=/abs/dir [--prefix=after] [--mode=shots|video] [--only=equipment,missions]
## Video mode walks the screens in the window it starts with and should run with --fixed-fps 30 --write-movie.

const Card = preload("res://scripts/domain/player_card.gd")
const WINDOWS := {
	"720x1280": Vector2i(720, 1280),
	"720x1600": Vector2i(720, 1600),
	"fold-cover-720x1844": Vector2i(720, 1844),
	"fold-open-1066x1280": Vector2i(1066, 1280),
	"split-1172x1280": Vector2i(1172, 1280),
}
## Lobby button, the screen's node lookup (name or script file) and a capture id.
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
	["practice", "%BattingPractice", "batting_screen.gd"],
	["save", "", "save_screen.gd"],
	["settings", "", ""],
]

var _capture_dir := ""
var _prefix := "ui009"
var _mode := "shots"
var _only := ""
var _main: Control
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		for key in ["capture-dir", "prefix", "mode", "only"]:
			if argument.begins_with("--%s=" % key):
				set("_" + key.replace("-", "_"), argument.trim_prefix("--%s=" % key))
	if _capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		printerr("UI-009 capture needs --capture-dir and a display (for example xvfb-run).")
		quit(1)
		return
	TranslationServer.set_locale("ko")
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	_main.save_directory = "user://test-ui009-capture-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(_main)
	await process_frame
	_seed()
	if _mode == "video":
		await _video()
	else:
		await _shots()
	_main.queue_free()
	await process_frame
	quit(1 if _failures else 0)


func _shots() -> void:
	for window in WINDOWS:
		_resize(WINDOWS[window])
		await _settle()
		for entry in SCREENS:
			if not _only.is_empty() and not entry[0] in _only.split(","):
				continue
			var screen := await _open(entry)
			if screen == null:
				continue
			await _shot("%s-%s" % [entry[0], window])
			if window == "720x1280" or window.begins_with("fold-open") or entry[0] == "growth":
				await _states(entry[0], screen, window)
			await _close(screen)


## Extra states worth comparing: a selected item, a detail overlay, a second tab.
func _states(id: String, screen: Control, window: String) -> void:
	match id:
		"equipment":
			var items: Array = _main._store.equipment_snapshot().get("items", [])
			if not items.is_empty():
				screen.call("_select", items[0]["id"])
				await _settle()
				await _shot("equipment-selected-%s" % window)
		"collection", "team":
			if screen.has_method("open_detail"):
				screen.open_detail(screen.call("first_card_id"))
				await _settle()
				await _shot("%s-detail-%s" % [id, window])
				screen.close_detail()
				await _settle()
		"growth":
			# The real training transaction (in-memory seed, temporary save folder): the result it shows.
			if screen.has_method("select_card"):
				screen.call("_train")
				await _settle()
				await _hold(90)
				await _shot("growth-trained-%s" % window)
				var result := _main.find_child("GrowthResult", true, false)
				if result != null and result.has_method("close"):
					result.call("finish")
					var area := result.find_child("Scroll", true, false) as ScrollContainer
					area.scroll_vertical = int(area.get_v_scroll_bar().max_value)
					await _settle()
					await _shot("growth-trained-end-%s" % window)
					result.call("close")
					await _settle()
		"practice":
			var start := _find_button(screen, "START")
			if start != null and not start.disabled:
				start.pressed.emit()
				await _hold(40)
				await _shot("practice-live-%s" % window)
		"league":
			var standings := _find_button(screen, "순위")
			if standings != null:
				standings.pressed.emit()
				await _settle()
				await _shot("league-standings-%s" % window)


## Walks the screens in the current window (set it with a temporary override.cfg; --only limits the screens).
func _video() -> void:
	await _hold(20)
	for entry in SCREENS:
		if not _only.is_empty() and not entry[0] in _only.split(","):
			continue
		var screen := await _open(entry)
		if screen == null:
			continue
		await _hold(36)
		if entry[0] == "growth" and screen.has_method("select_card"):
			# PB-UI-009: two real training sessions, each with its growth result screen.
			for session in 2:
				screen.call("_train")
				await _hold(80)
				var result: Node = screen.get_node_or_null("GrowthResult")
				if result != null:
					var area := result.find_child("Scroll", true, false) as ScrollContainer
					for step in 45:
						area.scroll_vertical += 16
						await process_frame
					await _hold(40)
					result.call("close")
					await _hold(20)
			await _close(screen)
			await _hold(10)
			continue
		if entry[0] == "practice":
			var start := _find_button(screen, "START")
			if start != null and not start.disabled:
				start.pressed.emit()
				await _hold(150)
			await _close(screen)
			await _hold(10)
			continue
		var scroll := _first_scroll(screen)
		if scroll != null:
			for step in 24:
				scroll.scroll_vertical += 14
				await process_frame
			await _hold(12)
		if entry[0] == "equipment":
			var items: Array = _main._store.equipment_snapshot().get("items", [])
			if not items.is_empty():
				screen.call("_select", items[0]["id"])
				await _hold(30)
		await _close(screen)
		await _hold(10)


func _open(entry: Array) -> Control:
	if entry[0] in ["settings", "save"]:
		_main.call("_toggle_settings")
		await _settle()
		if entry[0] == "settings":
			return _main.get_node("%SettingsView")
		_main.get_node("%SaveData").pressed.emit()
	else:
		_main.get_node("%Lobby").get_node(entry[1]).pressed.emit()
	await _settle()
	for child in _main.get_children():
		var script: Script = child.get_script()
		if child is Control and child.visible and script != null and script.resource_path.ends_with(entry[2]):
			return child
	printerr("Screen did not open: " + entry[0])
	_failures += 1
	return null


func _close(screen: Control) -> void:
	if not is_instance_valid(screen):
		return
	if screen == _main.get_node("%SettingsView"):
		_main.call("_show_home")
		await _settle()
		return
	if screen.has_method("close_detail"):
		screen.close_detail()
	screen.back_requested.emit()
	await _settle()
	if is_instance_valid(screen) and screen.is_inside_tree():
		screen.get_parent().remove_child(screen)
		screen.queue_free()
		_main.get_node("Margins").show()
	_main.call("_show_home")
	await _settle()


func _find_button(node: Node, caption: String) -> Button:
	for child in node.find_children("*", "Button", true, false):
		var button := child as Button
		if button.is_visible_in_tree() and (button.text.contains(caption) or str(button.get("title")).contains(caption)):
			return button
	return null


func _first_scroll(node: Node) -> ScrollContainer:
	for child in node.find_children("*", "ScrollContainer", true, false):
		if (child as ScrollContainer).is_visible_in_tree():
			return child
	return null


## Owned cards in memory only (the same seed as roster_capture.gd), some gold and mission progress.
func _seed() -> void:
	var store = _main._store
	var catalog = _main._catalog
	var picks: Array[String] = []
	for player_id in catalog.player_ids():
		if catalog.find_player(player_id)["grade"] == "A" and picks.size() < 4:
			picks.append(player_id)
	for player_id in catalog.signature_ids().slice(0, 3):
		picks.append(player_id)
	var owned: PackedStringArray = store.club.card_ids()
	for index in 3:
		picks.append(store.club.find_card(owned[index]).player_id)
	for index in picks.size():
		var card := Card.new("capture-seed-%02d" % index, picks[index])
		card.level = 1 + index % 6
		card.experience = store.growth.threshold(card.level) + 10 * (index % 3)
		store.club.register_card(card, catalog.find_player(picks[index]))
	for index in 4:
		var starter = store.club.find_card(owned[index])
		starter.level = 2 + index
		starter.experience = store.growth.threshold(starter.level) + 15


func _resize(size: Vector2i) -> void:
	DisplayServer.window_set_size(size)
	root.size = size


func _hold(frames: int) -> void:
	for frame in frames:
		await process_frame


func _settle() -> void:
	for frame in 6:
		await process_frame


func _shot(id: String) -> void:
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	var path := _capture_dir.path_join("%s-%s.png" % [_prefix, id])
	if shot == null or shot.save_png(path) != OK:
		printerr("Capture failed: " + path)
		_failures += 1
	else:
		print("Captured " + path)
