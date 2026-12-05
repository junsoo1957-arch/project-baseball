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
var _auto_active := false
var _auto_timer: Timer
var _auto_confirm: ConfirmationDialog
var _auto_draw_limit: SpinBox
var _auto_budget_limit: SpinBox
var _auto_target: OptionButton
var _auto_terms: Label
var _auto_count := 0
var _auto_spent := 0
var _auto_grades: Dictionary = {}
var _draw_cap := 0
var _budget_cap := 0
var _stop_tier := ""


func _ready() -> void:
	Clubhouse.panel(%Pack)
	Clubhouse.button(%OpenOne, "Primary")
	Clubhouse.button(%OpenFive, "Secondary")
	Clubhouse.button(%OpenTen, "Primary")
	Clubhouse.button(%Again, "Reward")
	Clubhouse.button(%AutoRecruit, "Reward")
	%AutoRecruit.pressed.connect(_auto_action)
	_auto_timer = Timer.new()
	_auto_timer.one_shot = true
	_auto_timer.wait_time = .28
	add_child(_auto_timer)
	_auto_timer.timeout.connect(_auto_step)
	_setup_auto_dialog()
	resized.connect(func():
		if %Results.get_child_count() == 10:
			%Results.columns = 5 if size.x >= 590 else 3)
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
	if _busy or _auto_active or not _ready_to_draw or _store.has_pending_recruitment() or not _affordable(count):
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
	if _busy or _auto_active:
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
	var ten := _store.last_recruitment.size() == 10
	%Results.columns = 5 if ten and size.x >= 590 else (3 if ten else (1 if featured else 2))
	for item in _store.last_recruitment:
		var player := _catalog.find_player(item["player_id"])
		var card := _store.club.find_card(item["card_instance_id"])
		if ten:
			%Results.add_child(_ten_card(player, item["duplicate"]))
			continue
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


func _ten_card(player: Dictionary, duplicate: bool) -> Control:
	var grade: String = "SIG" if player.has("signature") else player["grade"]
	var tile := PanelContainer.new()
	var accent: Color = CardView.COLORS.get(grade, Color("#ffe197"))
	tile.add_theme_stylebox_override("panel", CardView.card_style(accent))
	tile.custom_minimum_size.y = 173
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var contents := VBoxContainer.new()
	tile.add_child(contents)
	var tag := Label.new()
	tag.text = "%s · %s" % [grade, player["position"]]
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_font_size_override("font_size", 17)
	tag.modulate = accent
	contents.add_child(tag)
	var portrait := TextureRect.new()
	portrait.texture = CardView.portrait(player)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	contents.add_child(portrait)
	var name := Label.new()
	name.text = tr(str(player["name"]))
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.tooltip_text = name.text
	name.add_theme_font_size_override("font_size", 16)
	contents.add_child(name)
	var status := Label.new()
	status.text = tr("DUPLICATE") if duplicate else tr("NEW PLAYER")
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 15)
	contents.add_child(status)
	return tile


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
	var unavailable := _busy or _auto_active or pending or not _ready_to_draw
	%AutoRecruit.disabled = not _auto_active and (unavailable or not _affordable(1))
	%AutoRecruit.text = "자동 영입 중단" if _auto_active else "자동 영입 설정"
	var one := _store.facility_recruit_cost(1) if _ready_to_draw else 0
	var five := _store.facility_recruit_cost(5) if _ready_to_draw else 0
	%OpenOne.text = tr("OPEN 1 PACK\n%d GOLD") % one
	%OpenFive.text = tr("OPEN 5 PACKS\n%d GOLD") % five
	%OpenTen.text = "10연 영입\n%d 골드" % (_store.facility_recruit_cost(10) if _ready_to_draw else 0)
	%OpenTen.disabled = unavailable or not _affordable(10)
	%OpenOne.disabled = unavailable or not _affordable(1)
	%OpenFive.disabled = unavailable or not _affordable(5)
	%Again.text = tr("RETRY SAVE") if pending else tr("OPEN AGAIN")
	%Again.disabled = _busy or _auto_active or (not pending and (not _ready_to_draw or not _affordable(_last_count)))
	if not unavailable and %Status.text.is_empty() and _store.recruitment_slots() < 10:
		%Status.text = "영입 가능한 보관함 슬롯 %d개" % _store.recruitment_slots()
	elif not unavailable and _store.gold() < five and %Status.text.is_empty():
		%Status.text = tr("Not enough GOLD for %s.") % (tr("a single pack") if _store.gold() < one else tr("five packs"))


