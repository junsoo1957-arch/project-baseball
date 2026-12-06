extends Control
## Squad: the ten starters (batting order and starting pitcher) above a filtered bench grid.
## Lineup rules stay in Club; this screen only selects slots and cards and reports the result.

signal back_requested
signal club_changed

const Presentation = preload("res://scripts/ui/presentation.gd")
const Club = preload("res://scripts/domain/club.gd")
const PlayerCatalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Growth = preload("res://scripts/domain/player_growth.gd")
const Kit := preload("res://scripts/ui/roster_kit.gd")
const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Tile := preload("res://scripts/ui/player_card_tile.gd")
const Detail := preload("res://scripts/ui/player_detail.gd")
const AUTO_ICON := preload("res://assets/ui/approved/icons/auto.png")
const PAGE_SIZE := 24
const BENCH_TILE := 150.0
const STARTER_TILE_MAX := 168.0

var _growth: Growth
var _club: Club
var _catalog: PlayerCatalog
var _store
var _selected_position: String = ""
var _grade_filter: OptionButton
var _position_filter: OptionButton
var _sort_filter: OptionButton
var _page_label: Label
var _prev_page: Button
var _next_page: Button
var _bench_heading: HBoxContainer
var _page := 0
var _detail_layer: Control
var _detail: Detail


## store is optional: without it the screen still edits the lineup but cannot open the trainable detail.
func show_club(club: Club, catalog: PlayerCatalog, growth: Growth = null, store = null) -> void:
	_growth = growth
	_club = club
	_catalog = catalog
	_store = store
	close_detail()
	%ClubName.text = tr(club.club_name)
	%Inspect.disabled = _selected_position.is_empty() or _store == null
	_refresh()
	show()


func _ready() -> void:
	add_child(Kit.backdrop())
	move_child(get_node("Backdrop"), 0)
	var header := Kit.header(tr("Squad"))
	%Layout.add_child(header)
	%Layout.move_child(header, 0)
	_own(header.get_node("Back"))
	%Back.pressed.connect(_on_back_pressed)
	%Power.add_theme_color_override("font_color", Tokens.MUTED)
	%Dock.add_theme_stylebox_override("panel", Kit.glass(22, 10))
	var sections: VBoxContainer = %Sections
	var lineup_heading := Kit.section(tr("Starting lineup"), tr("Tap a slot, then a bench card"))
	sections.add_child(lineup_heading)
	sections.move_child(lineup_heading, 0)
	_bench_heading = Kit.section(tr("Bench"), "")
	sections.add_child(_bench_heading)
	sections.move_child(_bench_heading, %BenchFilters.get_index())
	_setup_card_filters()
	for entry in [["MoveUp", tr("Order ▲"), "Menu", null], ["MoveDown", tr("Order ▼"), "Menu", null],
			["Inspect", tr("Player info"), "Menu", null], ["AutoLineup", tr("Auto lineup"), "Active", AUTO_ICON]]:
		var button := Kit.action(entry[1], entry[2], entry[3])
		button.name = entry[0]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		%Buttons.add_child(button)
		_own(button)
	%MoveUp.accessibility_name = tr("MOVE UP")
	%MoveDown.accessibility_name = tr("MOVE DOWN")
	%AutoLineup.pressed.connect(_auto_lineup)
	%MoveUp.pressed.connect(_move_order.bind(-1))
	%MoveDown.pressed.connect(_move_order.bind(1))
	%Inspect.pressed.connect(_inspect_selected)
	resized.connect(_fit_grids)


