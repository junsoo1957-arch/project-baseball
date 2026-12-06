extends SceneTree
## Renders the real player management screens with the same in-memory seed for before/after comparison.
## Usage: xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/roster_capture.gd -- --capture-dir=/abs/dir [--prefix=after]

const Card = preload("res://scripts/domain/player_card.gd")
const WINDOWS := {
	"720x1280": Vector2i(720, 1280),
	"720x1600": Vector2i(720, 1600),
	"fold-cover-720x1840": Vector2i(720, 1840),
	"fold-open-1068x1280": Vector2i(1068, 1280),
}

var _capture_dir := ""
var _prefix := "roster"
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			_capture_dir = argument.trim_prefix("--capture-dir=")
		elif argument.begins_with("--prefix="):
			_prefix = argument.trim_prefix("--prefix=")
	if _capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		printerr("Roster capture needs --capture-dir and a display (for example xvfb-run).")
		quit(1)
		return
	TranslationServer.set_locale("ko")
	var main: Control = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	main.save_directory = "user://test-roster-capture-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(main)
	await process_frame
	_seed(main)
	var lobby: Control = main.get_node("%Lobby")
	for id in WINDOWS:
		DisplayServer.window_set_size(WINDOWS[id])
		root.size = WINDOWS[id]
		await _settle()
		for screen in [["team", "%MyTeam", "TeamScreen"], ["collection", "%PlayerCollection", "CollectionScreen"],
				["growth", "%PlayerGrowth", "GrowthScreen"]]:
			lobby.get_node(screen[1]).pressed.emit()
			await _settle()
			var view: Control = main.get_node(screen[2])
			await _shot("%s-%s" % [screen[0], id])
			if view.has_method("open_detail") and id == "720x1280":
				view.open_detail(view.call("first_card_id"))
				await _settle()
				await _shot("%s-detail-%s" % [screen[0], id])
				view.close_detail()
				await _settle()
			if screen[0] == "team" and id == "720x1280":
				view.get_node("%LineupRows").get_child(0).pressed.emit()
				await _settle()
				await _shot("team-selected-%s" % id)
				view._selected_position = ""
				view._refresh()
				await _settle()
			if screen[0] == "growth" and id == "720x1280":
				for tap in 2:
					view.get_node("%Train").pressed.emit()
					await _settle()
				await _shot("growth-trained-%s" % id)
			view.get_node("%Back").pressed.emit()
			await _settle()
	main.queue_free()
	await process_frame
	quit(_failures)


## Adds owned cards in memory only: A grades, signatures, duplicates and varied levels.
func _seed(main: Node) -> void:
	var store = main._store
	var catalog = main._catalog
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


func _settle() -> void:
	for frame in 5:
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
