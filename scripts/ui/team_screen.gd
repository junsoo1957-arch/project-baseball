extends MarginContainer

signal back_requested
signal club_changed

const Club = preload("res://scripts/domain/club.gd")
const PlayerCatalog = preload("res://scripts/infrastructure/player_catalog.gd")

var _club: Club
var _catalog: PlayerCatalog
var _selected_position: String = ""


func show_club(club: Club, catalog: PlayerCatalog) -> void:
	_club = club
	_catalog = catalog
	%ClubName.text = club.club_name
	_refresh()
	show()


func _ready() -> void:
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
	for id in _club.card_ids():
		var marker := "Bench" if id in reserves else "Starter"
		var button := _add_button(%CardRows, "%s · %s · %s" % [_describe(id), marker, id.right(6)])
		button.pressed.connect(_choose_card.bind(id))

	var index := order.find(_selected_position)
	%MoveUp.disabled = index <= 0
	%MoveDown.disabled = index < 0 or index >= order.size() - 1


func _add_starter(position: String, order_label: String) -> void:
	var text := "%s · %s · %s" % [order_label, position, _describe(_club.starter_id(position))]
	if position == _selected_position:
		text = "▶ " + text
	var button := _add_button(%LineupRows, text)
	button.pressed.connect(_select_position.bind(position))


func _add_button(parent: VBoxContainer, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 64
	button.add_theme_font_size_override("font_size", 23)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	parent.add_child(button)
	return button


func _describe(card_id: String) -> String:
	var player := _catalog.find_player(_club.find_card(card_id).player_id)
	return "%s · %s · Grade %s · Lv %d" % [player["name"], player["position"], player["grade"], _club.find_card(card_id).level]


func _select_position(position: String) -> void:
	_selected_position = position
	%TeamStatus.text = "%s selected. Choose a card below or move the batting order." % position
	_refresh()


func _choose_card(card_id: String) -> void:
	if _selected_position.is_empty():
		%TeamStatus.text = "Select a lineup position first."
		return
	var error := _club.assign_starter(_selected_position, card_id)
	if not error.is_empty():
		%TeamStatus.text = error
		return
	%TeamStatus.text = "%s updated." % _selected_position
	_refresh()
	club_changed.emit()


func _move_order(offset: int) -> void:
	var index := _club.batting_order().find(_selected_position)
	if _club.move_batter(index, index + offset):
		%TeamStatus.text = "Batting order updated."
		_refresh()
		club_changed.emit()


func _on_back_pressed() -> void:
	hide()
	back_requested.emit()


func show_save_status(message: String) -> void:
	%TeamStatus.text += "\n" + message