func _refresh() -> void:
	for list in [%LineupRows, %CardRows]:
		for child in list.get_children():
			list.remove_child(child)
			child.queue_free()

	var order := _club.batting_order()
	for index in order.size():
		_add_starter(order[index], "%d" % (index + 1), tr("Order %d") % (index + 1))
	_add_starter(_club.pitcher_position, "SP", tr("Starting pitcher"))

	var ids := _filtered_ids()
	var last_page := maxi(0, ceili(float(ids.size()) / PAGE_SIZE) - 1)
	_page = clampi(_page, 0, last_page)
	_page_label.text = "%d명 · %d / %d" % [ids.size(), _page + 1, last_page + 1]
	_prev_page.disabled = _page == 0
	_next_page.disabled = _page >= last_page
	%BenchPages.visible = last_page > 0
	%BenchEmpty.visible = ids.is_empty()
	_bench_heading.get_node("Hint").text = tr("%d reserves") % _club.reserve_ids().size()
	for id in ids.slice(_page * PAGE_SIZE, (_page + 1) * PAGE_SIZE):
		var tile := _tile(id, "")
		if not _selected_position.is_empty():
			tile.dimmed = _position_of(id) != _selected_position
		tile.pressed.connect(_on_bench_pressed.bind(id))
		%CardRows.add_child(tile)

	var index := order.find(_selected_position)
	%MoveUp.disabled = index <= 0
	%MoveDown.disabled = index < 0 or index >= order.size() - 1
	%Inspect.disabled = _selected_position.is_empty() or _store == null
	%Power.text = tr("Lineup power %s") % _lineup_power()
	_fit_grids()


func _is_signature(player: Dictionary) -> bool:
	return str(player.get("player_id", "")).begins_with("signature-")


func _make_filter(parent: Container, labels: Array) -> OptionButton:
	var control := OptionButton.new()
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for label in labels:
		control.add_item(str(label))
	Kit.style_option(control)
	parent.add_child(control)
	control.item_selected.connect(_filter_changed)
	return control


func _setup_card_filters() -> void:
	var filters: HBoxContainer = %BenchFilters
	_grade_filter = _make_filter(filters, ["전체 등급", "시그니처", "S", "A", "B", "C"])
	_position_filter = _make_filter(filters, ["전체 포지션", "1B", "2B", "3B", "SS", "LF", "CF", "RF", "C", "DH", "SP", "RP"])
	_sort_filter = _make_filter(filters, ["능력치순", "레벨순", "등급순"])
	var pages: HBoxContainer = %BenchPages
	_prev_page = Button.new()
	_prev_page.text = "이전"
	_prev_page.custom_minimum_size.x = 120
	Kit.style_chip(_prev_page)
	_prev_page.toggle_mode = false
	pages.add_child(_prev_page)
	_prev_page.pressed.connect(_change_page.bind(-1))
	_page_label = Kit.label("", 19, Tokens.MUTED)
	_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pages.add_child(_page_label)
	_next_page = Button.new()
	_next_page.text = "다음"
	_next_page.custom_minimum_size.x = 120
	Kit.style_chip(_next_page)
	_next_page.toggle_mode = false
	pages.add_child(_next_page)
	_next_page.pressed.connect(_change_page.bind(1))


func _filter_changed(_index: int) -> void:
	_page = 0
	if _club != null:
		_refresh()


func _change_page(offset: int) -> void:
	_page += offset
	_refresh()


## Bench cards only. With a slot selected, cards that can fill it come first.
func _filtered_ids() -> Array[String]:
	var ids: Array[String] = []
	var scores: Dictionary = {}
	var fits: Dictionary = {}
	var grades := {"C": 1, "B": 2, "A": 3, "S": 4}
	for id in _club.reserve_ids():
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
		fits[id] = player.get("position", "") == _selected_position
		match _sort_filter.selected:
			1: scores[id] = float(card.level)
			2: scores[id] = 5.0 if signature else float(grades.get(grade, 0))
			_: scores[id] = _lineup_score(id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		if fits[a] != fits[b]:
			return fits[a]
		return a < b if scores[a] == scores[b] else scores[a] > scores[b])
	return ids


func _add_starter(position: String, order_label: String, caption: String) -> void:
	var id := _club.starter_id(position)
	var tile := _tile(id, caption)
	var spoken := "%s · %s · %s" % [order_label, position, tile.accessibility_name]
	tile.accessibility_name = ("▶ " + spoken) if position == _selected_position else spoken
	tile.selected = position == _selected_position
	tile.pressed.connect(_on_slot_pressed.bind(position))
	%LineupRows.add_child(tile)


