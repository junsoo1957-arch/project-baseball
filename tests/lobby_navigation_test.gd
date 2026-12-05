extends SceneTree
## Opens the lobby destinations that other suites do not cover through the real main scene and returns.

const ROUTES := {
	"LeagueTab": "LeagueScreen",
	"EquipmentShortcut": "",
	"FacilitiesShortcut": "",
	"MissionsShortcut": "",
	"TutorialShortcut": "",
}

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var main: Control = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	main.save_directory = "user://test-lobby-navigation-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(main)
	await process_frame
	var lobby: Control = main.get_node("%Lobby")
	var margins: Control = main.get_node("Margins")
	var before: Dictionary = main._store.snapshot()["club"]
	for id in ROUTES:
		var existing := main.get_children()
		lobby.get_node("%" + id).pressed.emit()
		await process_frame
		var opened: Control = null
		for child in main.get_children():
			if child not in existing and child is Control:
				opened = child
		_check(opened != null and opened.has_signal("back_requested"), "Lobby route did not open a screen: " + id)
		_check(not margins.visible, "Lobby stayed visible behind: " + id)
		if ROUTES[id] != "" and opened != null:
			_check(opened.name == ROUTES[id], "Unexpected screen for %s: %s" % [id, opened.name])
		if opened != null:
			opened.back_requested.emit()
		await process_frame
		_check(margins.visible and lobby.is_visible_in_tree(), "Lobby did not return from: " + id)
	_check(main._store.snapshot()["club"] == before, "Opening lobby destinations changed the club")
	main.queue_free()
	await process_frame
	if _failures == 0:
		print("Lobby navigation: league, equipment, facilities, missions and guide open and return.")
	quit(1 if _failures else 0)


func _check(valid: bool, message: String) -> void:
	if not valid:
		printerr(message)
		_failures += 1
