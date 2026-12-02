extends MarginContainer

signal back_requested
signal collection_requested
signal save_status_changed

const Pack = preload("res://scripts/services/recruit_pack.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const GRADE_COLORS := {"C": Color("#d4dce5"), "B": Color("#86c6f6"), "A": Color("#ffd37b")}

var _pack := Pack.new()
var _store: Store
var _catalog: Catalog
var _ready_to_draw := false
var _busy := false
var _last_count := 0


func setup(store: Store, catalog: Catalog) -> void:
	_store = store
	_catalog = catalog
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string(Pack.CONFIG))
	_ready_to_draw = _pack.configure(config, catalog)
	if _ready_to_draw and _store.economy != null:
		var odds := _pack.grade_probabilities()
		%Odds.text = "TEST ODDS   C %.1f%%   B %.1f%%   A %.1f%%" % [
			odds["C"] * 100.0, odds["B"] * 100.0, odds["A"] * 100.0]
	else:
		_ready_to_draw = false
		%Status.text = "Invalid pack or economy configuration."
	%OpenOne.pressed.connect(_open.bind(1))
	%OpenFive.pressed.connect(_open.bind(5))
	_last_count = store.last_recruitment.size()
	_render()


func _open(count: int) -> void:
	if _busy or not _ready_to_draw or _store.has_pending_recruitment():
		return
	_busy = true
	_last_count = count
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var id := Crypto.new().generate_random_bytes(16).hex_encode()
	_store.recruit(id, _pack.draw(count, rng))
	_update_after_write()


func _again() -> void:
	if _busy:
		return
	if _store.has_pending_recruitment():
		_busy = true
		_store.save_now()
		if not _store.has_pending_recruitment():
			_last_count = _store.last_recruitment.size()
		_update_after_write()
	elif _last_count > 0:
		_open(_last_count)


func _update_after_write() -> void:
	%Status.text = _store.status
	save_status_changed.emit()
	_render()
	_release.call_deferred()


func _release() -> void:
	if is_queued_for_deletion():
		return
	_busy = false
	_buttons()


func _render() -> void:
	%Owned.text = "GOLD: %d  ·  Owned cards: %d" % [_store.gold(), _store.club.card_ids().size()]
	_buttons()
	for child in %Results.get_children():
		%Results.remove_child(child)
		child.queue_free()
	if _store.has_pending_recruitment():
		%Status.text = _store.status + "\nRetry to save the same draw."
		return
	for item in _store.last_recruitment:
		var player := _catalog.find_player(item["player_id"])
		var panel := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#182632")
		style.border_color = GRADE_COLORS[player["grade"]]
		style.set_border_width_all(2)
		style.set_corner_radius_all(10)
		style.content_margin_left = 16
		style.content_margin_right = 16
		style.content_margin_top = 12
		style.content_margin_bottom = 12
		panel.add_theme_stylebox_override("panel", style)
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 24)
		label.add_theme_color_override("font_color", GRADE_COLORS[player["grade"]])
		var skills := PackedStringArray()
		for skill in player["skills"]:
			skills.append("%s %d" % [skill.capitalize(), player["skills"][skill]])
		label.text = "%s · %s · Grade %s\n%s · Lv 1\n%s" % [
			player["name"], player["position"], player["grade"],
			"DUPLICATE" if item["duplicate"] else "NEW PLAYER", " · ".join(skills),
		]
		panel.add_child(label)
		%Results.add_child(panel)


func _buttons() -> void:
	var pending := _store.has_pending_recruitment()
	var unavailable := _busy or pending or not _ready_to_draw
	var one := _store.economy.recruit_cost(1) if _ready_to_draw else 0
	var five := _store.economy.recruit_cost(5) if _ready_to_draw else 0
	%OpenOne.text = "OPEN 1 PACK\n%d GOLD" % one
	%OpenFive.text = "OPEN 5 PACKS\n%d GOLD" % five
	%OpenOne.disabled = unavailable or _store.gold() < one
	%OpenFive.disabled = unavailable or _store.gold() < five
	%Again.text = "RETRY SAVE" if pending else "OPEN AGAIN"
	var repeat_cost := _store.economy.recruit_cost(_last_count) if _ready_to_draw else 0
	%Again.disabled = _busy or (not pending and (_last_count == 0 or not _ready_to_draw or _store.gold() < repeat_cost))
	if not unavailable and _store.gold() < five and %Status.text.is_empty():
		%Status.text = "Not enough GOLD for %s." % ("a single pack" if _store.gold() < one else "five packs")


func _collection() -> void:
	hide()
	collection_requested.emit()
	queue_free()


func _back() -> void:
	hide()
	back_requested.emit()
	queue_free()