func _setup_auto_dialog() -> void:
	_auto_confirm = ConfirmationDialog.new()
	_auto_confirm.title = "자동 반복 영입"
	_auto_confirm.ok_button_text = "확인하고 시작"
	_auto_confirm.cancel_button_text = "취소"
	add_child(_auto_confirm)
	var form := VBoxContainer.new()
	form.custom_minimum_size.x = 330
	_auto_confirm.add_child(form)
	_auto_terms = Label.new()
	form.add_child(_auto_terms)
	_auto_draw_limit = _number_option(form, "최대 영입 횟수", 1, 100, 10)
	_auto_budget_limit = _number_option(form, "골드 사용 한도", 1, 1000000000000, 3000)
	var label := Label.new()
	label.text = "획득 시 중단"
	form.add_child(label)
	_auto_target = OptionButton.new()
	for option in ["등급 무관", "A 이상", "시그니처"]:
		_auto_target.add_item(option)
	form.add_child(_auto_target)
	_auto_confirm.confirmed.connect(_start_auto)


func _number_option(form: VBoxContainer, text: String, minimum: int, maximum: int, value: int) -> SpinBox:
	var label := Label.new()
	label.text = text
	form.add_child(label)
	var number := SpinBox.new()
	number.min_value = minimum
	number.max_value = maximum
	number.value = value
	number.select_all_on_focus = true
	form.add_child(number)
	return number


func _auto_action() -> void:
	if _auto_active:
		_stop_auto("사용자가 중단했습니다.")
	elif not _busy and _ready_to_draw and not _store.has_pending_recruitment() and _affordable(1):
		_auto_terms.text = "한 장씩 영입하고 저장합니다.\n1회 %d 골드 · 보유 %d 골드" % [
			_store.facility_recruit_cost(1), _store.gold()]
		_auto_confirm.popup_centered(Vector2i(440, 465))


func _start_auto() -> void:
	if _busy or _auto_active or not _ready_to_draw or _store.has_pending_recruitment() or not _affordable(1):
		return
	_draw_cap = int(_auto_draw_limit.value)
	_budget_cap = int(_auto_budget_limit.value)
	_stop_tier = ["", "A", "SIG"][_auto_target.selected]
	_auto_count = 0
	_auto_spent = 0
	_auto_grades.clear()
	_auto_active = true
	_auto_status("진행 중")
	_buttons()
	_auto_timer.start()


func _auto_step() -> void:
	if not _auto_active:
		return
	if not is_visible_in_tree():
		_stop_auto("화면이 닫혔습니다.")
		return
	var cost := _store.facility_recruit_cost(1)
	if _auto_count >= _draw_cap or _auto_spent + cost > _budget_cap:
		_stop_auto("설정한 횟수 또는 골드 한도에 도달했습니다.")
		return
	if not _affordable(1):
		_stop_auto("골드 또는 보관함 공간이 부족합니다.")
		return
	if _store.has_pending_recruitment() or not _purchase(1):
		_stop_auto("저장에 실패했습니다. 같은 추첨을 다시 저장할 수 있습니다.")
		save_status_changed.emit()
		return
	_last_count = 1
	_auto_count += 1
	_auto_spent += cost
	var counts := _grade_counts(_store.last_recruitment)
	for grade in counts:
		_auto_grades[grade] = int(_auto_grades.get(grade, 0)) + int(counts[grade])
	if not _stop_tier.is_empty() and (counts.has("SIG") or (_stop_tier == "A" and (counts.has("A") or counts.has("S")))):
		_stop_auto("목표 등급을 획득했습니다.")
	else:
		%Owned.text = tr("GOLD: %d  ·  Owned cards: %d") % [_store.gold(), _store.club.card_ids().size()]
		_auto_status("진행 중")
		_auto_timer.start()
	save_status_changed.emit()


func _auto_status(message: String) -> void:
	%AutoSummary.text = "%s\n영입 %d장 · 소비 %d GOLD\n%s" % [message, _auto_count, _auto_spent, _grade_summary(_auto_grades)]
	%AutoSummary.show()


func _stop_auto(message: String) -> void:
	if not _auto_active:
		return
	_auto_timer.stop()
	_auto_active = false
	_auto_status(message)
	_render()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_stop_auto("앱이 백그라운드로 이동했습니다.")


func _collection() -> void:
	_stop_auto("보관함으로 이동했습니다.")
	_skip_reveal()
	hide()
	collection_requested.emit()
	queue_free()


func _back() -> void:
	_stop_auto("영입 화면을 닫았습니다.")
	_skip_reveal()
	hide()
	back_requested.emit()
	queue_free()
