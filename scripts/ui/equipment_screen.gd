extends MarginContainer
## Equipment (PB-UI-008 layout): resource strip, grade filter chips, an item grid and a detail panel with the
## owner picker and actions. The panel sits under the grid on phones and beside it on unfolded and split screens.
## Upgrade, salvage, fusion and equip rules stay in equipment_inventory.gd and the profile store.
signal back_requested
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Equipment = preload("res://scripts/domain/equipment_inventory.gd")
const Kit = preload("res://scripts/ui/roster_kit.gd")
const Style = preload("res://scripts/ui/career_style.gd")
const Tokens = preload("res://scripts/ui/lobby_tokens.gd")
const NAMES := {"bat":"배트", "batting_gloves":"배팅 장갑", "helmet":"헬멧", "pitcher_glove":"투수 글러브", "pitcher_shoes":"투수 스파이크", "pitcher_sleeve":"암슬리브"}
const GRADES := ["일반", "고급", "희귀", "영웅", "전설", "신화"]
const COLORS := ["bfc5cf", "65d38a", "69adff", "c09aff", "ffd269", "ff7777"]
const WIDE := 980.0
var _store: Store
var _catalog: Catalog
var _list: GridContainer
var _details: Label
var _title: Label
var _stats: Label
var _wallet: Label
var _resources: Label
var _status: Label
var _owners: OptionButton
var _split: BoxContainer
var _panel: PanelContainer
var _filter := 0
var _buttons := {}
var _selected := ""
var _fusion := PackedStringArray()
var _confirm: ConfirmationDialog


func setup(store: Store, catalog: Catalog) -> void:
	_store = store
	_catalog = catalog


func _ready() -> void:
	var page := Kit.page(self, "장비 관리", true)
	_wallet = page["gold"]
	page["back"].pressed.connect(func(): back_requested.emit())
	var body: VBoxContainer = page["body"]
	_resources = Kit.label("", 19, Kit.MUTED)
	body.add_child(_resources)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	body.add_child(chips)
	var group := ButtonGroup.new()
	for index in GRADES.size() + 1:
		var chip := Button.new()
		chip.text = "전체" if index == 0 else GRADES[index - 1]
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.button_group = group
		Kit.style_chip(chip, Style.ACCENT if index == 0 else Color(COLORS[index - 1]))
		chip.custom_minimum_size.x = 0
		chip.button_pressed = index == 0
		chip.pressed.connect(func(): _filter = index; _refresh())
		chips.add_child(chip)
	_split = BoxContainer.new()
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.add_theme_constant_override("separation", 12)
	body.add_child(_split)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.25
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_split.add_child(scroll)
	_list = GridContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("h_separation", 10)
	_list.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_list)
	_panel = Kit.panel(16)
	_panel.name = "Detail"
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split.add_child(_panel)
	var detail := VBoxContainer.new()
	detail.add_theme_constant_override("separation", 10)
	_panel.add_child(detail)
	_title = Kit.label("", 24, Color.WHITE, true)
	detail.add_child(_title)
	_stats = Kit.label("", 19, Kit.VALUE, true)
	detail.add_child(_stats)
	_details = Kit.label("", 18, Kit.MUTED)
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_details)
	_owners = OptionButton.new()
	Kit.style_option(_owners)
	_owners.custom_minimum_size.y = 60
	_owners.fit_to_longest_item = false
	_owners.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail.add_child(_owners)
	for row in [[["장착", "Active"], ["해제", "Menu"], ["강화", "Active"]],
			[["잠금 전환", "Menu"], ["분해", "Menu"], ["합성 선택", "Menu"]],
			[["합성 실행", "Auto"], ["선택 초기화", "Glass"]]]:
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 8)
		detail.add_child(bar)
		for entry in row:
			var button := Kit.paint(Button.new(), entry[1], 58)
			button.text = entry[0]
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.add_theme_font_size_override("font_size", 19)
			button.pressed.connect(_act.bind(entry[0]))
			bar.add_child(button)
			_buttons[entry[0]] = button
	_status = Kit.label("", 18, Kit.MUTED)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_status)
	_confirm = ConfirmationDialog.new()
	_confirm.get_ok_button().text = "확인"
	_confirm.get_cancel_button().text = "취소"
	Kit.style_dialog(_confirm)
	add_child(_confirm)
	_split.resized.connect(_arrange)
	_refresh()
	_arrange()


