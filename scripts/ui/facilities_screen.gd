extends MarginContainer
## Club facilities (PB-UI-008 layout): one card per facility with its icon, level bar, current and next effect
## and the upgrade cost on the button. Rules and costs stay in club_facilities.gd and the profile store.
signal back_requested
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Facilities = preload("res://scripts/domain/club_facilities.gd")
const Kit = preload("res://scripts/ui/roster_kit.gd")
const Style = preload("res://scripts/ui/career_style.gd")
const Tokens = preload("res://scripts/ui/lobby_tokens.gd")
const EFFECTS := {"batting":"훈련 XP", "pitching":"훈련 XP", "scout":"영입 비용", "workshop":"강화 골드", "office":"방치 보상", "stadium":"일반 경기 골드"}
const ICONS := {
	"batting": preload("res://art/r5/icons/practice.png"),
	"pitching": preload("res://assets/ui/approved/icons/direct.png"),
	"scout": preload("res://assets/ui/approved/icons/recruit.png"),
	"workshop": preload("res://assets/ui/approved/icons/equipment.png"),
	"office": preload("res://assets/ui/approved/icons/management.png"),
	"stadium": preload("res://assets/ui/approved/icons/home.png"),
}
var _store: Store
var _wallet: Label
var _summary: Label
var _status: Label
var _list: GridContainer
var _confirm: ConfirmationDialog
var _key := ""
var _level := 0


func setup(store: Store) -> void:
	_store = store


func _ready() -> void:
	var page := Kit.page(self, "구단 시설", true)
	_wallet = page["gold"]
	page["back"].pressed.connect(func(): back_requested.emit())
	var body: VBoxContainer = page["body"]
	var overview := Kit.panel(18)
	body.add_child(overview)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	overview.add_child(row)
	row.add_child(Kit.disc(ICONS["stadium"], 64))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 2)
	row.add_child(words)
	_summary = Kit.label("", 24, Color.WHITE, true)
	words.add_child(_summary)
	var hint := Kit.label("시설 레벨이 오르면 효과가 바로 적용됩니다.", 18, Kit.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(hint)
	_list = Kit.columns(Kit.scroll(body))
	_status = Kit.label("", 19, Kit.MUTED)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_status)
	_confirm = ConfirmationDialog.new()
	_confirm.title = "시설 업그레이드"
	_confirm.get_ok_button().text = "업그레이드"
	_confirm.get_cancel_button().text = "취소"
	_confirm.confirmed.connect(_upgrade)
	Kit.style_dialog(_confirm)
	add_child(_confirm)
	_refresh()


func _refresh() -> void:
	_wallet.text = Tokens.grouped(_store.gold())
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var data := _store.facilities_snapshot()
	var total := 0
	for key in Facilities.NAMES:
		total += int(data[key])
		_list.add_child(_card(key, int(data[key]), data))
	_summary.text = "시설 총 레벨 %d / %d" % [total, Facilities.MAX_LEVEL * Facilities.NAMES.size()]


func _card(key: String, level: int, data: Dictionary) -> Control:
	var panel := Kit.panel(18)
	panel.name = "Facility_" + key
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	column.add_child(top)
	top.add_child(Kit.disc(ICONS[key], 60))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 6)
	top.add_child(words)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	words.add_child(line)
	var name := Kit.label(Facilities.NAMES[key], 24, Color.WHITE, true)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name)
	var maxed := level >= Facilities.MAX_LEVEL
	line.add_child(Kit.tag("MAX" if maxed else "Lv.%d" % level, Style.ACCENT if not maxed else Style.GOOD))
	var progress := HBoxContainer.new()
	progress.add_theme_constant_override("separation", 10)
	words.add_child(progress)
	progress.add_child(Kit.meter(float(level) / Facilities.MAX_LEVEL, Style.GOOD if maxed else Style.ACCENT))
	progress.add_child(Kit.label("%d / %d" % [level, Facilities.MAX_LEVEL], 17, Kit.MUTED))
	var effect := HBoxContainer.new()
	effect.add_theme_constant_override("separation", 8)
	column.add_child(effect)
	var now := Facilities.percent(data, key)
	effect.add_child(Kit.label(EFFECTS[key], 19, Kit.MUTED))
	var value := Kit.label("%+d%%" % now, 21, Color.WHITE, true)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	effect.add_child(value)
	if not maxed:
		var next := data.duplicate()
		next[key] = level + 1
		effect.add_child(Kit.label("다음 Lv  %+d%%" % Facilities.percent(next, key), 19, Color("#8fd6b2"), true))
	var cost := Facilities.cost(level)
	var button := Kit.paint(Button.new(), "Active" if not maxed and _store.gold() >= cost else "Menu", 60)
	button.name = "Upgrade"
	if maxed:
		button.text = "최고 레벨 달성"
	elif _store.gold() < cost:
		button.text = "골드 부족 · %s G" % Tokens.grouped(cost)
	else:
		button.text = "업그레이드 · %s G" % Tokens.grouped(cost)
	button.disabled = maxed or _store.gold() < cost
	button.pressed.connect(_ask.bind(key, level))
	column.add_child(button)
	return panel


func _ask(key: String, level: int) -> void:
	_key = key
	_level = level
	_confirm.dialog_text = "%s Lv.%d → Lv.%d\n%s G를 사용합니다." % [Facilities.NAMES[key], level, level + 1,
		Tokens.grouped(Facilities.cost(level))]
	_confirm.popup_centered()


func _upgrade() -> void:
	_status.text = "업그레이드 완료" if _store.upgrade_facility(_key, _level) else _store.status
	_refresh()
