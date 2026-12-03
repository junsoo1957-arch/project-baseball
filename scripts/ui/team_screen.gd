extends MarginContainer

const Clubhouse = preload("res://scripts/ui/clubhouse_theme.gd")
const Presentation = preload("res://scripts/ui/presentation.gd")

signal back_requested
signal club_changed

const CardView = preload("res://scripts/ui/player_card_view.gd")
const Club = preload("res://scripts/domain/club.gd")
const PlayerCatalog = preload("res://scripts/infrastructure/player_catalog.gd")

const Growth = preload("res://scripts/domain/player_growth.gd")
var _growth: Growth
var _club: Club
var _catalog: PlayerCatalog
var _selected_position: String = ""
var _grade_filter: OptionButton
var _position_filter: OptionButton
var _sort_filter: OptionButton
var _page_label: Label
var _prev_page: Button
var _next_page: Button
var _page := 0
const PAGE_SIZE := 24


func show_club(club: Club, catalog: PlayerCatalog, growth: Growth = null) -> void:
	_growth = growth
	_club = club
	_catalog = catalog
	%ClubName.text = tr(club.club_name)
	_refresh()
	show()


func _ready() -> void:
	Clubhouse.panel(%Spotlight)
	Clubhouse.button(%MoveUp)
	Clubhouse.button(%MoveDown)
	Clubhouse.button(%Back, "Neutral", preload("res://art/r5/icons/back.png"))
	Clubhouse.button(%AutoLineup, "Primary")
	%AutoLineup.pressed.connect(_auto_lineup)
	_setup_card_filters()
	%MoveUp.pressed.connect(_move_order.bind(-1))
	%MoveDown.pressed.connect(_move_order.bind(1))


func _refresh() -> void:
	for list in [%LineupRows, %CardRows]:
		for child in list.get_children():
			list.remove_child(child)
			child.queue_free()

	var order := _club.batting_order()
	for index in order.size():
		_add_starter(order[index], "%d" % (index + 1))
	_add_starter(_club.pitcher_position, "SP")

	var reserves := _club.reserve_ids()
	var ids := _filtered_ids()
	var last_page := maxi(0, ceili(float(ids.size()) / PAGE_SIZE) - 1)
	_page = clampi(_page, 0, last_page)
	_page_label.text = "%d명 · %d / %d" % [ids.size(), _page + 1, last_page + 1]
	_prev_page.disabled = _page == 0
	_next_page.disabled = _page >= last_page
	for id in ids.slice(_page * PAGE_SIZE, (_page + 1) * PAGE_SIZE):
		var marker := tr("Bench") if id in reserves else tr("Starter")
		var card := _club.find_card(id)
		var position: String = _catalog.find_player(card.player_id)["position"]
		var button := _add_button(%CardRows, "%s\n%s · %s · %s" % [_describe(id), position, marker, id.right(6)])
		_decorate(button, id)
		button.pressed.connect(_choose_card.bind(id))

	var display_position := order[0] if _selected_position.is_empty() else _selected_position
	var card := _club.find_card(_club.starter_id(display_position))
	var player := _catalog.find_player(card.player_id)
	var fraction := 0.0 if _growth == null else float(_growth.progress(card.level, card.experience)["fraction"])
	%Spotlight.show_player(player, card.level, card.experience, fraction, "", _skills(card.card_instance_id))

	var index := order.find(_selected_position)
	%MoveUp.disabled = index <= 0
	%MoveDown.disabled = index < 0 or index >= order.size() - 1


func _is_signature(player: Dictionary) -> bool:
	return str(player.get("player_id", "")).begins_with("signature-")


func _make_filter(parent: Container, labels: Array) -> OptionButton:
	var control := OptionButton.new()
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.custom_minimum_size.y = 48
	for label in labels:
		control.add_item(str(label))
	parent.add_child(control)
	control.item_selected.connect(_filter_changed)
	return control


func _setup_card_filters() -> void:
	var parent: Container = %CardRows.get_parent()
	var filters := HBoxContainer.new()
	parent.add_child(filters)
	parent.move_child(filters, %CardRows.get_index())
	_grade_filter = _make_filter(filters, ["전체 등급", "시그니처", "A", "B", "C"])
	_position_filter = _make_filter(filters, ["전체 포지션", "1B", "2B", "3B", "SS", "LF", "CF", "RF", "C", "DH", "SP", "RP"])
	_sort_filter = _make_filter(filters, ["능력치순", "레벨순", "등급순"])
	var pages := HBoxContainer.new()
	parent.add_child(pages)
	parent.move_child(pages, %CardRows.get_index())
	_prev_page = Button.new()
	_prev_page.text = "이전"
	pages.add_child(_prev_page)
	_prev_page.pressed.connect(_change_page.bind(-1))
	_page_label = Label.new()
	_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pages.add_child(_page_label)
	_next_page = Button.new()
	_next_page.text = "다음"
	pages.add_child(_next_page)
	_next_page.pressed.connect(_change_page.bind(1))