## Grid above the panel on phones; grid beside it once the page is wide enough.
func _arrange() -> void:
	var wide := _split.size.x >= WIDE
	_split.vertical = not wide
	_list.columns = 3 if wide and _split.size.x >= 1100 else 2
	_panel.size_flags_vertical = Control.SIZE_FILL if wide else Control.SIZE_SHRINK_END


func _item() -> Dictionary:
	for item in _store.equipment_snapshot().get("items", []):
		if item["id"] == _selected:
			return item
	return {}


func _select(id: String) -> void:
	_selected = id
	_refresh()


func _refresh() -> void:
	var inv := _store.equipment_snapshot()
	var equipped: Dictionary = inv.get("equipped", {})
	_wallet.text = Tokens.grouped(_store.gold())
	_resources.text = "강화 재료 %d  ·  보유 장비 %d / 500  ·  합성 선택 %d / 3" % [int(inv.get("materials", 0)),
		inv.get("items", []).size(), _fusion.size()]
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for item in inv.get("items", []):
		var tier := Equipment.GRADES.find(item["grade"])
		if _filter > 0 and tier != _filter - 1:
			continue
		_list.add_child(_tile(item, tier, equipped))
	_owners.clear()
	var item := _item()
	var empty := item.is_empty()
	for caption in ["장착", "해제", "강화", "잠금 전환", "분해", "합성 선택"]:
		_buttons[caption].disabled = empty
	_buttons["합성 실행"].disabled = _fusion.size() != 3
	_buttons["합성 실행"].text = "합성 실행 %d/3" % _fusion.size()
	_title.text = "장비를 선택하세요"
	_title.add_theme_color_override("font_color", Color.WHITE)
	_stats.text = ""
	_details.text = "목록에서 장비를 누르면 능력치와 강화 정보를 확인할 수 있습니다."
	_owners.visible = not empty
	if empty:
		return
	var level := int(item["upgrade"])
	var target := level + 1
	var tier := Equipment.GRADES.find(item["grade"])
	var slot: Dictionary = Equipment.SLOTS[item["slot"]]
	_title.text = "%s %s +%d" % [GRADES[tier], NAMES[item["slot"]], level]
	_title.add_theme_color_override("font_color", Color(COLORS[tier]))
	_stats.text = "능력치 +%d" % (Equipment.base_bonus(item["grade"]) + Equipment.upgrade_bonus(level))
	_buttons["잠금 전환"].text = "잠금 해제" if item["locked"] else "잠금"
	_buttons["합성 선택"].text = "합성 취소" if _selected in _fusion else "합성 선택"
	if level < Equipment.MAX_UPGRADE:
		var pity := int(inv.get("pity", {}).get(_selected, 0))
		var chance := 100 if pity + 1 >= Equipment.pity_limit(target) else Equipment.chance(target)
		_details.text = "강화 +%d → +%d  ·  성공 %d%%  ·  누적 실패 %d\n비용 %s G · 재료 %d" % [level, target, chance, pity,
			Tokens.grouped(_store.facility_upgrade_cost(item["grade"], target)), Equipment.material_cost(target)]
	else:
		_details.text = "최대 강화 단계입니다."
	for id in _store.club.card_ids():
		var card := _store.club.find_card(id)
		var player := _catalog.find_player(card.player_id)
		if player["role"] != slot["role"]:
			continue
		_owners.add_item("%s · Lv %d · %s" % [tr(str(player["name"])), card.level, id.right(6)])
		_owners.set_item_metadata(_owners.item_count - 1, id)
		if equipped.get(_selected, "") == id:
			_owners.select(_owners.item_count - 1)
	_buttons["장착"].disabled = _owners.item_count == 0
	_buttons["해제"].disabled = not equipped.has(_selected)
	_buttons["강화"].disabled = level >= Equipment.MAX_UPGRADE
	_buttons["분해"].disabled = item["locked"] or equipped.has(_selected)
	_buttons["합성 선택"].disabled = item["locked"] or equipped.has(_selected) or level != 0 or tier >= 4