func _tile(card_id: String, caption: String) -> Tile:
	var card := _club.find_card(card_id)
	var player := _catalog.find_player(card.player_id)
	var tile := Tile.new()
	tile.show_card(card_id, player, card.level, Kit.ovr(_skills(card_id)), 1, caption)
	if not caption.is_empty():
		tile.accessibility_name = tile.accessibility_name.trim_prefix(caption + " · ")
	return tile


func _position_of(card_id: String) -> String:
	return str(_catalog.find_player(_club.find_card(card_id).player_id).get("position", ""))


## Starters stay in two rows of five (capped size, centred); the bench takes as many readable columns as fit.
func _fit_grids() -> void:
	# Screen width, not the scroll width: explicit tile widths must never feed back into their container.
	var width: float = size.x - 2.0 * Tokens.EDGE - 12.0 - 14.0
	if width <= 0.0:
		return
	var gap: float = %LineupRows.get_theme_constant("h_separation")
	var starter_width := floorf(minf((width - gap * 4) / 5, STARTER_TILE_MAX))
	for tile in %LineupRows.get_children():
		tile.custom_minimum_size = Vector2(starter_width, roundf(starter_width * Tile.RATIO))
	gap = %CardRows.get_theme_constant("h_separation")
	var bench_columns := clampi(floori((width + gap) / (BENCH_TILE + gap)), 3, 7)
	%CardRows.columns = bench_columns
	var bench_width := (width - gap * (bench_columns - 1)) / bench_columns
	for tile in %CardRows.get_children():
		tile.custom_minimum_size = Vector2(0, roundf(bench_width * Tile.RATIO))


func _lineup_power() -> String:
	var total := 0.0
	var count := 0
	for position in _club.batting_order() + PackedStringArray([_club.pitcher_position]):
		var skills := _skills(_club.starter_id(position))
		for skill in skills:
			total += float(skills[skill])
			count += 1
	return "%.1f" % (total / maxi(1, count))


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


func _on_slot_pressed(position: String) -> void:
	if position == _selected_position and _store != null:
		open_detail(_club.starter_id(position))
		return
	_select_position(position)


func _on_bench_pressed(card_id: String) -> void:
	if _selected_position.is_empty() and _store != null:
		open_detail(card_id)
		return
	_choose_card(card_id)


func _select_position(position: String) -> void:
	_selected_position = position
	_page = 0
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


func _inspect_selected() -> void:
	if not _selected_position.is_empty() and _store != null:
		open_detail(_club.starter_id(_selected_position))


func open_detail(card_id: String) -> void:
	if _store == null or _club.find_card(card_id) == null:
		return
	close_detail()
	var margins := Kit.overlay(self)
	_detail_layer = margins.get_parent()
	_detail = Detail.new()
	margins.add_child(_detail)
	_detail.setup(_store, _catalog)
	_detail.back_requested.connect(close_detail)
	_detail.lineup_requested.connect(_assign_from_detail)
	_detail.trained.connect(_on_trained)
	_detail.show_card(card_id)
	%Margins.hide()


func close_detail() -> void:
	if is_instance_valid(_detail_layer):
		remove_child(_detail_layer)
		_detail_layer.queue_free()
	_detail_layer = null
	_detail = null
	%Margins.show()


## Card instance of the first starter, used by capture and UI tests.
func first_card_id() -> String:
	return _club.starter_id(_club.batting_order()[0]) if _club != null else ""


func _assign_from_detail(card_id: String) -> void:
	_selected_position = _detail.lineup_position(card_id)
	_choose_card(card_id)
	_detail.show_card(card_id)
	_detail.set_status(%TeamStatus.text)


func _on_trained(_award: Dictionary) -> void:
	_refresh()
	club_changed.emit()


func _own(node: Node) -> void:
	node.owner = self
	node.unique_name_in_owner = true


func _on_back_pressed() -> void:
	close_detail()
	hide()
	back_requested.emit()


func show_save_status(message: String) -> void:
	%TeamStatus.text += "\n" + Presentation.status(message)
