extends MarginContainer
## Rookie club guide (PB-UI-008 layout): a progress card, then one row per step with its number, reward and the
## next action (go there, claim the reward, or done). Steps and rewards stay in tutorial.gd and the profile store.
signal back_requested
signal route_requested(route: StringName)
const T = preload("res://scripts/domain/tutorial.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Kit = preload("res://scripts/ui/roster_kit.gd")
const Style = preload("res://scripts/ui/career_style.gd")
const Tokens = preload("res://scripts/ui/lobby_tokens.gd")
var _store: Store
var _list: VBoxContainer
var _status: Label
var _wallet: Label


func setup(store: Store) -> void:
	_store = store


func _ready() -> void:
	var page := Kit.page(self, "신인 구단 가이드", true, Tokens.MAX_WIDTH)
	_wallet = page["gold"]
	page["back"].pressed.connect(func(): back_requested.emit())
	var body: VBoxContainer = page["body"]
	_list = Kit.scroll(body, 10)
	_status = Kit.label("", 19, Kit.MUTED)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_status)
	_refresh()


func _refresh() -> void:
	_wallet.text = Tokens.grouped(_store.gold())
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var state := _store.tutorial_snapshot()
	var done: int = state["done"].size()
	var overview := Kit.panel(18)
	_list.add_child(overview)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	overview.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	column.add_child(top)
	top.add_child(Kit.disc(preload("res://art/r5/icons/tactics.png"), 64))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(words)
	words.add_child(Kit.label("완료 %d / %d" % [done, T.STEPS.size()], 25, Color.WHITE, true))
	words.add_child(Kit.label("단계를 마칠 때마다 골드를 받을 수 있습니다.", 18, Kit.MUTED))
	column.add_child(Kit.meter(float(done) / T.STEPS.size(), Style.GOOD if done == T.STEPS.size() else Style.ACCENT))
	var toggle := Kit.paint(Button.new(), "Menu", 56)
	toggle.name = "Toggle"
	toggle.text = "가이드 다시 시작" if state["skipped"] else "가이드 숨기기"
	toggle.pressed.connect(_command.bind("resume" if state["skipped"] else "skip", ""))
	column.add_child(toggle)
	if state["skipped"]:
		return
	for i in range(T.STEPS.size()):
		_list.add_child(_row(i, state))


func _row(index: int, state: Dictionary) -> Control:
	var key: String = T.STEPS[index]
	var claimed: bool = state["claimed"].has(key)
	var ready := T.ready(state, key)
	var panel := Kit.panel(14)
	panel.name = "Step_" + key
	if ready:
		var style := Kit.glass(18, 14)
		style.border_color = Style.ACCENT
		style.set_border_width_all(2)
		panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var number := Kit.label("✓" if claimed else str(index + 1), 22, Color.WHITE, true)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	number.custom_minimum_size = Vector2(48, 48)
	number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	number.add_theme_stylebox_override("normal", Style.flat(Style.GOOD if claimed else Color(1, 1, 1, 0.1), 24, 0, 0))
	row.add_child(number)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", 4)
	row.add_child(words)
	words.add_child(Kit.label(T.LABELS[index], 22, Color.WHITE, true))
	words.add_child(Kit.label("보상 골드 +%d" % T.GOLD[index], 17, Kit.VALUE if not claimed else Kit.MUTED))
	var button := Kit.paint(Button.new(), "Active" if ready else ("Glass" if claimed else "Menu"), 60)
	button.name = "Action"
	button.custom_minimum_size.x = 150
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if claimed:
		button.text = "완료"
		button.disabled = true
	elif ready:
		button.text = "%d G 받기" % T.GOLD[index]
		button.pressed.connect(_command.bind("claim", key))
	else:
		button.text = "바로 가기"
		button.pressed.connect(_navigate.bind(StringName(T.ROUTES[index])))
	row.add_child(button)
	return panel


func _navigate(route: StringName) -> void:
	route_requested.emit(route)


func _command(action: String, key: String) -> void:
	_status.text = "저장 완료" if _store.tutorial_command(action, key) else _store.status
	_refresh()