func _filter_changed(_index: int) -> void:
	_page = 0
	if _club != null:
		_refresh()


func _change_page(offset: int) -> void:
	_page += offset
	_refresh()


func _filtered_ids() -> Array[String]:
	var ids: Array[String] = []
	var scores: Dictionary = {}
	var grades := {"C": 1, "B": 2, "A": 3}
	for id in _club.card_ids():
		var card := _club.find_card(id)
		var player := _catalog.find_player(card.player_id)
		var signature := _is_signature(player)
		var grade: String = player.get("grade", "C")
		if _grade_filter.selected == 1 and not signature:
			continue
		if _grade_filter.selected >= 2 and (signature or grade != _grade_filter.get_item_text(_grade_filter.selected)):
			continue
		if _position_filter.selected > 0 and player.get("position", "") != _position_filter.get_item_text(_position_filter.selected):
			continue
		ids.append(id)
		match _sort_filter.selected:
			1: scores[id] = float(card.level)
			2: scores[id] = 4.0 if signature else float(grades.get(grade, 0))
			_: scores[id] = _lineup_score(id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		return a < b if scores[a] == scores[b] else scores[a] > scores[b])
	return ids


func _add_starter(position: String, order_label: String) -> void:
	var text := "%s · %s\n%s" % [order_label, position, _describe(_club.starter_id(position))]
	if position == _selected_position:
		text = "▶ " + text
	var button := _add_button(%LineupRows, text)
	if position == _selected_position:
		Clubhouse.button(button, "Primary")
	_decorate(button, _club.starter_id(position))
	button.pressed.connect(_select_position.bind(position))


func _add_button(parent: Container, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 70
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Clubhouse.button(button)
	button.add_theme_font_size_override("font_size", 18)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	parent.add_child(button)
	return button


func _decorate(button: Button, card_id: String) -> void:
	var player := _catalog.find_player(_club.find_card(card_id).player_id)
	button.icon = CardView.portrait(player)
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", 56)
	button.add_theme_color_override("font_color", Color("#ff8edb") if _is_signature(player) else CardView.COLORS[player["grade"]])


func _describe(card_id: String) -> String:
	var player := _catalog.find_player(_club.find_card(card_id).player_id)
	return tr("%s · %s · Lv %d") % [tr(str(player["name"])), "SIG" if _is_signature(player) else player["grade"], _club.find_card(card_id).level]


func _compare(previous: String, current: String) -> String:
	var left := _skills(previous)
	var right := _skills(current)
	var changes := PackedStringArray()
	for key in right:
		changes.append("%s %d→%d" % [tr(str(key).capitalize()), left.get(key, 0), right[key]])
	return "  ·  ".join(changes)


func _skills(card_id: String) -> Dictionary:
	var card := _club.find_card(card_id)
	if card == null:
		return {}
	var player := _catalog.find_player(card.player_id)
	return player["skills"] if _growth == null else _growth.effective_skills(player, card.level, card.card_instance_id, _club.club_id)


func _select_position(position: String) -> void:
	_selected_position = position
	%TeamStatus.text = tr("%s selected. Choose a card below or move the batting order.") % position
	_refresh()


func _choose_card(card_id: String) -> void:
	if _selected_position.is_empty():
		%TeamStatus.text = tr("Select a lineup position first.")
		return
	var previous := _club.starter_id(_selected_position)
	var error := _club.assign_starter(_selected_position, card_id)
	if not error.is_empty():
		%TeamStatus.text = tr(error)
		return
	%TeamStatus.text = tr("%s replaced. %s") % [_selected_position, _compare(previous, card_id)]
	_refresh()
	club_changed.emit()


func _lineup_score(card_id: String) -> float:
	var skills := _skills(card_id)
	var total := 0.0
	for value in skills.values():
		total += float(value)
	return total / maxf(1.0, float(skills.size()))


func _auto_lineup() -> void:
	if _club == null or %AutoLineup.disabled:
		return
	%AutoLineup.disabled = true
	var changed := _club.auto_lineup(_lineup_score)
	if changed < 0:
		%TeamStatus.text = "자동 배치 실패: 선발 구성을 확인하세요."
	elif changed == 0:
		%TeamStatus.text = "이미 능력치 기준 최적 선발입니다."
	else:
		%TeamStatus.text = "자동 배치 완료 · %d명 교체" % changed
		_refresh()
		club_changed.emit()
	%AutoLineup.disabled = false


func _move_order(offset: int) -> void:
	var index := _club.batting_order().find(_selected_position)
	if _club.move_batter(index, index + offset):
		%TeamStatus.text = tr("Batting order updated.")
		_refresh()
		club_changed.emit()


func _on_back_pressed() -> void:
	hide()
	back_requested.emit()


func show_save_status(message: String) -> void:
	%TeamStatus.text += "\n" + Presentation.status(message)
