extends Node
## Plays already-authored dialogue. The career screen owns all choices and save operations.

var beat := 0
var intro: Control
var line: Label
var hint: Label
var choices: Control
var continue_action: Callable
var save_beat: Callable
var paint_beat: Callable
var _count := 0
var _effects := true
var _revealed := false
var _typing: Tween
static var _native_tap_usec := -200000


func start(count: int, resume: int, effects: bool, show_intro: bool) -> void:
	_count = count
	beat = clampi(resume, 0, count - 1)
	_effects = effects
	choices.hide()
	_show_beat()
	if _effects and show_intro and resume == 0:
		intro.show()
		_typing.kill()
		_typing = create_tween()
		_typing.tween_interval(1.25)
		_typing.tween_callback(_close_intro)


func on_touch(event: InputEvent) -> void:
	var tapped: bool = (event is InputEventScreenTouch and event.pressed and event.index == 0) or (
		event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	if not tapped:
		return
	var now := Time.get_ticks_usec()
	if event is InputEventScreenTouch:
		_native_tap_usec = now
	elif event.device == InputEvent.DEVICE_ID_EMULATION and now - _native_tap_usec < 150000:
		get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	advance()


func advance() -> void:
	if intro.visible:
		_close_intro()
	elif not _revealed:
		_finish_line()
	elif beat + 1 < _count:
		if not save_beat.is_valid() or save_beat.call(beat + 1):
			beat += 1
			_show_beat()
	elif continue_action.is_valid():
		continue_action.call()


func _close_intro() -> void:
	intro.hide()
	_type_line()


func _show_beat() -> void:
	paint_beat.call(beat)
	_type_line()


func _type_line() -> void:
	if _typing and _typing.is_valid():
		_typing.kill()
	_revealed = false
	line.visible_ratio = 0.0
	hint.text = "터치하여 대사 펼치기"
	if not _effects:
		_finish_line()
		return
	_typing = create_tween()
	var duration := clampf(line.text.length() * 0.023, 0.25, 1.5)
	_typing.tween_property(line, "visible_ratio", 1.0, duration)
	_typing.tween_callback(_finish_line)


func _finish_line() -> void:
	if _typing and _typing.is_valid():
		_typing.kill()
	line.visible_ratio = 1.0
	_revealed = true
	var last := beat == _count - 1
	choices.visible = last
	hint.text = "터치하여 계속" if not last or continue_action.is_valid() else "아래에서 선택"
