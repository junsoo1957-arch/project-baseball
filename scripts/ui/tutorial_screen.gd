extends MarginContainer
signal back_requested
signal route_requested(route: StringName)
const T = preload("res://scripts/domain/tutorial.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
var _store: Store
var _list: VBoxContainer
var _status: Label
func setup(store: Store) -> void:
	_store = store
func _ready() -> void:
	for edge in ["left", "right", "top", "bottom"]:
		add_theme_constant_override("margin_" + edge, 12)
	var body := VBoxContainer.new()
	add_child(body)
	_button(body, "‹ 로비로 돌아가기", func(): back_requested.emit())
	var title := Label.new()
	title.text = "신인 구단 가이드"
	title.add_theme_font_size_override("font_size", 28)
	body.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_status)
	_refresh()
func _button(parent: Container, caption: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size.y = 48
	parent.add_child(b)
	b.pressed.connect(action)
	return b
func _refresh() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var state := _store.tutorial_snapshot()
	var info := Label.new()
	info.text = "완료 %d / 7 · 보유 골드 %d" % [state["done"].size(), _store.gold()]
	_list.add_child(info)
	_button(_list, "가이드 다시 시작" if state["skipped"] else "나중에 진행", _command.bind("resume" if state["skipped"] else "skip", ""))
	if state["skipped"]:
		return
	for i in range(T.STEPS.size()):
		var key: String = T.STEPS[i]
		var label := Label.new()
		label.text = "%d. %s" % [i + 1, T.LABELS[i]]
		_list.add_child(label)
		if state["claimed"].has(key):
			_button(_list, "보상 수령 완료", func(): pass).disabled = true
		elif T.ready(state, key):
			_button(_list, "%d 골드 수령" % T.GOLD[i], _command.bind("claim", key))
		else:
			_button(_list, "진행하기", _navigate.bind(StringName(T.ROUTES[i])))
func _navigate(route: StringName) -> void:
	route_requested.emit(route)
func _command(action: String, key: String) -> void:
	_status.text = "저장 완료" if _store.tutorial_command(action, key) else _store.status
	_refresh()
