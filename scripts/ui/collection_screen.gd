extends Control
## Player collection: grade, position and duplicate filters over a paged grid of collectible cards.
## Tapping a card opens the player detail, which can train it or put it in the lineup.

signal back_requested
signal save_status_changed

const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Kit := preload("res://scripts/ui/roster_kit.gd")
const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Tile := preload("res://scripts/ui/player_card_tile.gd")
const Detail := preload("res://scripts/ui/player_detail.gd")
const PAGE_SIZE := 100
const TILE_WIDTH := 160.0
## Grade chips: id, label key. "" means every grade.
const GRADE_CHIPS := [["", "All cards"], ["C", ""], ["B", ""], ["A", ""], ["S", ""], ["SIG", "Signature"]]

var _store: Store
var _catalog: Catalog
var _frequency: Dictionary = {}
var _rows: Array[Dictionary] = []
var _filtered: Array[Dictionary] = []
var _page := 0
var _grade := ""
var _chips: Dictionary = {}
var _detail_layer: Control
var _detail: Detail


func _ready() -> void:
	add_child(Kit.backdrop())
	move_child(get_node("Backdrop"), 0)
	var header := Kit.header(tr("PLAYER COLLECTION"))
	%Layout.add_child(header)
	%Layout.move_child(header, 0)
	_own(header.get_node("Back"))
	%Back.pressed.connect(_back)
	for control in [%Position, %Sort]:
		Kit.style_option(control)
	Kit.style_chip(%Duplicates, Color("#ff8fa6"))
	%Duplicates.text = tr("Duplicates")
	for control in [%Previous, %Next]:
		Kit.style_chip(control)
		control.toggle_mode = false
	%Scroll.resized.connect(_fit_grid)


func setup(store: Store, catalog: Catalog) -> void:
	_store = store
	_catalog = catalog
	var positions := PackedStringArray()
	for player_id in catalog.player_ids():
		var position: String = catalog.find_player(player_id)["position"]
		if position not in positions:
			positions.append(position)
	positions.sort()
	%Position.add_item(tr("All positions"))
	for position in positions:
		%Position.add_item(position)
		%Position.set_item_metadata(%Position.item_count - 1, position)
	for option in [tr("By ability"), tr("By grade"), tr("By level"), tr("By recent"), tr("By name")]:
		%Sort.add_item(option)
	_load_rows()
	_build_grade_chips()
	_filter()


## Card instance shown first on the current page, or "" when nothing matches.
func first_card_id() -> String:
	return %Cards.get_child(0).card_id if %Cards.get_child_count() > 0 else ""


func open_detail(card_id: String) -> void:
	if card_id.is_empty() or _store.club.find_card(card_id) == null:
		return
	close_detail()
	var margins := Kit.overlay(self)
	_detail_layer = margins.get_parent()
	_detail = Detail.new()
	margins.add_child(_detail)
	_detail.setup(_store, _catalog)
	_detail.back_requested.connect(close_detail)
	_detail.lineup_requested.connect(_assign_starter)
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


func _assign_starter(card_id: String) -> void:
	var position := _detail.lineup_position(card_id)
	var previous: String = _store.club.starter_id(position) if not position.is_empty() else ""
	var error: String = _store.club.assign_starter(position, card_id) if not position.is_empty() else "Unknown lineup position."
	if not error.is_empty():
		_detail.set_status(tr(error))
		return
	_store.club_changed()
	var replaced = _store.club.find_card(previous)
	var name_before: String = tr(str(_catalog.find_player(replaced.player_id)["name"])) if replaced != null else "—"
	_detail.show_card(card_id)
	_detail.set_status(tr("Starter %s: %s → %s") % [position, name_before,
		tr(str(_catalog.find_player(_store.club.find_card(card_id).player_id)["name"]))])
	save_status_changed.emit()


func _on_trained(_award: Dictionary) -> void:
	_load_rows()
	_filter_keep_page()
	save_status_changed.emit()


func _load_rows() -> void:
	_rows.clear()
	_frequency.clear()
	var ids := _store.club.card_ids()
	for index in ids.size():
		var card := _store.club.find_card(ids[index])
		var player := _catalog.find_player(card.player_id)
		_frequency[card.player_id] = _frequency.get(card.player_id, 0) + 1
		var skills: Dictionary = player["skills"] if _store.growth == null \
			else _store.growth.effective_skills(player, card.level, card.card_instance_id, _store.club.club_id)
		_rows.append({"card": card, "player": player, "index": index, "grade": Kit.grade_key(player),
			"rank": Kit.grade_rank(player), "ovr": Kit.ovr(skills)})
	var duplicates := 0
	for player_id in _frequency:
		duplicates += _frequency[player_id] - 1
	%Summary.text = tr("%d cards · %d / %d players · %.1f%%") % [
		ids.size(), _frequency.size(), _catalog.player_ids().size(),
		100.0 * _frequency.size() / maxi(_catalog.player_ids().size(), 1)] + "  ·  " + tr("Duplicates %d") % duplicates


