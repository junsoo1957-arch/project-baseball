extends Node
## PB-UI-007: touch drag scrolling with inertia for every ScrollContainer.
## A press that moves past SLOP becomes a drag of the innermost container that can still scroll along the gesture,
## so a list inside a page, or a page under its header, never fight over one finger. The press that started the drag
## is cancelled (no button fires after a scroll) and the release keeps the finger's speed as a decaying fling.
## Attached as an internal child by Presentation for every ScrollContainer; the engine's own drag is held off with a
## large deadzone so only one of them moves the list. Mouse wheel and scroll bars are unchanged.

## Canvas pixels a press may move before it counts as a drag (a tap keeps its button).
const SLOP := 14.0
## Share of the fling speed left after one second.
const FRICTION := 0.12
const MIN_SPEED := 30.0
const MAX_SPEED := 7000.0
## Only the last part of the gesture sets the fling speed.
const SAMPLE_USEC := 90000
const OFF_SCREEN := Vector2(-100000, -100000)

## Helpers whose container holds the current press, and the one that took the gesture.
static var _candidates: Array = []
static var _owner: Node = null
static var _synthetic := false

var _scroll: ScrollContainer
var _start := Vector2.ZERO
var _origin := 0.0
var _axis := 1
var _samples: Array = []
var _speed := 0.0


## Adds the helper once to `scroll` (a container with meta touch_scroll_off keeps the engine's behaviour).
## Untyped on purpose: the call is deferred and the container may be gone by then.
static func attach(target) -> void:
	if not is_instance_valid(target) or not target is ScrollContainer:
		return
	var scroll: ScrollContainer = target
	if scroll.has_meta("touch_scroll") or scroll.has_meta("touch_scroll_off"):
		return
	var helper: Node = load("res://scripts/ui/touch_scroll.gd").new()
	helper.name = "TouchScroll"
	scroll.set_meta("touch_scroll", helper)
	scroll.scroll_deadzone = 1 << 20
	scroll.add_child(helper, false, Node.INTERNAL_MODE_BACK)


static func of(scroll: ScrollContainer) -> Node:
	return scroll.get_meta("touch_scroll") if scroll.has_meta("touch_scroll") else null


static func dragging() -> bool:
	return is_instance_valid(_owner) and _owner._samples.size() > 0


func _ready() -> void:
	_scroll = get_parent() as ScrollContainer
	set_process(false)


func _exit_tree() -> void:
	_candidates.erase(self)
	if _owner == self:
		_owner = null


## True while a fling is still moving the list.
func flinging() -> bool:
	return is_processing()


func _input(event: InputEvent) -> void:
	if _synthetic or _scroll == null:
		return
	var emulated := event.device == InputEvent.DEVICE_ID_EMULATION
	if event is InputEventScreenTouch and event.index == 0 \
			or event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not emulated:
		if event.pressed:
			_press(event.position)
		else:
			_release()
	elif event is InputEventScreenDrag and event.index == 0 \
			or event is InputEventMouseMotion and not emulated and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_move(event.position)
	elif emulated and _owner == self and (event is InputEventMouseMotion or event is InputEventMouseButton):
		# The mouse copy of a touch the list has taken never reaches the button under the finger.
		get_viewport().set_input_as_handled()


func _press(point: Vector2) -> void:
	if _owner == self:
		_owner = null
	_samples.clear()
	if not _scroll.is_visible_in_tree() or not _scroll.get_global_rect().has_point(point) or _covered():
		_candidates.erase(self)
		return
	_start = point
	# A touch stops a moving list where it is and holds the list: it is not a tap on the row under the finger.
	if is_processing():
		set_process(false)
		_speed = 0.0
		_candidates.clear()
		_owner = self
		_begin(_axis, point)
		return
	if self not in _candidates:
		_candidates.append(self)


