extends MarginContainer

signal back_requested

const CardView = preload("res://scripts/ui/player_card_view.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const PAGE_SIZE := 100
const GRADES := ["C", "B", "A"]

var _store: Store
var _catalog: Catalog
var _frequency: Dictionary = {}
var _rows: Array[Dictionary] = []
var _filtered: Array[Dictionary] = []
var _page := 0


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
	for option in [tr("Recent"), tr("Grade"), tr("Level"), tr("Name")]:
		%Sort.add_item(option)
	var ids := store.club.card_ids()
	for index in ids.size():
		var card := store.club.find_card(ids[index])
		var player := catalog.find_player(card.player_id)
		_frequency[card.player_id] = _frequency.get(card.player_id, 0) + 1
		_rows.append({"card": card, "player": player, "index": index})
	%Summary.text = tr("%d cards · %d / %d players · %.1f%%") % [
		ids.size(), _frequency.size(), catalog.player_ids().size(),
		100.0 * _frequency.size() / maxi(catalog.player_ids().size(), 1)]
	_filter()


func _filter(_ignored: Variant = null) -> void:
	var position: String = %Position.get_item_metadata(%Position.selected) if %Position.selected > 0 else ""
	_filtered.clear()
	for row in _rows:
		if %Position.selected > 0 and row["player"]["position"] != position:
			continue
		if %Duplicates.button_pressed and _frequency[row["card"].player_id] < 2:
			continue
		_filtered.append(row)
	_filtered.sort_custom(_comes_first)
	_page = 0
	_show_page()


func _comes_first(a: Dictionary, b: Dictionary) -> bool:
	match %Sort.selected:
		1:
			var left := GRADES.find(a["player"]["grade"])
			var right := GRADES.find(b["player"]["grade"])
			if left != right:
				return left > right
		2:
			if a["card"].level != b["card"].level:
				return a["card"].level > b["card"].level
		3:
			if a["player"]["name"] != b["player"]["name"]:
				return a["player"]["name"] < b["player"]["name"]
	return a["index"] > b["index"]


func _show_page() -> void:
	%Cards.clear()
	var from := _page * PAGE_SIZE
	var end := mini(_filtered.size(), from + PAGE_SIZE)
	for index in range(from, end):
		var row := _filtered[index]
		var card = row["card"]
		var player: Dictionary = row["player"]
		%Cards.add_item(tr("%s · %s · %s · Lv %d · %d XP · %s") % [
			tr(str(player["name"])), player["position"], player["grade"], card.level, card.experience,
			card.card_instance_id.right(6)], CardView.portrait(player))
		var list_index := index - from
		%Cards.set_item_custom_fg_color(list_index, CardView.COLORS[player["grade"]])
	%Page.text = tr("%d–%d of %d") % [from + 1 if end > 0 else 0, end, _filtered.size()]
	%Previous.disabled = _page == 0
	%Next.disabled = end >= _filtered.size()
	%Details.text = tr("No matching cards.")
	%Highlight.hide()
	if end > from:
		%Cards.select(0)
		_select(0)


func _select(index: int) -> void:
	var row := _filtered[_page * PAGE_SIZE + index]
	var card = row["card"]
	var player: Dictionary = row["player"]
	var base: Dictionary = player["skills"]
	var effective := _store.growth.effective_skills(player, card.level) if _store.growth != null else base
	var lines := PackedStringArray([tr("%s · %s · Grade %s · Lv %d · %d XP") % [
		tr(str(player["name"])), player["position"], player["grade"], card.level, card.experience], "ID: " + card.card_instance_id])
	for skill in base:
		lines.append("%s   %d → %d" % [tr(skill.capitalize()), base[skill], effective[skill]])
	if _frequency[card.player_id] > 1:
		lines.append(tr("Duplicate copies: %d") % _frequency[card.player_id])
	%Details.text = "\n".join(lines)
	var fraction: float = _store.growth.progress(card.level, card.experience)["fraction"] if _store.growth != null else 0.0
	%Highlight.show_player(player, card.level, card.experience, fraction, "", effective)
	%Highlight.show()


func _previous() -> void:
	if _page > 0:
		_page -= 1
		_show_page()


func _next() -> void:
	if (_page + 1) * PAGE_SIZE < _filtered.size():
		_page += 1
		_show_page()


func _back() -> void:
	hide()
	back_requested.emit()
	queue_free()