func _build_grade_chips() -> void:
	var counts := {"": _rows.size()}
	for row in _rows:
		counts[row["grade"]] = counts.get(row["grade"], 0) + 1
	var group := ButtonGroup.new()
	for entry in GRADE_CHIPS:
		var chip := Button.new()
		chip.name = "Grade" + (entry[0] if not entry[0].is_empty() else "All")
		var caption: String = entry[0] if entry[1].is_empty() else tr(entry[1])
		chip.text = "%s %d" % [caption, counts.get(entry[0], 0)]
		chip.button_group = group
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.custom_minimum_size.x = 0
		var accent: Color = Tokens.GOLD if entry[0].is_empty() else Kit.GRADES[entry[0]]["rim"]
		Kit.style_chip(chip, accent)
		chip.custom_minimum_size.x = 0
		chip.add_theme_font_size_override("font_size", 17)
		chip.button_pressed = entry[0] == _grade
		chip.accessibility_name = "%s · %d" % [caption, counts.get(entry[0], 0)]
		chip.pressed.connect(_choose_grade.bind(entry[0]))
		%GradeChips.add_child(chip)
		_chips[entry[0]] = chip


func _choose_grade(grade: String) -> void:
	_grade = grade
	_filter()


func _filter(_ignored: Variant = null) -> void:
	_apply_filters()
	_page = 0
	_show_page()


func _filter_keep_page() -> void:
	var page := _page
	_apply_filters()
	_page = clampi(page, 0, maxi(0, ceili(float(_filtered.size()) / PAGE_SIZE) - 1))
	_show_page()


func _apply_filters() -> void:
	var position: String = %Position.get_item_metadata(%Position.selected) if %Position.selected > 0 else ""
	_filtered.clear()
	for row in _rows:
		if not _grade.is_empty() and row["grade"] != _grade:
			continue
		if not position.is_empty() and row["player"]["position"] != position:
			continue
		if %Duplicates.button_pressed and _frequency[row["card"].player_id] < 2:
			continue
		_filtered.append(row)
	_filtered.sort_custom(_comes_first)


func _comes_first(a: Dictionary, b: Dictionary) -> bool:
	match %Sort.selected:
		0:
			if a["ovr"] != b["ovr"]:
				return a["ovr"] > b["ovr"]
			if a["rank"] != b["rank"]:
				return a["rank"] > b["rank"]
		1:
			if a["rank"] != b["rank"]:
				return a["rank"] > b["rank"]
			if a["ovr"] != b["ovr"]:
				return a["ovr"] > b["ovr"]
		2:
			if a["card"].level != b["card"].level:
				return a["card"].level > b["card"].level
		4:
			if a["player"]["name"] != b["player"]["name"]:
				return a["player"]["name"] < b["player"]["name"]
	return a["index"] > b["index"]


func _show_page() -> void:
	for child in %Cards.get_children():
		%Cards.remove_child(child)
		child.queue_free()
	var from := _page * PAGE_SIZE
	var end := mini(_filtered.size(), from + PAGE_SIZE)
	for index in range(from, end):
		var row := _filtered[index]
		var card = row["card"]
		var tile := Tile.new()
		tile.show_card(card.card_instance_id, row["player"], card.level, row["ovr"], _frequency[card.player_id])
		tile.pressed.connect(open_detail.bind(card.card_instance_id))
		%Cards.add_child(tile)
	%Page.text = tr("%d–%d of %d") % [from + 1 if end > 0 else 0, end, _filtered.size()]
	%Previous.disabled = _page == 0
	%Next.disabled = end >= _filtered.size()
	%Pages.visible = _filtered.size() > PAGE_SIZE or _page > 0
	%Empty.visible = end <= from
	%Scroll.scroll_vertical = 0
	_fit_grid()


## Column count follows the available width so cards keep a readable size on phones and foldables.
func _fit_grid() -> void:
	var width: float = %Scroll.size.x - 12.0
	if width <= 0.0:
		return
	var gap: float = %Cards.get_theme_constant("h_separation")
	var columns := clampi(floori((width + gap) / (TILE_WIDTH + gap)), 3, 7)
	%Cards.columns = columns
	var tile_width := (width - gap * (columns - 1)) / columns
	for tile in %Cards.get_children():
		tile.custom_minimum_size = Vector2(0, roundf(tile_width * Tile.RATIO))


func _previous() -> void:
	if _page > 0:
		_page -= 1
		_show_page()


func _next() -> void:
	if (_page + 1) * PAGE_SIZE < _filtered.size():
		_page += 1
		_show_page()


func _own(node: Node) -> void:
	node.owner = self
	node.unique_name_in_owner = true


func _back() -> void:
	hide()
	back_requested.emit()
	queue_free()
