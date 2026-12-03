extends MarginContainer
signal back_requested
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Missions = preload("res://scripts/domain/missions.gd")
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
	var back := Button.new()
	back.text = "‹ 로비로 돌아가기"
	back.custom_minimum_size.y = 48
	body.add_child(back)
	back.pressed.connect(func(): back_requested.emit())
	var heading := Label.new()
	heading.text = "미션 · 업적"
	heading.add_theme_font_size_override("font_size", 28)
	body.add_child(heading)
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
func _refresh() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var state := _store.missions_snapshot()
	for scope in ["daily", "weekly", "life"]:
		var heading := Label.new()
		heading.text = {"daily":"일일 미션", "weekly":"주간 미션", "life":"업적"}[scope]
		_list.add_child(heading)
		for id in Missions.TASKS:
			var spec: Array = Missions.TASKS[id]
			if spec[0] != scope:
				continue
			var label := Label.new()
			label.text = "%s (%d/%d)" % [spec[5], int(state["progress"].get(id, 0)), spec[2]]
			_list.add_child(label)
			var button := Button.new()
			button.custom_minimum_size.y = 48
			button.text = "수령 완료" if state["claimed"].has(id) else "보상 수령 · %d G / 재료 %d" % [spec[3], spec[4]]
			button.disabled = not Missions.ready(state, id)
			_list.add_child(button)
			var period := int(state["day"]) if scope == "daily" else (int(state["week"]) if scope == "weekly" else 0)
			button.pressed.connect(_claim.bind(id, period))
func _claim(id: String, period: int) -> void:
	_status.text = "보상 수령 완료" if _store.claim_mission(id, period) else _store.status
	_refresh()
