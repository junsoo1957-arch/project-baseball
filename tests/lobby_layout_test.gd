extends SceneTree
## PB-UI-004 lobby layout: every routed control and the header stay on screen without scrolling and labels fit their
## buttons. PB-UI-007-R2: the static hero art (no idle animation) keeps both heads on screen and clear of every control,
## career, manager mode and match play are the three primary cards and the other features are secondary menus.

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
	root.size = Vector2i(720, 1280)
	lobby.notice("저장 공간을 확인할 수 없습니다. 진행 상황이 저장되지 않을 수 있습니다.")
	for frame in 3:
		await process_frame
	_check_layout(lobby, Vector2i(720, 1280), " with a notice")
	root.size = Vector2i(600, 720)
	for frame in 3:
		await process_frame
	_check_layout(lobby, Vector2i(600, 720), " with a notice")
	lobby.notice("")
	_check_static(lobby)
	main.queue_free()
	await process_frame
	if _failures == 0:
		print("Lobby layout: %d sizes keep every route and the header on screen, both hero heads uncovered, primary and secondary menus split; the art is static." % SIZES.size())
	quit(1 if _failures else 0)


func _check_layout(lobby: Control, resolution: Vector2i, suffix := "") -> void:
	var tag := " at %s%s" % [resolution, suffix]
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
	# Both heads stay whole on screen and no control, header part or notice covers them.
	var covers: Array[Control] = [lobby.get_node("%Notice"), lobby.get_node("%Navigation")]
	for id in lobby.BUTTON_ROUTES:
		covers.append(lobby.get_node("%" + id))
	for id in ["ClubPanel", "WalletPanel", "PowerPanel"]:
		covers.append(lobby.get_node("%" + id))
	var hero: Control = lobby.get_node("%Hero")
	_check(hero.is_visible_in_tree() and hero.texture.resource_path == "res://assets/lobby/pb_lobby_hero_001.png",
		"Hero art missing" + tag)
	var heads: Array[Rect2] = lobby.hero_heads()
	for head in heads:
		_check(viewport.encloses(head), "Hero head off screen %s%s" % [head, tag])
		_check(head.size.y >= 90.0, "Hero head too small %s%s" % [head, tag])
		for control in covers:
			if control.is_visible_in_tree() and control.get_global_rect().intersects(head):
				_fail("%s covers a hero head%s" % [control.name, tag])
	var notice: Control = lobby.get_node("%Notice")
	if notice.visible:
		_check(viewport.encloses(notice.get_global_rect()), "Notice off screen" + tag)
		for control in covers.slice(1):
			if control.is_visible_in_tree() and control.get_global_rect().intersects(notice.get_global_rect()):
				_fail("Notice overlaps %s%s" % [control.name, tag])
	var layout_left: float = lobby.get_node("Layout").get_global_rect().position.x
	if lobby.wide:
		for head in heads:
			_check(head.end.x <= layout_left + 0.5, "Hero head under the control pane" + tag)
	else:
		var art := hero.get_global_rect()
		_check(art.position.x <= 0.5 and art.end.x >= viewport.end.x - 1.0 and art.position.y <= 0.5,
			"Hero art leaves a gap at the sides or top" + tag)
	# Career, manager mode and match play are the primary cards; every other feature is a smaller secondary menu.
	var primary: Control = lobby.get_node("%Primary")
	var smallest := INF
	for id in lobby.PRIMARY:
		var card: Control = lobby.get_node("%" + id)
		_check(card.get_parent() == primary, "Primary card outside the primary group: " + id + tag)
		smallest = minf(smallest, card.size.x * card.size.y)
	for pill: Control in lobby.get_node("%Menu").get_children():
		_check(pill.size.x * pill.size.y < smallest, "Secondary menu as large as a primary card: %s%s" % [pill.name, tag])


## The R2 art is a still illustration: the old batter sprite and its idle loop are gone and nothing on the lobby
## runs a per-frame update.
func _check_static(lobby: Control) -> void:
	_check(lobby.get_node_or_null("%Mascot") == null, "Old lobby batter still present")
	for node in lobby.find_children("*", "", true, false):
		var script: Script = node.get_script()
		_check(script == null or not script.resource_path.ends_with("lobby_mascot.gd"), "Idle animation script on " + node.name)
		_check(not node.is_processing() or node is ScrollContainer, "Lobby node animates every frame: " + node.name)
	_check(lobby.get_node("%Primary").get_child_count() == 3 and lobby.get_node("%Menu").get_child_count() == 8,
		"Lobby menu groups changed")
	# The primary cards keep the existing destinations: career, auto match (manager mode) and direct match. A separate
	# lobby is used so the presses do not open the screens.
	var standalone: Control = load("res://scenes/lobby/lobby.tscn").instantiate()
	root.add_child(standalone)
	var routes: Array[StringName] = []
	standalone.route_requested.connect(func(route: StringName) -> void: routes.append(route))
	for id in standalone.PRIMARY:
		standalone.get_node("%" + id).pressed.emit()
	standalone.free()
	_check(routes == [&"career", &"auto", &"manual"], "Primary cards changed their routes: %s" % [routes])


func _fail(message: String) -> void:
	_check(false, message)


func _check(valid: bool, message: String) -> void:
	if not valid:
		printerr(message)
		_failures += 1
