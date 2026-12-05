extends MarginContainer

const Clubhouse = preload("res://scripts/ui/clubhouse_theme.gd")
const Presentation = preload("res://scripts/ui/presentation.gd")

signal back_requested
signal collection_requested
signal save_status_changed

const CardView = preload("res://scripts/ui/player_card_view.gd")
const Pack = preload("res://scripts/services/recruit_pack.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")

var _pack := Pack.new()
var _store: Store
var _catalog: Catalog
var _ready_to_draw := false
var _busy := false
var _reveal: Tween
var _last_count := 0


func _ready() -> void:
	Clubhouse.panel(%Pack)
	Clubhouse.button(%OpenOne, "Primary")
	Clubhouse.button(%OpenFive, "Secondary")
	Clubhouse.button(%OpenTen, "Primary")
	Clubhouse.button(%Again, "Reward")
	Clubhouse.button(%Skip)
	Clubhouse.button(%Collection, "Neutral", preload("res://art/r5/icons/roster.png"))
	Clubhouse.button(%Back, "Neutral", preload("res://art/r5/icons/back.png"))


func setup(store: Store, catalog: Catalog) -> void:
	_store = store
	_catalog = catalog
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string(Pack.CONFIG))
	_ready_to_draw = _pack.configure(config, catalog)
	if _ready_to_draw and _store.economy != null:
		var odds := _pack.grade_probabilities()
		%Odds.text = tr("TEST ODDS   C %.1f%%   B %.1f%%   A %.1f%%") % [
			odds["C"] * 100.0, odds["B"] * 100.0, odds["A"] * 100.0]
		if odds.has("SIGNATURE"):
			%Odds.text += "\n시그니처 %.2f%%" % (float(odds["SIGNATURE"]) * 100.0)
	else:
		_ready_to_draw = false
		%Status.text = tr("Invalid pack or economy configuration.")
	%OpenOne.pressed.connect(_open.bind(1))
	%OpenFive.pressed.connect(_open.bind(5))
	%OpenTen.pressed.connect(_open.bind(10))
	_last_count = store.last_recruitment.size()
	_render()


func _open(count: int) -> void:
	if _busy or not _ready_to_draw or _store.has_pending_recruitment() or not _affordable(count):
		return
	_busy = true
	_last_count = count
	_update_after_write(_purchase(count))


