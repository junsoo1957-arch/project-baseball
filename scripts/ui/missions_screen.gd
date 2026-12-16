extends MarginContainer
## Missions and achievements (PB-UI-008 layout): daily, weekly and achievement tabs with claimable counts, one
## row per mission (progress bar, reward tags, claim button) and a claim-all button. Rewards and their one-time
## rule stay in missions.gd and the profile store; claim-all calls the same claim for each ready mission.
signal back_requested
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Missions = preload("res://scripts/domain/missions.gd")
const Kit = preload("res://scripts/ui/roster_kit.gd")
const Style = preload("res://scripts/ui/career_style.gd")
const Tokens = preload("res://scripts/ui/lobby_tokens.gd")
const SCOPES := {"daily": "일일 미션", "weekly": "주간 미션", "life": "업적"}
const HINTS := {"daily": "매일 0시(한국 시간)에 초기화", "weekly": "매주 월요일 초기화", "life": "한 번만 받을 수 있는 보상"}
var _store: Store
var _list: GridContainer
var _status: Label
var _wallet: Label
var _hint: Label
var _claim_all: Button
var _tabs := {}
var _scope := "daily"


func setup(store: Store) -> void:
	_store = store


func _ready() -> void:
	var page := Kit.page(self, "미션 · 업적", true)
	_wallet = page["gold"]
	page["back"].pressed.connect(func(): back_requested.emit())
	var body: VBoxContainer = page["body"]
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	body.add_child(tabs)
	var group := ButtonGroup.new()
	for scope in SCOPES:
		var tab := Button.new()
		tab.name = "Tab_" + scope
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.button_group = group
		Kit.style_chip(tab)
		tab.button_pressed = scope == _scope
		tab.pressed.connect(_show.bind(scope))
		tabs.add_child(tab)
		_tabs[scope] = tab
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	body.add_child(bar)
	_hint = Kit.label("", 18, Kit.MUTED)
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(_hint)
	_claim_all = Kit.paint(Button.new(), "Active", 56)
	_claim_all.name = "ClaimAll"
	_claim_all.custom_minimum_size.x = 200
	_claim_all.pressed.connect(_claim_ready)
	bar.add_child(_claim_all)
	_list = Kit.columns(Kit.scroll(body))
	_status = Kit.label("", 19, Kit.MUTED)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_status)
	_refresh()


func _show(scope: String) -> void:
	_scope = scope
	_refresh()


func _refresh() -> void:
	_wallet.text = Tokens.grouped(_store.gold())
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var state := _store.missions_snapshot()
	for scope in SCOPES:
		var count := _ready_ids(state, scope).size()
		_tabs[scope].text = SCOPES[scope] + ("  %d" % count if count > 0 else "")
	_hint.text = HINTS[_scope]
	var ready := _ready_ids(state, _scope)
	_claim_all.text = "모두 받기 (%d)" % ready.size() if ready.size() > 0 else "모두 받기"
	_claim_all.disabled = ready.is_empty()
	var order := []
	for id in Missions.TASKS:
		if Missions.TASKS[id][0] == _scope:
			var rank := 0 if Missions.ready(state, id) else (2 if state["claimed"].has(id) else 1)
			order.append([rank, order.size(), id])
	order.sort()
	for entry in order:
		_list.add_child(_row(entry[2], state))


func _ready_ids(state: Dictionary, scope: String) -> Array:
	var ids := []
	for id in Missions.TASKS:
		if Missions.TASKS[id][0] == scope and Missions.ready(state, id):
			ids.append(id)
	return ids


func _row(id: String, state: Dictionary) -> Control:
	var spec: Array = Missions.TASKS[id]
	var claimed: bool = state["claimed"].has(id)
	var ready := Missions.ready(state, id)
	var progress := int(state["progress"].get(id, 0))
	var panel := Kit.panel(16)
	panel.name = "Mission_" + id
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if ready:
		var style := Kit.glass(18, 16)
		style.border_color = Style.ACCENT
		style.set_border_width_all(2)
		panel.add_theme_stylebox_override("panel", style)
	panel.modulate.a = 0.6 if claimed else 1.0
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 8)
	row.add_child(words)
	words.add_child(Kit.label(spec[5], 22, Color.WHITE, true))
	var meter := HBoxContainer.new()
	meter.add_theme_constant_override("separation", 10)
	words.add_child(meter)
	meter.add_child(Kit.meter(float(progress) / float(spec[2]), Style.GOOD if progress >= int(spec[2]) else Style.ACCENT))
	meter.add_child(Kit.label("%d / %d" % [progress, spec[2]], 17, Kit.MUTED))
	var rewards := HBoxContainer.new()
	rewards.add_theme_constant_override("separation", 6)
	words.add_child(rewards)
	if int(spec[3]) > 0:
		rewards.add_child(Kit.tag("골드 +%s" % Tokens.grouped(spec[3]), Color(1, 0.85, 0.47, 0.16), Kit.VALUE))
	if int(spec[4]) > 0:
		rewards.add_child(Kit.tag("강화 재료 +%d" % spec[4], Color(0.56, 0.84, 0.7, 0.16), Color("#9fe3c0")))
	var button := Kit.paint(Button.new(), "Active" if ready else "Glass", 60)
	button.name = "Claim"
	button.custom_minimum_size.x = 132
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.text = "받기" if ready else ("완료" if claimed else "진행 중")
	button.disabled = not ready
	button.pressed.connect(_claim.bind(id, _period(state, id)))
	row.add_child(button)
	return panel


func _period(state: Dictionary, id: String) -> int:
	var scope: String = Missions.TASKS[id][0]
	return int(state["day"]) if scope == "daily" else (int(state["week"]) if scope == "weekly" else 0)


func _claim(id: String, period: int) -> void:
	_status.text = "보상 수령 완료" if _store.claim_mission(id, period) else _store.status
	_refresh()


func _claim_ready() -> void:
	var state := _store.missions_snapshot()
	var claimed := 0
	for id in _ready_ids(state, _scope):
		if not _store.claim_mission(id, _period(state, id)):
			_status.text = _store.status
			_refresh()
			return
		claimed += 1
	_status.text = "보상 %d개 수령 완료" % claimed
	_refresh()
