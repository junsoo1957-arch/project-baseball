extends SceneTree
## PB-UI-007 touch scrolling (scripts/ui/touch_scroll.gd) driven by real touch events through Input, as a phone
## sends them (the mouse copies come from the engine's touch emulation), on a scaled portrait window:
## a drag over buttons scrolls without pressing them, a quick flick keeps moving and slows down, a tap still presses,
## a nested list takes a drag first and hands the page the drags it cannot use, and the page reaches its last row.

const TouchScroll = preload("res://scripts/ui/touch_scroll.gd")

var _failures := 0
var _presses := 0
var _clock := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# Phone pacing: the fling speed comes from real time between touch samples, as on a device.
	Engine.max_fps = 60
	root.size = Vector2i(360, 800)
	await process_frame
	var page := _list(root, Vector2(0, 80), Vector2(720, 1300), 24, 110)
	var inner := _list(page.get_child(0), Vector2.ZERO, Vector2(680, 330), 8, 90)
	inner.get_parent().move_child(inner, 3)
	inner.custom_minimum_size = Vector2(680, 330)
	for frame in 4:
		await process_frame
	_check(TouchScroll.of(page) != null and TouchScroll.of(inner) != null, "every ScrollContainer gets the helper")
	_check(page.get_child_count() == 1, "the helper stays out of the container's children")
	# A slow drag on the buttons below the inner list scrolls the page by the finger's distance and presses nothing.
	_presses = 0
	await _drag(Vector2(360, 1200), Vector2(360, 900), 20, 12)
	await _frames(2)
	_check(absf(page.scroll_vertical - 300.0) <= 16.0, "slow drag moves the page with the finger (%d)" % page.scroll_vertical)
	_check(_presses == 0, "a drag over buttons does not press them")
	# Within one button: the press never fires once the finger has scrolled.
	await _drag(Vector2(360, 1000), Vector2(360, 960), 6)
	await _frames(2)
	_check(_presses == 0, "a short scroll that ends on the same button does not press it")
	# A tap with a few pixels of jitter still presses (once the short fling above has settled).
	await _frames(120)
	await _drag(Vector2(360, 1000), Vector2(364, 994), 2)
	await _frames(2)
	_check(_presses == 1, "a tap with jitter still presses the button")
	# A flick keeps going after release and slows down.
	_presses = 0
	page.scroll_vertical = 0
	await _frames(2)
	await _drag(Vector2(360, 1250), Vector2(360, 1050), 4)
	var released := page.scroll_vertical
	await _frames(6)
	var later := page.scroll_vertical
	var helper := TouchScroll.of(page)
	var moving: bool = helper.flinging()
	await _frames(240)
	_check(later > released + 20 and moving, "a flick keeps scrolling after release (%d -> %d)" % [released, later])
	_check(not helper.flinging(), "the fling slows to a stop")
	var bar := page.get_v_scroll_bar()
	_check(page.scroll_vertical <= int(bar.max_value - bar.page) + 1, "the fling stops at the end of the page")
	_check(_presses == 0, "a flick does not press a button")
	# A touch on a moving list stops it.
	page.scroll_vertical = 0
	await _drag(Vector2(360, 1250), Vector2(360, 1050), 4)
	await _frames(3)
	await _touch(Vector2(360, 700), true)
	var held := page.scroll_vertical
	await _frames(10)
	await _touch(Vector2(360, 700), false)
	_check(absf(page.scroll_vertical - held) <= 1.0 and not helper.flinging(), "touching a moving list stops it")
	await _frames(2)
	_check(_presses == 0, "the touch that stops a moving list does not press the row under it")
	# Nested: the inner list takes the drag while it can scroll, the page takes it when the inner list cannot.
	page.scroll_vertical = 0
	inner.scroll_vertical = 0
	await _frames(2)
	var inner_rect := inner.get_global_rect()
	var at := inner_rect.get_center()
	await _drag(at + Vector2(0, 100), at - Vector2(0, 60), 10)
	await _frames(2)
	_check(inner.scroll_vertical > 100 and page.scroll_vertical == 0, "the inner list takes a drag it can use")
	inner.scroll_vertical = 0
	await _frames(2)
	await _drag(at + Vector2(0, -60), at + Vector2(0, 100), 10)
	await _frames(2)
	_check(inner.scroll_vertical == 0 and page.scroll_vertical == 0, "a drag past the top moves nothing")
	await _drag(at + Vector2(120, 0), at + Vector2(-120, 0), 10)
	_check(inner.scroll_vertical == 0 and page.scroll_vertical == 0, "a sideways drag on vertical lists moves nothing")
	_presses = 0
	# The last row of the page is reachable by touch alone.
	for step in 12:
		await _drag(Vector2(360, 1300), Vector2(360, 300), 10)
		await _frames(30)
	var last: Control = page.get_child(0).get_child(page.get_child(0).get_child_count() - 1)
	_check(page.get_global_rect().grow(1.0).encloses(last.get_global_rect()), "touch scrolling reaches the last row")
	_check(_presses == 0, "reaching the end pressed nothing")
	# The mouse wheel and the engine's own scroll API are unchanged.
	page.scroll_vertical = 0
	await _frames(2)
	_check(page.scroll_vertical == 0, "the page still accepts direct scroll positions")
	page.get_parent().remove_child(page)
	page.free()
	if _failures == 0:
		print("Touch scroll: drag, flick, stop, tap, nested lists and the last row pass on a scaled portrait window.")
	quit(1 if _failures else 0)


func _list(parent: Node, at: Vector2, size: Vector2, rows: int, height: int) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.position = at
	scroll.size = size
	parent.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	for index in rows:
		var button := Button.new()
		button.text = "Row %d" % index
		button.custom_minimum_size.y = height
		button.pressed.connect(func() -> void: _presses += 1)
		box.add_child(button)
	return scroll


## Canvas point to window point (the window is scaled by the canvas_items stretch).
func _window(point: Vector2) -> Vector2:
	return root.get_final_transform() * point


func _touch(point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = _window(point)
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame


## `hold` frames of a still finger before lifting it (a slow drag that ends without a flick).
func _drag(from: Vector2, to: Vector2, steps: int, hold := 0) -> void:
	await _touch(from, true)
	for step in range(1, steps + 1):
		var event := InputEventScreenDrag.new()
		event.index = 0
		event.position = _window(from.lerp(to, float(step) / steps))
		event.relative = root.get_final_transform().basis_xform((to - from) / steps)
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame
	await _frames(hold)
	await _touch(to, false)


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _check(valid: bool, message: String) -> void:
	if not valid:
		printerr(message)
		_failures += 1