func _move(point: Vector2) -> void:
	if _owner == null and self in _candidates:
		var delta := point - _start
		if delta.length() < SLOP:
			return
		var axis := 1 if absf(delta.y) >= absf(delta.x) else 0
		_owner = _choose(axis, point)
		_candidates.clear()
		if _owner != null:
			_owner._begin(axis, point)
	if _owner != self:
		return
	var offset := (point - _start)[_axis]
	_set_offset(_origin - offset)
	_samples.append([Time.get_ticks_usec(), point[_axis]])
	while _samples.size() > 2 and Time.get_ticks_usec() - int(_samples[0][0]) > SAMPLE_USEC:
		_samples.pop_front()
	get_viewport().set_input_as_handled()


func _begin(axis: int, point: Vector2) -> void:
	_axis = axis
	_start = point
	_origin = _offset()
	_samples = [[Time.get_ticks_usec(), point[axis]]]
	_scroll.scroll_started.emit()


func _release() -> void:
	_candidates.erase(self)
	if _owner != self:
		return
	_owner = null
	get_viewport().set_input_as_handled()
	_speed = 0.0
	# A finger that stopped before lifting leaves the list where it is.
	var now := Time.get_ticks_usec()
	while not _samples.is_empty() and now - int(_samples[0][0]) > SAMPLE_USEC:
		_samples.pop_front()
	if _samples.size() >= 2:
		var first: Array = _samples.front()
		var last: Array = _samples.back()
		var seconds := float(int(last[0]) - int(first[0])) / 1000000.0
		if seconds > 0.0:
			_speed = clampf(-(float(last[1]) - float(first[1])) / seconds, -MAX_SPEED, MAX_SPEED)
	_samples.clear()
	_cancel_press()
	set_process(absf(_speed) > MIN_SPEED)
	if not is_processing():
		_scroll.scroll_ended.emit()


func _process(delta: float) -> void:
	var before := _offset()
	_set_offset(before + _speed * delta)
	_speed *= pow(FRICTION, delta)
	if absf(_speed) < MIN_SPEED or is_equal_approx(_offset(), before):
		_speed = 0.0
		set_process(false)
		_scroll.scroll_ended.emit()


## The deepest container under the press that can still move along `axis`.
func _choose(axis: int, _point: Vector2) -> Node:
	var best: Node = null
	for helper in _candidates:
		if not is_instance_valid(helper) or not helper._can_scroll(axis):
			continue
		if best == null or best._scroll.is_ancestor_of(helper._scroll):
			best = helper
	return best


func _can_scroll(axis: int) -> bool:
	var mode := _scroll.vertical_scroll_mode if axis == 1 else _scroll.horizontal_scroll_mode
	if mode == ScrollContainer.SCROLL_MODE_DISABLED:
		return false
	var bar: ScrollBar = _scroll.get_v_scroll_bar() if axis == 1 else _scroll.get_h_scroll_bar()
	return bar.max_value - bar.page > 0.5


func _offset() -> float:
	return float(_scroll.scroll_vertical if _axis == 1 else _scroll.scroll_horizontal)


func _set_offset(value: float) -> void:
	var bar: ScrollBar = _scroll.get_v_scroll_bar() if _axis == 1 else _scroll.get_h_scroll_bar()
	value = clampf(value, 0.0, maxf(0.0, bar.max_value - bar.page))
	if _axis == 1:
		_scroll.scroll_vertical = roundi(value)
	else:
		_scroll.scroll_horizontal = roundi(value)


## A dialog or a full-screen layer drawn over the list keeps its own touches.
func _covered() -> bool:
	var viewport := get_viewport()
	for window in viewport.get_embedded_subwindows():
		if window.visible and window.exclusive:
			return true
	var hovered := viewport.gui_get_hovered_control()
	if hovered == null or hovered == _scroll or _scroll.is_ancestor_of(hovered):
		return false
	for handle in _scroll.get_meta("touch_scroll_handles", []):
		if is_instance_valid(handle) and (handle == hovered or handle.is_ancestor_of(hovered)):
			return false
	return true


## Moves the held press off every control and releases it there, so the button under the finger does not fire.
func _cancel_press() -> void:
	var viewport := get_viewport()
	_synthetic = true
	var motion := InputEventMouseMotion.new()
	motion.position = OFF_SCREEN
	motion.global_position = OFF_SCREEN
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	viewport.push_input(motion, true)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = OFF_SCREEN
	up.global_position = OFF_SCREEN
	viewport.push_input(up, true)
	_synthetic = false
