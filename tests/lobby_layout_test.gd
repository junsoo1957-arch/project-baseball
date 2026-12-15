extends SceneTree
## PB-UI-004 lobby layout: every routed control and the header stay on screen without scrolling,
## the batter stays inside the stage above the match buttons, labels fit their buttons and the
## idle pose moves over time.

const SIZES := [
	Vector2i(720, 1280), Vector2i(360, 800), Vector2i(320, 568), Vector2i(412, 915),
	Vector2i(540, 720), Vector2i(393, 852), Vector2i(360, 640),
	# PB-UI-007: Galaxy Fold cover (folded) and inner (unfolded) screens, and split-screen halves.
	Vector2i(360, 922), Vector2i(600, 720), Vector2i(412, 450), Vector2i(600, 400),
]

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	TranslationServer.set_locale("ko")
	var main: Control = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	main.save_directory = "user://test-lobby-layout-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(main)
	await process_frame
	var lobby: Control = main.get_node("%Lobby")
	for resolution in SIZES:
		root.size = resolution
		for frame in 3:
			await process_frame
		_check_layout(lobby, resolution)
	_check_idle(lobby.get_node("%Mascot"))
	var mascot: Control = lobby.get_node("%Mascot")
	_check(mascot.is_processing(), "Idle does not run on the visible lobby")
	main.get_node("Margins").hide()
	await process_frame
	_check(not mascot.is_processing(), "Idle keeps running while the lobby is hidden")
	main.get_node("Margins").show()
	await process_frame
	_check(mascot.is_processing(), "Idle does not resume when the lobby returns")
	main.queue_free()
	await process_frame
	if _failures == 0:
		print("Lobby layout: %d sizes keep every route, header and batter on screen; idle pose moves and pauses while hidden." % SIZES.size())
	quit(1 if _failures else 0)


func _check_layout(lobby: Control, resolution: Vector2i) -> void:
	var tag := " at %s" % resolution
	var viewport := Rect2(Vector2.ZERO, lobby.get_viewport_rect().size).grow(0.5)
	for id in lobby.BUTTON_ROUTES:
		var target: Control = lobby.get_node("%" + id)
		_check(target.is_visible_in_tree(), "Hidden lobby route: " + id + tag)
		_check(viewport.encloses(target.get_global_rect()), "Lobby route off screen: " + id + tag)
		_check(target.size.x >= 56.0 and target.size.y >= 56.0, "Lobby touch target too small: " + id + tag)
		for label in target.find_children("*", "Label", true, false):
			if label.visible and label.text != "":
				var need: Vector2 = label.get_combined_minimum_size()
				var rect: Rect2 = label.get_global_rect()
				_check(target.get_global_rect().grow(1.0).encloses(rect) and rect.size.y + 0.5 >= need.y,
					"Label clipped in %s: %s%s" % [id, label.text, tag])
	for id in ["ClubPanel", "WalletPanel", "PowerPanel", "ClubName", "ClubRecord"]:
		var part: Control = lobby.get_node("%" + id)
		_check(viewport.encloses(part.get_global_rect()), "Header part off screen: " + id + tag)
	var scroll: ScrollContainer = lobby.get_node("%Scroll")
	_check(scroll.get_v_scroll_bar().max_value <= scroll.size.y + 1.0, "Lobby needs scrolling" + tag)
	var stage: Control = lobby.get_node("%Stage")
	var mascot: Control = lobby.get_node("%Mascot")
	var hero := mascot.get_global_rect()
	_check(stage.get_global_rect().grow(0.5).encloses(hero), "Batter leaves the stage" + tag)
	_check(hero.size.y >= stage.size.y * 0.35, "Batter too small" + tag)
	_check(hero.end.y <= lobby.get_node("%PlayMatch").get_global_rect().position.y, "Batter overlaps match buttons" + tag)
	var header: Rect2 = lobby.get_node("%Header").get_global_rect()
	_check(hero.position.y >= header.end.y, "Batter overlaps the header" + tag)


func _check_idle(mascot: Control) -> void:
	mascot.phase = 0.0
	var start: Vector3 = mascot.idle_pose()
	mascot.phase = 1.3
	var later: Vector3 = mascot.idle_pose()
	_check(start != later, "Idle pose does not change over time")
	for step in 40:
		mascot.phase = step * 0.25
		var pose: Vector3 = mascot.idle_pose()
		_check(absf(pose.x) <= mascot.shift + 0.01 and absf(pose.y - 1.0) <= mascot.breathe + 0.001
			and absf(pose.z) <= deg_to_rad(mascot.sway_degrees) + 0.001, "Idle pose exceeds its range")


func _check(valid: bool, message: String) -> void:
	if not valid:
		printerr(message)
		_failures += 1