func _purchase(count: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var id := Crypto.new().generate_random_bytes(16).hex_encode()
	return _store.recruit(id, _pack.draw(count, rng))


func _again() -> void:
	if _busy:
		return
	if _store.has_pending_recruitment():
		_busy = true
		var saved := _store.save_now()
		if not _store.has_pending_recruitment():
			_last_count = _store.last_recruitment.size()
		_update_after_write(saved)
	elif _last_count > 0:
		_open(_last_count)


func _update_after_write(saved: bool) -> void:
	%Status.text = Presentation.status(_store.status)
	save_status_changed.emit()
	_render()
	if saved and not _store.last_recruitment.is_empty():
		_start_reveal()
	_release.call_deferred()


func _release() -> void:
	if is_queued_for_deletion() or _reveal != null:
		return
	_busy = false
	_buttons()


func _render() -> void:
	%Owned.text = tr("GOLD: %d  ·  Owned cards: %d") % [_store.gold(), _store.club.card_ids().size()]
	_buttons()
	for child in %Results.get_children():
		%Results.remove_child(child)
		child.queue_free()
	%GradeResults.hide()
	if _store.has_pending_recruitment():
		%Status.text = Presentation.status(_store.status) + "\nRetry to save the same draw."
		return
	if _store.last_recruitment.size() > 1:
		%GradeResults.text = _grade_summary(_grade_counts(_store.last_recruitment))
		%GradeResults.show()
	var featured: bool = _store.last_recruitment.size() == 1
	%Results.columns = 1 if featured else 2
	for item in _store.last_recruitment:
		var player := _catalog.find_player(item["player_id"])
		var card := _store.club.find_card(item["card_instance_id"])
		var tile := CardView.new()
		tile.showcase = true
		%Results.add_child(tile)
		var note := tr("DUPLICATE") if item["duplicate"] else tr("NEW PLAYER")
		if player.has("signature"):
			note = "시그니처 · " + str(player["signature"]["name"]) + " · " + note
		var fraction: float = _store.growth.progress(card.level, card.experience)["fraction"]
		tile.show_player(player, card.level, card.experience, fraction, note)
		if featured:
			tile.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			tile.custom_minimum_size.x = 270


func _start_reveal() -> void:
	Presentation.current().play("pack")
	if not Presentation.current().options["effects"]:
		return
	%Scroll.scroll_vertical = 0
	_reveal = create_tween()
	%Skip.show()
	%PackArt.modulate = Color("#ffe198")
	_reveal.tween_property(%PackArt, "modulate", Color.WHITE, 0.25)
	var special := false
	for index in %Results.get_child_count():
		var card: Control = %Results.get_child(index)
		var item: Dictionary = _store.last_recruitment[index]
		var high: bool = _catalog.find_player(item["player_id"])["grade"] == "A"
		special = special or high
		card.pivot_offset = Vector2(card.size.x * .5, 0)
		card.modulate.a = 0.0
		card.scale.x = 0.025
		_reveal.tween_property(card, "modulate:a", 1.0, 0.13)
		_reveal.parallel().tween_property(card, "scale:x", 1.0, 0.21 if high else 0.12)
		if high:
			_reveal.tween_callback(Presentation.current().play.bind("rare"))
			card.modulate = Color(1, 0.78, 0.42, 0)
			_reveal.tween_property(card, "modulate", Color.WHITE, 0.26)
	_reveal.tween_callback(_end_reveal)
	if special:
		Presentation.current().vibrate(31)


func _end_reveal() -> void:
	%Skip.hide()
	%PackArt.modulate = Color.WHITE
	for card in %Results.get_children():
		card.modulate = Color.WHITE
		card.scale = Vector2.ONE
	_reveal = null
	_busy = false
	_buttons()


func _skip_reveal() -> void:
	if _reveal != null:
		_reveal.kill()
		_end_reveal()



func _affordable(count: int) -> bool:
	return count > 0 and _store.recruitment_slots() >= count and _store.gold() >= _store.facility_recruit_cost(count)


func _grade_counts(items: Array) -> Dictionary:
	var counts: Dictionary = {}
	for item in items:
		var player := _catalog.find_player(item["player_id"])
		var grade: String = "SIG" if player.has("signature") else player["grade"]
		counts[grade] = int(counts.get(grade, 0)) + 1
	return counts


func _grade_summary(counts: Dictionary) -> String:
	var parts := PackedStringArray()
	for grade in ["C", "B", "A", "S", "SIG"]:
		parts.append("%s %d" % [grade, counts.get(grade, 0)])
	return " · ".join(parts)


func _buttons() -> void:
	var pending := _store.has_pending_recruitment()
	var unavailable := _busy or pending or not _ready_to_draw
	var one := _store.facility_recruit_cost(1) if _ready_to_draw else 0
	var five := _store.facility_recruit_cost(5) if _ready_to_draw else 0
	%OpenOne.text = tr("OPEN 1 PACK\n%d GOLD") % one
	%OpenFive.text = tr("OPEN 5 PACKS\n%d GOLD") % five
	%OpenTen.text = "10연 영입\n%d GOLD" % (_store.facility_recruit_cost(10) if _ready_to_draw else 0)
	%OpenTen.disabled = unavailable or not _affordable(10)
	%OpenOne.disabled = unavailable or not _affordable(1)
	%OpenFive.disabled = unavailable or not _affordable(5)
	%Again.text = tr("RETRY SAVE") if pending else tr("OPEN AGAIN")
	%Again.disabled = _busy or (not pending and (not _ready_to_draw or not _affordable(_last_count)))
	if not unavailable and %Status.text.is_empty() and _store.recruitment_slots() < 10:
		%Status.text = "영입 가능한 보관함 슬롯 %d개" % _store.recruitment_slots()
	elif not unavailable and _store.gold() < five and %Status.text.is_empty():
		%Status.text = tr("Not enough GOLD for %s.") % (tr("a single pack") if _store.gold() < one else tr("five packs"))


func _collection() -> void:
	_skip_reveal()
	hide()
	collection_requested.emit()
	queue_free()


func _back() -> void:
	_skip_reveal()
	hide()
	back_requested.emit()
	queue_free()