## One item card: grade stripe and name, upgrade level and owner or lock state.
func _tile(item: Dictionary, tier: int, equipped: Dictionary) -> Button:
	var id: String = item["id"]
	var tint := Color(COLORS[tier])
	var button := Button.new()
	button.name = "Item_" + id
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 96
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var chosen := id == _selected
	for state in ["normal", "hover", "pressed", "disabled"]:
		var box := Style.flat(Color(1, 1, 1, 0.12 if state == "pressed" or chosen else (0.09 if state == "hover" else 0.06)), 16, 14, 10)
		box.border_width_left = 6
		box.border_color = tint
		if chosen:
			box.set_border_width_all(2)
			box.border_width_left = 6
			box.border_color = Style.ACCENT
		button.add_theme_stylebox_override(state, box)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 18
	column.offset_right = -10
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 2)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(column)
	var heading := Kit.label("%s +%d" % [NAMES[item["slot"]], int(item["upgrade"])], 21, Color.WHITE, true)
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(heading)
	var marks := PackedStringArray([GRADES[tier]])
	if equipped.has(id):
		marks.append("장착 중")
	if item["locked"]:
		marks.append("잠금")
	if id in _fusion:
		marks.append("합성 선택")
	var line := Kit.label(" · ".join(marks), 16, tint)
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(line)
	button.pressed.connect(_select.bind(id))
	return button


func _act(action: String) -> void:
	var item := _item()
	if action == "선택 초기화":
		_fusion.clear()
		_refresh()
		return
	if action == "합성 실행":
		if _fusion.size() == 3:
			_ask("선택한 장비 3개를 소모하여 합성할까요?", _fuse.bind(_fusion.duplicate()))
		return
	if item.is_empty():
		return
	var ok := false
	match action:
		"장착":
			if _owners.selected >= 0:
				ok = _store.equip_item(_selected, str(_owners.get_item_metadata(_owners.selected)))
		"해제": ok = _store.unequip_item(_selected)
		"잠금 전환": ok = _store.set_equipment_lock(_selected, not item["locked"])
		"강화":
			_ask("골드와 재료를 소모하여 강화할까요?", _upgrade.bind(_selected))
			return
		"분해":
			_ask("장비를 분해하여 재료 %d개를 받을까요?" % Equipment.salvage_value(item), _salvage.bind(_selected))
			return
		"합성 선택":
			if _selected in _fusion:
				_fusion.remove_at(_fusion.find(_selected))
			elif _fusion.size() < 3:
				_fusion.append(_selected)
			_refresh()
			return
	_finish(ok)


func _ask(message: String, callback: Callable) -> void:
	for connection in _confirm.confirmed.get_connections():
		_confirm.confirmed.disconnect(connection["callable"])
	_confirm.dialog_text = message
	_confirm.confirmed.connect(callback, CONNECT_ONE_SHOT)
	_confirm.popup_centered()


func _upgrade(id: String) -> void:
	var ok := _store.upgrade_item(id, Crypto.new().generate_random_bytes(16).hex_encode())
	_finish(ok)
	if ok:
		_status.text = "강화 성공" if _store.last_upgrade.get("success", false) else "강화 실패: 단계 유지"


func _salvage(id: String) -> void:
	_finish(_store.salvage_item(id))


func _fuse(ids: PackedStringArray) -> void:
	_finish(_store.fuse_items(ids))


func _finish(ok: bool) -> void:
	_status.text = "저장 완료" if ok else _store.status
	if ok:
		_fusion.clear()
	_refresh()
