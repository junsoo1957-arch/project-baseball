extends Control
## Player growth: pick a card from the strip, read its detail and train it from the fixed dock.
## Training uses ProfileStore.train_card; XP preview reads PlayerGrowth.grant without changing state.

signal back_requested
signal save_status_changed

const Approved = preload("res://scripts/ui/approved_ui.gd")
const Presentation = preload("res://scripts/ui/presentation.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Kit := preload("res://scripts/ui/roster_kit.gd")
const Style := preload("res://scripts/ui/career_style.gd")
const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Tile := preload("res://scripts/ui/player_card_tile.gd")
const Detail := preload("res://scripts/ui/player_detail.gd")
const Report := preload("res://scripts/ui/growth_report.gd")
const Growth := preload("res://scripts/domain/player_growth.gd")
## Saved sessions drawn in the result graph (newest last).
const GRAPH_SESSIONS := 9
const GROWTH_ICON := preload("res://assets/ui/approved/icons/growth.png")
const STRIP_SIZE := 30
const STRIP_TILE := Vector2(126, 172)

var _store: Store
var _catalog: Catalog
## Every owned card: starters in lineup order first, then the rest by overall rating.
var _ids := PackedStringArray()
var _selected := -1
var _training := false
var _strip_page := 0
var _detail: Detail
var _strip_label: Label
var _strip_previous: Button
var _strip_next: Button


func _ready() -> void:
	add_child(Kit.backdrop())
	move_child(get_node("Backdrop"), 0)
	var header := Kit.header(tr("PLAYER GROWTH"))
	%Layout.add_child(header)
	%Layout.move_child(header, 0)
	_own(header.get_node("Back"))
	%Back.pressed.connect(_back)
	var wallet := Kit.gold_chip()
	wallet.name = "WalletChip"
	header.add_child(wallet)
	_own(wallet.find_child("Amount", true, false), "Wallet")
	var heading := Kit.section(tr("Owned cards"), "")
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	%StripHeading.add_child(heading)
	_strip_label = heading.get_node("Hint")
	for entry in [["StripPrevious", "◀", -1], ["StripNext", "▶", 1]]:
		var button := Button.new()
		button.name = entry[0]
		button.text = entry[1]
		button.custom_minimum_size = Vector2(64, 56)
		Kit.style_chip(button)
		button.toggle_mode = false
		button.pressed.connect(_change_strip.bind(entry[2]))
		%StripHeading.add_child(button)
	_strip_previous = %StripHeading.get_node("StripPrevious")
	_strip_next = %StripHeading.get_node("StripNext")
	%Dock.add_theme_stylebox_override("panel", Kit.glass(22, 12))
	Approved.gauge(%Progress)
	%Progress.accessibility_name = tr("XP progress")
	# PB-UI-009: the position competitor and the saved session count, next to the training cost.
	var rival := Kit.label("", 17, Kit.MUTED)
	rival.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	%Dock.get_node("DockRows").add_child(rival)
	_own(rival, "RivalLine")
	var train := Kit.action("", "Active", GROWTH_ICON)
	train.name = "Train"
	%Dock.get_node("DockRows").add_child(train)
	_own(train)
	%Train.pressed.connect(_train)


func setup(store: Store, catalog: Catalog) -> void:
	_store = store
	_catalog = catalog
	_ids = _ordered_ids()
	_detail = Detail.new()
	%BodyMargin.add_child(_detail)
	Kit.cap_width(%BodyMargin, 0)
	_detail.setup(store, catalog, true)
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not _ids.is_empty():
		_selected = 0
	_refresh()


## Selects a card by instance id, paging the strip to it. Returns false for unknown ids.
func select_card(card_id: String) -> bool:
	var index := _ids.find(card_id)
	if index < 0:
		return false
	_strip_page = floori(float(index) / STRIP_SIZE)
	_select(index)
	_refresh_strip()
	return true


func first_card_id() -> String:
	return _ids[0] if not _ids.is_empty() else ""


func _ordered_ids() -> PackedStringArray:
	var club = _store.club
	var starters := PackedStringArray()
	for position in club.batting_order() + PackedStringArray([club.pitcher_position]):
		if not club.starter_id(position).is_empty():
			starters.append(club.starter_id(position))
	var rest: Array = []
	for id in club.card_ids():
		if id not in starters:
			rest.append([id, Kit.ovr(_skills(id)), club.find_card(id).level])
	rest.sort_custom(func(a: Array, b: Array) -> bool:
		if a[1] != b[1]:
			return a[1] > b[1]
		return a[2] > b[2] if a[2] != b[2] else a[0] < b[0])
	var result := starters.duplicate()
	for entry in rest:
		result.append(entry[0])
	return result


func _skills(card_id: String) -> Dictionary:
	var card = _store.club.find_card(card_id)
	var player := _catalog.find_player(card.player_id)
	return _store.growth.effective_skills(player, card.level, card_id, _store.club.club_id)


func _select(index: int) -> void:
	_selected = index
	_status("")
	for tile in %Cards.get_children():
		tile.selected = tile.card_id == _ids[_selected]
	_refresh_details()


func _refresh() -> void:
	_refresh_strip()
	if _selected >= 0:
		_refresh_details()


func _refresh_strip() -> void:
	for child in %Cards.get_children():
		%Cards.remove_child(child)
		child.queue_free()
	var last_page := maxi(0, ceili(float(_ids.size()) / STRIP_SIZE) - 1)
	_strip_page = clampi(_strip_page, 0, last_page)
	var from := _strip_page * STRIP_SIZE
	var end := mini(_ids.size(), from + STRIP_SIZE)
	var starters: PackedStringArray = []
	for position in _store.club.batting_order() + PackedStringArray([_store.club.pitcher_position]):
		starters.append(_store.club.starter_id(position))
	for index in range(from, end):
		var id := _ids[index]
		var card = _store.club.find_card(id)
		var tile := Tile.new()
		tile.show_card(id, _catalog.find_player(card.player_id), card.level, Kit.ovr(_skills(id)), 1,
			tr("Starter") if id in starters else "")
		tile.custom_minimum_size = STRIP_TILE
		tile.size_flags_horizontal = Control.SIZE_FILL
		tile.selected = index == _selected
		tile.pressed.connect(_select.bind(index))
		%Cards.add_child(tile)
	_strip_label.text = tr("%d–%d of %d") % [from + 1 if end > 0 else 0, end, _ids.size()]
	_strip_previous.visible = last_page > 0
	_strip_next.visible = last_page > 0
	_strip_previous.disabled = _strip_page == 0
	_strip_next.disabled = _strip_page >= last_page


func _change_strip(offset: int) -> void:
	_strip_page += offset
	_refresh_strip()
	%Strip.scroll_horizontal = 0


func _refresh_details(before: Dictionary = {}) -> void:
	var id := _ids[_selected]
	var card := _store.club.find_card(id)
	var progress := _store.growth.progress(card.level, card.experience)
	%Progress.value = progress["fraction"] * 100.0
	var maxed := card.level >= _store.growth.max_level
	var level_text := tr("MAX LEVEL") if maxed else (tr("%d XP to next level") % progress["remaining"])
	%Progress.accessibility_description = level_text
	%Details.text = tr("Level %d · %d XP · %s") % [card.level, card.experience, level_text]
	_detail.show_card(id, before)
	var cost := _store.economy.training_cost
	var gain := _store.facility_training_xp(id)
	%Wallet.text = Tokens.grouped(_store.gold())
	%Wallet.get_parent().get_parent().accessibility_name = tr("Balance: %d GOLD") % _store.gold()
	%Cost.text = tr("Training %s GOLD · Owned %s GOLD · +%d XP") % [Tokens.grouped(cost), Tokens.grouped(_store.gold()), gain]
	if not before.is_empty():
		%Compare.text = tr("Before Lv %d · %d XP  →  After Lv %d · %d XP") % [before["level"], before["experience"],
			card.level, card.experience]
	elif maxed:
		%Compare.text = tr("Growth complete")
	else:
		var after: Dictionary = _store.growth.grant(card.level, card.experience, gain)
		%Compare.text = tr("After training: Lv %d · %d XP (+%d)") % [after["level"], after["experience"], after["xp"]]
		if after["level"] > card.level:
			%Compare.text += "  ·  " + tr("LEVEL UP")
			# PB-UI-009: the abilities this level-up would raise, from the same growth formula.
			var player := _catalog.find_player(card.player_id)
			var now := _skills(id)
			var next := _store.growth.effective_skills(player, after["level"], id, _store.club.club_id)
			var gains := _gains(now, next, Growth.SKILLS.get(player["role"], []))
			if not gains.is_empty():
				%Compare.text += "  ·  " + gains
	var rival := _rival(id)
	var line := tr("Saved training sessions: %d") % _store.training_log(id).size()
	if not rival.is_empty():
		var other := _store.club.find_card(rival["id"])
		line = tr("%s %s · OVR %d vs me %d") % [rival["role"], tr(str(_catalog.find_player(other.player_id)["name"])),
			Kit.ovr(_skills(rival["id"])), Kit.ovr(_skills(id))] + "  ·  " + line
	%RivalLine.text = line
	%Train.set_title(tr("TRAIN  (%d GOLD / +%d XP)") % [cost, gain])
	%Train.disabled = _training or maxed or _store.gold() < cost
	if _store.gold() < cost and %Status.text.is_empty():
		_status(tr("Not enough GOLD for training."))


func _train() -> void:
	if %Train.disabled or _training or _selected < 0 or _selected >= _ids.size():
		return
	_training = true
	%Train.disabled = true
	var id := _ids[_selected]
	var before := _detail.snapshot(id)
	if _store.train_card(id):
		var award := _store.last_training
		_status(tr("+%d XP · Saved") % award["xp"])
		if award["level"] > award["old_level"]:
			_status(%Status.text + tr(" · LEVEL UP %d → %d") % [award["old_level"], award["level"]])
		_refresh_strip()
		_refresh_details(before)
		Report.open(self, result_report(id, before, award))
	else:
		_status(Presentation.status(_store.status))
		_refresh_details()
	save_status_changed.emit()
	_release_training.call_deferred()


## Re-enables training one frame later so a double tap trains once; the before/after view stays.
func _release_training() -> void:
	if is_queued_for_deletion():
		return
	_training = false
	var card := _store.club.find_card(_ids[_selected])
	%Train.disabled = card.level >= _store.growth.max_level or _store.gold() < _store.economy.training_cost


## PB-UI-009: growth result of one saved session: before/after abilities, XP, the card's saved training log and
## the same-position competitor. Every number comes from the save or the growth formula.
func result_report(id: String, before: Dictionary, award: Dictionary) -> Dictionary:
	var card := _store.club.find_card(id)
	var player := _catalog.find_player(card.player_id)
	var keys: Array = Growth.SKILLS.get(player["role"], [])
	var after := _skills(id)
	var growth = _store.growth
	var maxed: bool = card.level >= growth.max_level
	var remaining: int = growth.progress(card.level, card.experience)["remaining"]
	var skills := []
	for key in keys:
		skills.append([Kit.skill_name(key), int(before["skills"][key]), int(after[key])])
	var data := {
		"title": tr("Growth result"),
		"name": tr(str(player["name"])),
		"subtitle": tr("Club training · %s · %d GOLD") % [tr(str(player["position"])), _store.economy.training_cost],
		"xp": {"gain": award["xp"], "level_before": award["old_level"], "level": award["level"],
			"max_level": growth.max_level,
			"from": growth.progress(int(before["level"]), int(before["experience"]))["fraction"],
			"to": 1.0 if maxed else growth.progress(card.level, card.experience)["fraction"],
			"caption": tr("MAX LEVEL") if maxed else tr("%d XP to next level") % remaining},
		"skills": skills,
		"ovr": [Kit.ovr(before["skills"]), Kit.ovr(after)],
		"graph": _history(id),
		"facts": {"level": card.level, "level_before": award["old_level"], "max_level": growth.max_level,
			"xp": award["xp"], "remaining": remaining, "gains": _gains(before["skills"], after, keys),
			"skill_delta": _delta(before["skills"], after, keys)},
	}
	var rival := _rival(id)
	if rival.is_empty():
		data["rival"] = {"title": tr("Starting competition"), "note": tr("No other card plays this position yet.")}
	else:
		var theirs := _skills(rival["id"])
		var rows := [["OVR", Kit.ovr(after), Kit.ovr(theirs)]]
		for key in keys:
			rows.append([Kit.skill_name(key), int(after[key]), int(theirs[key])])
		var name := tr(str(_catalog.find_player(_store.club.find_card(rival["id"]).player_id)["name"]))
		data["rival"] = {"title": tr("Starting competition"), "hint": rival["role"], "name": name, "rows": rows}
		data["facts"].merge({"rival": name, "mine": Kit.ovr(after), "theirs": Kit.ovr(theirs)})
	return data


## Saved training sessions of this card as cumulative XP, with the level reached marked on level-ups.
func _history(id: String) -> Dictionary:
	var sessions: Array = _store.training_log(id)
	var shown := sessions.slice(maxi(0, sessions.size() - GRAPH_SESSIONS))
	var first: Dictionary = shown[0] if not shown.is_empty() else {}
	var values := [int(first.get("experience", 0)) - int(first.get("xp", 0))]
	var labels := [tr("Start")]
	var marks := [""]
	for index in shown.size():
		var entry: Dictionary = shown[index]
		values.append(int(entry["experience"]))
		labels.append(tr("#%d") % (sessions.size() - shown.size() + index + 1))
		marks.append("Lv %d" % int(entry["level"]) if int(entry["level"]) > int(entry["level_before"]) else "")
	return {"title": tr("Training record"), "hint": tr("Total XP · %d saved sessions") % sessions.size(),
		"labels": labels, "marks": marks, "series": [{"name": tr("Total XP"), "values": values, "color": Style.ACCENT}]}


## The card this one competes with: the starter at its position, or (for the starter, or a position without a
## lineup slot) the best other card there by overall rating.
func _rival(id: String) -> Dictionary:
	var position := str(_catalog.find_player(_store.club.find_card(id).player_id)["position"])
	var slots: PackedStringArray = _store.club.batting_order()
	slots.append(_store.club.pitcher_position)
	var starter := _store.club.starter_id(position) if position in slots else ""
	if not starter.is_empty() and starter != id:
		return {"id": starter, "role": tr("Starter")}
	var best := ""
	var best_ovr := -1
	for other in _store.club.card_ids():
		if other == id or str(_catalog.find_player(_store.club.find_card(other).player_id)["position"]) != position:
			continue
		var rating := Kit.ovr(_skills(other))
		if rating > best_ovr or (rating == best_ovr and other < best):
			best = other
			best_ovr = rating
	return {} if best.is_empty() else {"id": best, "role": tr("Challenger") if starter == id else tr("Best at position")}


func _gains(before: Dictionary, after: Dictionary, keys: Array) -> String:
	var parts := PackedStringArray()
	for key in keys:
		var delta := int(after.get(key, 0)) - int(before.get(key, 0))
		if delta > 0:
			parts.append("%s +%d" % [Kit.skill_name(key), delta])
	return " · ".join(parts)


func _delta(before: Dictionary, after: Dictionary, keys: Array) -> int:
	var total := 0
	for key in keys:
		total += maxi(0, int(after.get(key, 0)) - int(before.get(key, 0)))
	return total


func _own(node: Node, id := "") -> void:
	if not id.is_empty():
		node.name = id
	node.owner = self
	node.unique_name_in_owner = true


func _back() -> void:
	hide()
	back_requested.emit()
	queue_free()


## Result line under the XP preview; hidden while empty so the dock stays compact.
func _status(text: String) -> void:
	%Status.text = text
	%Status.visible = not text.is_empty()
