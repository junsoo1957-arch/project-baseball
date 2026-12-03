extends MarginContainer
signal back_requested
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Facilities = preload("res://scripts/domain/club_facilities.gd")
const EFFECTS := {"batting":"훈련 XP", "pitching":"훈련 XP", "scout":"영입 비용", "workshop":"강화 골드", "office":"방치 보상", "stadium":"일반 경기 골드"}
var _store: Store
var _wallet: Label
var _status: Label
var _list: VBoxContainer
var _confirm: ConfirmationDialog
var _key := ""
var _level := 0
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
	var title := Label.new()
	title.text = "구단 시설"
	title.add_theme_font_size_override("font_size", 28)
	body.add_child(title)
	_wallet = Label.new()
	body.add_child(_wallet)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 12)
	scroll.add_child(_list)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_status)
	_confirm = ConfirmationDialog.new()
	_confirm.title = "시설 업그레이드"
	_confirm.get_ok_button().text = "확인"
	_confirm.get_cancel_button().text = "취소"
	_confirm.confirmed.connect(_upgrade)
	add_child(_confirm)
	_refresh()
func _refresh() -> void:
	_wallet.text = "보유 골드: %d" % _store.gold()
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var data := _store.facilities_snapshot()
	for key in Facilities.NAMES:
		var level := int(data[key])
		var panel := PanelContainer.new()
		_list.add_child(panel)
		var row := VBoxContainer.new()
		panel.add_child(row)
		var label := Label.new()
		label.text = "%s  Lv.%d / 20" % [Facilities.NAMES[key], level]
		row.add_child(label)
		var bar := ProgressBar.new()
		bar.max_value = 20
		bar.value = level
		bar.show_percentage = false
		row.add_child(bar)
		var detail := Label.new()
		detail.text = "%s %+d%%" % [EFFECTS[key], Facilities.percent(data, key)]
		row.add_child(detail)
		var button := Button.new()
		button.custom_minimum_size.y = 48
		button.text = "MAX" if level >= 20 else "업그레이드 · %d G" % Facilities.cost(level)
		button.disabled = level >= 20 or _store.gold() < Facilities.cost(level)
		row.add_child(button)
		button.pressed.connect(_ask.bind(key, level))
func _ask(key: String, level: int) -> void:
	_key = key
	_level = level
	_confirm.dialog_text = "%s Lv.%d → Lv.%d (%d G)" % [Facilities.NAMES[key], level, level + 1, Facilities.cost(level)]
	_confirm.popup_centered()
func _upgrade() -> void:
	_status.text = "업그레이드 완료" if _store.upgrade_facility(_key, _level) else _store.status
	_refresh()
