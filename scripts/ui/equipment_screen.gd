extends MarginContainer

signal back_requested
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Equipment = preload("res://scripts/domain/equipment_inventory.gd")
const NAMES := {"bat":"배트", "batting_gloves":"배팅 장갑", "helmet":"헬멧", "pitcher_glove":"투수 글러브", "pitcher_shoes":"투수 스파이크", "pitcher_sleeve":"암슬리브"}
const GRADES := ["일반", "고급", "희귀", "영웅", "전설", "신화"]
const COLORS := ["bfc5cf", "65d38a", "69adff", "c09aff", "ffd269", "ff7777"]
var _store: Store
var _catalog: Catalog
var _list: VBoxContainer
var _details: Label
var _wallet: Label
var _status: Label
var _owners: OptionButton
var _filter: OptionButton
var _buttons := {}
var _selected := ""
var _fusion := PackedStringArray()
var _confirm: ConfirmationDialog

func setup(store: Store, catalog: Catalog) -> void:
	_store = store
	_catalog = catalog

func _button(parent: Container, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 48
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	button.pressed.connect(action)
	return button

func _ready() -> void:
	for edge in ["left", "right", "top", "bottom"]:
		add_theme_constant_override("margin_" + edge, 12)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	add_child(body)
	var top := HBoxContainer.new()
	body.add_child(top)
	_button(top, "뒤로", func(): back_requested.emit())
	var title := Label.new()
	title.text = "장비 관리"
	title.add_theme_font_size_override("font_size", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_wallet = Label.new()
	body.add_child(_wallet)
	_filter = OptionButton.new()
	_filter.add_item("전체 등급")
	for grade in GRADES:
		_filter.add_item(grade)
	_filter.item_selected.connect(func(_index: int): _refresh())
	body.add_child(_filter)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_details = Label.new()
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_details)
	_owners = OptionButton.new()
	_owners.custom_minimum_size.y = 48
	body.add_child(_owners)
	for row in [["장착", "해제", "강화"], ["잠금 전환", "분해", "합성 선택"], ["합성 실행", "선택 초기화"]]:
		var bar := HBoxContainer.new()
		body.add_child(bar)
		for caption in row:
			_buttons[caption] = _button(bar, caption, _act.bind(caption))
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_status)
	_confirm = ConfirmationDialog.new()
	add_child(_confirm)
	_refresh()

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
	_wallet.text = "골드 %d  |  강화 재료 %d  |  장비 %d/500" % [_store.gold(), int(inv.get("materials", 0)), inv.get("items", []).size()]
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for item in inv.get("items", []):
		var tier := Equipment.GRADES.find(item["grade"])
		if _filter.selected > 0 and tier != _filter.selected - 1:
			continue
		var id: String = item["id"]
		var mark := ("▶ " if id == _selected else "") + ("[합성] " if id in _fusion else "")
		var owner := " · 장착" if equipped.has(id) else ""
		var label := "%s%s %s +%d%s%s" % [mark, GRADES[tier], NAMES[item["slot"]], int(item["upgrade"]), owner, " · 잠금" if item["locked"] else ""]
		var button := _button(_list, label, _select.bind(id))
		button.add_theme_color_override("font_color", Color(COLORS[tier]))
	_owners.clear()
	var item := _item()
	var empty := item.is_empty()
	for caption in ["장착", "해제", "강화", "잠금 전환", "분해", "합성 선택"]:
		_buttons[caption].disabled = empty
	_buttons["합성 실행"].disabled = _fusion.size() != 3
	_details.text = "장비를 선택하세요. 합성 선택 %d/3" % _fusion.size()
	if empty:
		return
	var level := int(item["upgrade"])
	var target := level + 1
	var tier := Equipment.GRADES.find(item["grade"])
	var slot: Dictionary = Equipment.SLOTS[item["slot"]]
	_details.text = "%s %s +%d  |  능력치 +%d  |  합성 %d/3" % [GRADES[tier], NAMES[item["slot"]], level, Equipment.base_bonus(item["grade"]) + Equipment.upgrade_bonus(level), _fusion.size()]
	if level < Equipment.MAX_UPGRADE:
		var pity := int(inv.get("pity", {}).get(_selected, 0))
		var chance := 100 if pity + 1 >= Equipment.pity_limit(target) else Equipment.chance(target)
		_details.text += "\n강화: %d G / 재료 %d / 성공 %d%% / 누적 실패 %d" % [_store.facility_upgrade_cost(item["grade"], target), Equipment.material_cost(target), chance, pity]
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
