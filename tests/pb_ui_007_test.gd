extends SceneTree
## PB-UI-007: the career header folds as the page scrolls, a finger drag reaches the last line of a long career page,
## wide (Fold unfolded, split) windows keep pages and dialogue at a readable width, the story dialogue types in and a
## tap shows it at once, and the match and practice buttons are flat (no textured gloss). Display only.

const Main = preload("res://scenes/main/main.tscn")
const Store = preload("res://scripts/infrastructure/career_store.gd")
const Career = preload("res://scripts/ui/career_screen.gd")
const Clubhouse = preload("res://scripts/ui/clubhouse_theme.gd")
const Arcade = preload("res://scripts/ui/arcade_ui.gd")
const PRO_V4 := "res://tests/fixtures/pb_career_004/pro_home.json"
## Window sizes: phone, Galaxy Fold cover (folded) and inner screen (unfolded), split-screen half.
const PHONE := Vector2i(360, 800)
const FOLD_COVER := Vector2i(360, 922)
const FOLD_OPEN := Vector2i(600, 720)
const SPLIT := Vector2i(412, 450)
var _failures := 0
var _base: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.max_fps = 60
	_base = "user://pb-ui-007-test-" + Crypto.new().generate_random_bytes(8).hex_encode()
	for size in [PHONE, FOLD_COVER, FOLD_OPEN, SPLIT]:
		await _story_and_profile(size)
	_flat_buttons()
	print("PB-UI-007 folding header, touch to the last line, wide windows, story entrance, flat buttons: failures=%d"
		% _failures)
	quit(int(_failures > 0))


func _story_and_profile(size: Vector2i) -> void:
	root.size = size
	var tag := " at %dx%d" % [size.x, size.y]
	var directory := _base.path_join("pro-%dx%d" % [size.x, size.y])
	_copy(PRO_V4, directory)
	var main := Main.instantiate()
	main.save_directory = _base.path_join("manager")
	main.career_directory = directory
	root.add_child(main)
	await process_frame
	(main.get_node("%Lobby").get_node("%Career") as Button).pressed.emit()
	await _frames(3)
	var career: Control = main._career_screen
	var screen := root.get_visible_rect()
	# Story: the plate sits on the box, the lines are large, the dock stays on screen and readable on wide screens.
	var dock := _find(career, "StoryDock")
	var box := _find(career, "StoryBox")
	_check(dock != null and box != null and _find(career, "SpeakerPlate") != null, "story dock, box and plate" + tag)
	if dock != null and box != null:
		_check(screen.grow(1.0).encloses(dock.get_global_rect()), "story dock on screen" + tag)
		_check(dock.size.x <= Career.MAX_CONTENT + 8.0, "story dock keeps a readable width" + tag)
		var lines := box.find_children("*", "Label", true, false)
		_check(not lines.is_empty() and lines.any(func(label: Label) -> bool:
			return label.get_theme_font_size("font_size") >= 30), "dialogue text is at least 30 px" + tag)
		_check(lines.any(func(label: Label) -> bool: return label.visible_ratio < 1.0), "lines type in" + tag)
		var tap := InputEventMouseButton.new()
		tap.button_index = MOUSE_BUTTON_LEFT
		tap.pressed = true
		_check(not career._body.visible, "the choices start hidden" + tag)
		for index in 3:
			if career._story.beat == 1:
				break
			box.gui_input.emit(tap)
		_check(career._story.beat == 1 and not career._body.visible, "taps advance to the next line before choices" + tag)
		box.gui_input.emit(tap)
		await process_frame
		_check(career._body.visible, "choices appear after the last line" + tag)
	(career._shell.find_child("ProPlan_balance", true, false) as Button).pressed.emit()
	career._story.advance()
	(career._shell.find_child("StoryContinue", true, false) as Button).pressed.emit()
	await _frames(2)
	career._open_profile()
	await _frames(4)
	# Profile: the header is open at the top and folds to its bar with the compact title once scrolled.
	var scroll := _find(career, "CareerScroll") as ScrollContainer
	var head: Control = career._fold.get("head")
	var folded := _find(career, "FoldedTitle")
	_check(scroll != null and head != null and folded != null, "profile page has a folding header" + tag)
	if scroll == null or head == null or folded == null:
		main.queue_free()
		await process_frame
		return
	_check(head.offset_bottom > Career.FOLDED + 100.0 and not folded.visible, "header open at the top" + tag)
	var content := _find(career, "CareerContent")
	_check(content.size.x <= Career.MAX_CONTENT + 4.0, "page content keeps a readable width" + tag)
	# A finger drags the page up until the last line shows; the header ends folded.
	var area := _find(career, "CareerArea")
	var from := Vector2(screen.size.x * 0.6, screen.size.y * 0.8)
	var to := Vector2(screen.size.x * 0.6, screen.size.y * 0.3)
	for attempt in 30:
		if scroll.scroll_vertical >= _bottom(scroll):
			break
		await _drag(from, to, 14, 10)
		await _frames(4)
	_check(scroll.scroll_vertical >= _bottom(scroll), "touch drags reach the end of the page" + tag)
	await _frames(2)
	var last := content.get_child(content.get_child_count() - 1) as Control
	_check(area.get_global_rect().grow(1.0).encloses(last.get_global_rect()), "the last card is fully visible" + tag)
	_check(is_equal_approx(head.offset_bottom, Career.FOLDED) and folded.visible, "header folded with its title" + tag)
	# Dragging back down opens it again.
	for attempt in 30:
		if scroll.scroll_vertical <= 0:
			break
		await _drag(to, from, 14, 10)
		await _frames(4)
	await _frames(2)
	_check(scroll.scroll_vertical == 0 and head.offset_bottom > Career.FOLDED + 100.0 and not folded.visible,
		"header opens again at the top" + tag)
	main.queue_free()
	await process_frame


func _flat_buttons() -> void:
	var theme := Clubhouse.shared()
	for tone in Clubhouse.TONES:
		for state in ["normal", "hover", "pressed", "disabled"]:
			_check(theme.get_stylebox(state, "Club" + tone) is StyleBoxFlat, "flat %s %s button" % [tone, state])
	var practice := Button.new()
	Arcade.button(practice, "blue")
	_check(practice.get_theme_stylebox("normal") is StyleBoxFlat, "practice buttons are flat")
	practice.free()


func _bottom(scroll: ScrollContainer) -> int:
	return int(scroll.get_v_scroll_bar().max_value - scroll.get_v_scroll_bar().page) - 1


func _drag(from: Vector2, to: Vector2, steps: int, hold: int) -> void:
	await _touch(from, true)
	for step in range(1, steps + 1):
		var event := InputEventScreenDrag.new()
		event.index = 0
		event.position = root.get_final_transform() * from.lerp(to, float(step) / steps)
		event.relative = root.get_final_transform().basis_xform((to - from) / steps)
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame
	await _frames(hold)
	await _touch(to, false)


func _touch(point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = root.get_final_transform() * point
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame


func _find(career: Control, id: String) -> Control:
	return career._shell.find_child(id, true, false) as Control if is_instance_valid(career._shell) else null


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _copy(source: String, directory: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var file := FileAccess.open(directory.path_join(Store.FILE), FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(source))
	file.close()


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: " + message)
		_failures += 1
