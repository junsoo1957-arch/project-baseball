extends Control
## Player recruitment: pack products, pack opening, result grid and automatic recruitment.
## Draws, prices, odds and saving stay in RecruitPack and ProfileStore; every purchase is saved before
## anything is revealed, so skipping or closing the reveal never changes cards or GOLD.

signal back_requested
signal collection_requested
signal save_status_changed

const Presentation = preload("res://scripts/ui/presentation.gd")
const Pack = preload("res://scripts/services/recruit_pack.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Kit := preload("res://scripts/ui/roster_kit.gd")
const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Art := preload("res://scripts/ui/recruit_art.gd")
const ResultCard := preload("res://scripts/ui/recruit_card.gd")
const ROSTER_ICON := preload("res://art/r5/icons/roster.png")
const BACK_ICON := preload("res://art/r5/icons/back.png")
const AUTO_ICON := preload("res://assets/ui/approved/icons/auto.png")
const GRADE_NAMES := {"C": "C", "B": "B", "A": "A", "S": "S", "SIG": "시그니처"}
const STOP_TARGETS := ["등급 무관", "A 이상", "시그니처"]
## Seconds a high-grade card glows face down before it turns.
const HOLD := {"A": 0.28, "S": 0.45, "SIG": 0.0}

## Overlay that collects the automatic recruitment conditions; confirmed starts the run.
class Sheet extends Control:
	signal confirmed

## Opening reveals keep one fast-reveal choice for the whole session.
static var quick_reveal := false

var _pack := Pack.new()
var _store: Store
var _catalog: Catalog
var _ready_to_draw := false
var _busy := false
var _reveal: Tween
var _last_count := 0
var _auto_active := false
var _auto_timer: Timer
var _auto_confirm: Sheet
var _auto_draw_limit: Art.Stepper
var _auto_budget_limit: Art.Stepper
var _auto_target: Art.Choice
var _auto_terms: Label
var _auto_count := 0
var _auto_spent := 0
var _auto_grades: Dictionary = {}
var _auto_items: Array = []
var _draw_cap := 0
var _budget_cap := 0
var _stop_tier := ""
var _products: Dictionary = {}
var _free_buttons: Dictionary = {}
var _wallet: Label
var _signature_layer: Control
var _effects: Control
var _margin_boxes: Array[MarginContainer] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(Kit.backdrop())
	_build_main()
	_build_results()
	_build_opening()
	_build_odds()
	_build_auto_progress()
	_build_auto_setup()
	_build_skip()
	_auto_timer = Timer.new()
	_auto_timer.one_shot = true
	_auto_timer.wait_time = .28
	add_child(_auto_timer)
	_auto_timer.timeout.connect(_auto_step)
	var free_refresh := Timer.new()
	free_refresh.wait_time = 1.0
	free_refresh.autostart = true
	add_child(free_refresh)
	free_refresh.timeout.connect(_refresh_free_buttons)
	resized.connect(_layout)
	resized.connect(_fit_results)
	%MainScroll.resized.connect(_layout)
	_layout()


func setup(store: Store, catalog: Catalog) -> void:
	_store = store
	_catalog = catalog
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string(Pack.CONFIG))
	_ready_to_draw = _pack.configure(config, catalog)
	if _ready_to_draw and _store.economy != null:
		_show_odds(_pack.grade_probabilities())
	else:
		_ready_to_draw = false
		%Status.text = tr("Invalid pack or economy configuration.")
	for count in _products:
		_products[count].pressed.connect(_open.bind(count))
	_last_count = store.last_recruitment.size()
	_render()
	if _store.has_pending_recruitment():
		_show_results()


# --- Purchases -----------------------------------------------------------------------------------------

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


func _claim_free(kind: String) -> void:
	if _busy or _auto_active or _store.free_recruitment_offer(kind).get("status") != "available":
		return
	_busy = true
	var saved := _store.claim_free_recruitment(kind)
	if saved:
		_last_count = _store.last_recruitment.size()
	_update_after_write(saved)


func _again() -> void:
	if _busy or _auto_active:
		return
	if _store.has_pending_recruitment():
		_busy = true
		var saved := _store.save_now()
		if not _store.has_pending_recruitment():
			_last_count = _store.last_recruitment.size()
		_update_after_write(saved)
	elif _last_count > 0 and not _store.last_recruitment_is_free():
		_open(_last_count)


func _update_after_write(saved: bool) -> void:
	%Status.text = Presentation.status(_store.status)
	save_status_changed.emit()
	_render()
	_show_results()
	if saved and not _store.last_recruitment.is_empty():
		_start_reveal()
	_release.call_deferred()


func _release() -> void:
	if is_queued_for_deletion() or _reveal != null:
		return
	_busy = false
	_buttons()


func _affordable(count: int) -> bool:
	return count > 0 and _store.recruitment_slots() >= count and _store.gold() >= _store.facility_recruit_cost(count)


# --- Main view -----------------------------------------------------------------------------------------

func _build_main() -> void:
	var margins := _margins(self, "Margins")
	var layout := _vbox(margins, "Layout", 10)
	var header := Kit.header("선수 영입")
	layout.add_child(header)
	_own(header.get_node("Back"))
	%Back.pressed.connect(_back)
	var chip := Kit.gold_chip()
	chip.name = "WalletChip"
	header.add_child(chip)
	_wallet = chip.find_child("Amount", true, false)
	_own(_wallet, "Wallet")

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_add(layout, scroll, "MainScroll")
	var body := _vbox(scroll, "MainBody", 10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var free_row := HBoxContainer.new()
	free_row.add_theme_constant_override("separation", 8)
	_add(body, free_row, "FreePacks")
	for kind: String in ["starter", "daily"]:
		var button := Kit.action("", "Active")
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_add(free_row, button, "FreeStarter" if kind == "starter" else "FreeDaily")
		_free_buttons[kind] = button
		button.pressed.connect(_claim_free.bind(kind))
	var free_odds := Kit.label("", 16, Tokens.MUTED)
	free_odds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add(body, free_odds, "FreeOdds")
	free_odds.hide()

	var hero := PanelContainer.new()
	hero.add_theme_stylebox_override("panel", Kit.glass(22, 14))
	hero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_add(body, hero, "Pack")
	var column := _vbox(hero, "PackColumn", 8)
	var stage := Control.new()
	stage.custom_minimum_size.y = 150
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.clip_contents = true
	_add(column, stage, "Stage")
	var rays := Art.Rays.new()
	rays.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rays.strength = 0.6
	rays.spin = 0.12
	_add(stage, rays, "HeroRays")
	var art := Art.PackArt.new()
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.badge = "1 · 5 · 10"
	art.glow = 0.55
	art.glow_color = Color("#ffd977")
	_add(stage, art, "PackArt")
	var title := Kit.label("프로젝트 베이스볼 선수팩", 30, Color.WHITE, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_add(column, title, "PackTitle")
	var odds_row := HFlowContainer.new()
	odds_row.alignment = FlowContainer.ALIGNMENT_CENTER
	odds_row.add_theme_constant_override("h_separation", 6)
	odds_row.add_theme_constant_override("v_separation", 6)
	_add(column, odds_row, "OddsChips")
	var odds_text := Kit.label("", 16, Tokens.MUTED)
	odds_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	odds_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	odds_text.visible = false
	_add(column, odds_text, "Odds")
	var owned := Kit.label("", 18, Tokens.MUTED)
	owned.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	owned.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add(column, owned, "Owned")

	var retry := Kit.action("저장 다시 시도", "Active")
	retry.visible = false
	_add(body, retry, "Retry")
	retry.pressed.connect(_again)
	var status := Kit.label("", 19, Color("#ffe3a3"))
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add(body, status, "Status")

	var recent := _vbox(body, "Recent", 6)
	var recent_head := HBoxContainer.new()
	recent.add_child(recent_head)
	var section := Kit.section("최근 영입")
	section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recent_head.add_child(section)
	var open_results := Button.new()
	open_results.text = "결과 보기"
	Kit.style_chip(open_results)
	open_results.toggle_mode = false
	_add(recent_head, open_results, "RecentOpen")
	open_results.pressed.connect(_show_results)
	var strip_scroll := ScrollContainer.new()
	strip_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip_scroll.custom_minimum_size.y = 128
	recent.add_child(strip_scroll)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 8)
	_add(strip_scroll, strip, "RecentCards")

	var products := HBoxContainer.new()
	products.add_theme_constant_override("separation", 10)
	_add(layout, products, "Products")
	for entry in [[1, "OpenOne"], [5, "OpenFive"], [10, "OpenTen"]]:
		var product := Art.Product.new(entry[0])
		_add(products, product, entry[1])
		_products[entry[0]] = product

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	_add(layout, footer, "Footer")
	var collection := Kit.action("선수 보관함", "Menu", ROSTER_ICON)
	collection.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add(footer, collection, "Collection")
	collection.pressed.connect(_collection)
	var auto := Kit.action("자동 영입", "Auto", AUTO_ICON)
	auto.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add(footer, auto, "AutoRecruit")
	auto.pressed.connect(_auto_action)


func _show_odds(odds: Dictionary) -> void:
	var parts := PackedStringArray()
	for chip in %OddsChips.get_children():
		chip.queue_free()
	for grade in ["C", "B", "A", "SIGNATURE"]:
		if not odds.has(grade):
			continue
		var key: String = "SIG" if grade == "SIGNATURE" else grade
		var percent := float(odds[grade]) * 100.0
		var value := ("%.2f%%" if key == "SIG" else "%.1f%%") % percent
		parts.append("%s %s" % [GRADE_NAMES[key], value])
		%OddsChips.add_child(_grade_chip(key, "%s %s" % [GRADE_NAMES[key], value]))
	var info := Button.new()
	info.text = "확률 상세"
	Kit.style_chip(info)
	info.toggle_mode = false
	_add(%OddsChips, info, "OddsInfo")
	info.pressed.connect(_show_odds_sheet)
	%Odds.text = "등장 확률  " + "  ·  ".join(parts)
	%OddsInfo.accessibility_name = %Odds.text


func _render() -> void:
	_wallet.text = Tokens.grouped(_store.gold())
	%Owned.text = tr("GOLD: %d  ·  Owned cards: %d") % [_store.gold(), _store.club.card_ids().size()]
	_buttons()
	_fill_results()
	_fill_recent()
	var pending := _store.has_pending_recruitment()
	%Retry.visible = pending
	if pending:
		%Status.text = Presentation.status(_store.status) + "\n같은 영입 결과를 다시 저장할 수 있습니다."
	%ResultStatus.text = %Status.text if pending else ""
	%ResultStatus.visible = pending


func _buttons() -> void:
	var pending := _store.has_pending_recruitment()
	var unavailable := _busy or _auto_active or pending or not _ready_to_draw
	for count in _products:
		var product: Art.Product = _products[count]
		var price: int = _store.facility_recruit_cost(count) if _ready_to_draw else 0
		var reason := ""
		if _ready_to_draw and not pending:
			if _store.recruitment_slots() < count:
				reason = "보관함 부족"
			elif _store.gold() < price:
				reason = "골드 부족"
		product.disabled = unavailable or not _affordable(count)
		product.set_offer(price, reason)
	_refresh_free_buttons()
	%AutoRecruit.disabled = not _auto_active and (unavailable or not _affordable(1))
	%AutoRecruit.set_title("자동 영입 중단" if _auto_active else "자동 영입")
	var again_count := _last_count if _last_count in [1, 5, 10] else 0
	%Again.set_title("저장 다시 시도" if pending else ("다시 영입 %d회 · %s" % [again_count,
		Tokens.grouped(_store.facility_recruit_cost(again_count))] if again_count > 0 else "다시 영입"))
	%Again.visible = pending or not _store.last_recruitment_is_free()
	%Again.disabled = _busy or _auto_active or (not pending and (not _ready_to_draw or not _affordable(_last_count)))
	if not unavailable and %Status.text.is_empty() and _store.recruitment_slots() < 10:
		%Status.text = "영입 가능한 보관함 슬롯 %d개" % _store.recruitment_slots()
	elif not unavailable and _store.gold() < _store.facility_recruit_cost(1) and %Status.text.is_empty():
		%Status.text = tr("Not enough GOLD for %s.") % tr("a single pack")


func _fill_recent() -> void:
	for child in %RecentCards.get_children():
		%RecentCards.remove_child(child)
		child.queue_free()
	var items: Array = _store.last_recruitment
	%Recent.visible = not items.is_empty() and not _store.has_pending_recruitment()
	for item in items:
		var card := _result_card(item)
		card.custom_minimum_size = Vector2(94, 94 * ResultCard.Tile.RATIO)
		%RecentCards.add_child(card)


# --- Result view ---------------------------------------------------------------------------------------

func _build_results() -> void:
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.visible = false
	_add(self, layer, "ResultLayer")
	layer.add_child(Kit.backdrop())
	var margins := _margins(layer, "ResultMargins")
	var layout := _vbox(margins, "ResultLayout", 8)
	var head := HBoxContainer.new()
	head.custom_minimum_size.y = Tokens.TARGET
	head.add_theme_constant_override("separation", 8)
	layout.add_child(head)
	var title := Kit.label("영입 결과", 30, Color.WHITE, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_add(head, title, "ResultTitle")
	var quick := Button.new()
	quick.text = "연출 생략"
	Kit.style_chip(quick)
	quick.button_pressed = quick_reveal
	quick.accessibility_name = "다음 영입부터 카드팩 개봉 연출 생략"
	_add(head, quick, "QuickReveal")
	quick.toggled.connect(func(on: bool) -> void: quick_reveal = on)
	var grades := HFlowContainer.new()
	grades.add_theme_constant_override("h_separation", 6)
	grades.add_theme_constant_override("v_separation", 6)
	_add(layout, grades, "GradeResults")
	var best := Kit.label("", 19, Tokens.GOLD, true)
	best.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_add(layout, best, "BestLine")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_add(layout, scroll, "ResultScroll")
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["margin_left", "margin_right"]:
		pad.add_theme_constant_override(side, 8)
	pad.add_theme_constant_override("margin_top", 16)
	pad.add_theme_constant_override("margin_bottom", 18)
	scroll.add_child(pad)
	var stack := _vbox(pad, "ResultBody", 18)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	var spotlight := PanelContainer.new()
	spotlight.size_flags_horizontal = Control.SIZE_FILL
	spotlight.visible = false
	_add(stack, spotlight, "Spotlight")
	var grid := GridContainer.new()
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 24)
	_add(stack, grid, "Results")
	scroll.resized.connect(_fit_results)
	var status := Kit.label("", 18, Color("#ffe3a3"))
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_add(layout, status, "ResultStatus")
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	_add(layout, actions, "ResultActions")
	var close := Kit.action("돌아가기", "Menu", BACK_ICON)
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close.size_flags_stretch_ratio = 0.8
	_add(actions, close, "Close")
	close.pressed.connect(close_results)
	var again := Kit.action("다시 영입", "Active")
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add(actions, again, "Again")
	again.pressed.connect(_again)
	_effects = Control.new()
	_effects.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_effects.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_add(layer, _effects, "Effects")


func _refresh_free_buttons() -> void:
	if _store == null or not %Margins.visible:
		return
	var any_offer := false
	for kind in _free_buttons:
		var offer := _store.free_recruitment_offer(kind)
		var button: Button = _free_buttons[kind]
		button.visible = not offer.is_empty()
		if offer.is_empty():
			continue
		any_offer = true
		var label := "첫 무료 팩" if kind == "starter" else "일일 무료 팩"
		var state: String = offer["status"]
		var caption := {"available": "%d장 받기" % offer["cards"], "claimed": "수령 완료",
			"pending": "저장 대기", "clock": "기기 시간 확인", "full": "보관함 부족"}
		var title := "%s\n%s" % [label, caption[state]]
		if button.title != title:
			button.set_title(title)
		button.disabled = _busy or _auto_active or state != "available"
	%FreePacks.visible = any_offer
	var odds := _store.free_recruitment_odds()
	%FreeOdds.visible = any_offer and not odds.is_empty() and odds != _pack.grade_probabilities()
	if %FreeOdds.visible:
		var parts := PackedStringArray()
		for grade in odds:
			parts.append("%s %.2f%%" % ["시그니처" if grade == "SIGNATURE" else grade, 100.0 * odds[grade]])
		%FreeOdds.text = "무료 팩 확률  " + " · ".join(parts)


func _show_results() -> void:
	%ResultLayer.show()
	%Margins.hide()
	%ResultScroll.scroll_vertical = 0
	_fit_results()


func close_results() -> void:
	if _reveal != null:
		_skip_reveal()
	%ResultLayer.hide()
	%Margins.show()
	_refresh_free_buttons()


func _fill_results() -> void:
	for child in %Results.get_children():
		%Results.remove_child(child)
		child.queue_free()
	for chip in %GradeResults.get_children():
		%GradeResults.remove_child(chip)
		chip.queue_free()
	%BestLine.text = ""
	for child in %Spotlight.get_children():
		%Spotlight.remove_child(child)
		child.queue_free()
	if _store.has_pending_recruitment():
		%ResultTitle.text = "영입 저장 대기"
		return
	var items: Array = _store.last_recruitment
	%ResultTitle.text = "영입 결과 %d장" % items.size() if not items.is_empty() else "영입 결과"
	var best: ResultCard = null
	var best_score := -1
	for item in items:
		var card := _result_card(item)
		%Results.add_child(card)
		var score: int = Kit.GRADE_ORDER.find(card.grade) * 1000 + card.tile.rating
		if score > best_score:
			best = card
			best_score = score
	if best != null:
		if items.size() > 1:
			best.best = true
		%BestLine.text = "최고 등급  %s · %s · OVR %d" % [GRADE_NAMES[best.grade], best.tile.player_name, best.tile.rating]
		if items.size() > 1:
			_fill_spotlight(items[best.get_index()])
		var counts := _grade_counts(items)
		for grade in Kit.GRADE_ORDER:
			%GradeResults.add_child(_grade_chip(grade, "%s %d" % [GRADE_NAMES[grade], counts.get(grade, 0)],
				int(counts.get(grade, 0)) == 0))
		var fresh := 0
		for item in items:
			fresh += 0 if item["duplicate"] else 1
		%GradeResults.add_child(_plain_chip("신규 %d" % fresh, Color("#2fd07a")))
		%GradeResults.add_child(_plain_chip("중복 %d" % (items.size() - fresh), Color("#9fb1cc")))
	_fit_results()


func _result_card(item: Dictionary) -> ResultCard:
	var player := _catalog.find_player(item["player_id"])
	var card := _store.club.find_card(item["card_instance_id"])
	var level: int = card.level if card != null else 1
	var skills: Dictionary = _store.growth.effective_skills(player, level, item["card_instance_id"],
		_store.club.club_id) if _store.growth != null else player.get("skills", {})
	var view := ResultCard.new()
	view.show_result(item["card_instance_id"], player, level, Kit.ovr(skills), _copies(item["player_id"]),
		not item["duplicate"])
	return view


func _copies(player_id: String) -> int:
	var total := 0
	for card_id in _store.club.card_ids():
		if _store.club.find_card(card_id).player_id == player_id:
			total += 1
	return total


## Sizes the result cards so a 10-card draw fits on one screen where the window allows.
func _fit_results() -> void:
	var count: int = %Results.get_child_count()
	# Width comes from the screen, not the scroll, so the cards can never hold the layout open; the
	# vertical scroll bar always has room, so its appearance cannot widen the content either.
	var bar: float = %ResultScroll.get_v_scroll_bar().get_combined_minimum_size().x
	var width: float = _content_width() - 16.0 - bar - 2.0
	var height: float = %ResultScroll.size.y - 34.0
	if count == 0 or width <= 0.0:
		return
	var gap: float = %Results.get_theme_constant("h_separation")
	var row_gap: float = %Results.get_theme_constant("v_separation")
	var fit := clampi(floori((width + gap) / (96.0 + gap)), 1, 5)
	var columns := mini(count, fit)
	if count == 10 and fit == 4:
		columns = 5 if (width - gap * 4) / 5.0 >= 84.0 else 4
	%Results.columns = columns
	var rows := ceili(count / float(columns))
	var tile := minf((width - gap * (columns - 1)) / columns, 300.0 if count == 1 else 200.0)
	tile = minf(tile, maxf((height - row_gap * (rows - 1)) / rows / ResultCard.Tile.RATIO, 84.0))
	for card in %Results.get_children():
		card.custom_minimum_size = Vector2(tile, tile * ResultCard.Tile.RATIO).floor()
	var free := height - rows * tile * ResultCard.Tile.RATIO - row_gap * (rows - 1) - 18.0
	var spot := minf(free - 36.0, 460.0)
	var room: bool = %Spotlight.get_child_count() > 0 and spot >= 190.0
	if room:
		%Spotlight.get_node("Row/Card").custom_minimum_size = Vector2(spot / ResultCard.Tile.RATIO, spot).floor()
	# The spotlight keeps its place during the reveal, invisible, so the grid does not jump when it appears.
	%Spotlight.visible = room
	# Spare height goes above and below the cards instead of collecting under them.
	%ResultBody.custom_minimum_size.y = maxf(%ResultScroll.size.y - 34.0, 0.0)
	%Spotlight.modulate.a = 1.0 if _reveal == null else 0.0
	# Fading instead of hiding keeps the scroll height, and so this fit, stable.
	%BestLine.modulate.a = 1.0 if not room and _reveal == null else 0.0
	%GradeResults.modulate.a = 1.0 if _reveal == null else 0.0


## Large best card with its grade, name, rating and signature skill, for multi-card draws.
func _fill_spotlight(item: Dictionary) -> void:
	var player := _catalog.find_player(item["player_id"])
	var card := _result_card(item)
	var palette: Dictionary = Kit.GRADES[card.grade]
	var style := Kit.glass(22, 14)
	style.border_color = palette["rim"]
	style.bg_color = Color(palette["deep"], 0.9)
	%Spotlight.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.name = "Row"
	row.add_theme_constant_override("separation", 18)
	%Spotlight.add_child(row)
	card.name = "Card"
	card.best = true
	row.add_child(card)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 6)
	row.add_child(words)
	words.add_child(Kit.label("최고 등급 카드", 18, Tokens.MUTED))
	var grade := Kit.label(GRADE_NAMES[card.grade], 40, Color(palette["rim"]).lightened(0.2), true)
	grade.add_theme_constant_override("outline_size", 8)
	words.add_child(grade)
	var name := Kit.label(card.tile.player_name, 30, Color.WHITE, true)
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(name)
	words.add_child(Kit.label("%s · Lv %d · OVR %d" % [card.tile.position_code, card.tile.level, card.tile.rating],
		21, Color("#dbe9ff"), true))
	var skill: Variant = player.get("signature", {})
	if skill is Dictionary and skill.has("name"):
		var line := Kit.label("시그니처 스킬  " + str(skill["name"]), 19, Tokens.GOLD, true)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(line)
	var tag := _plain_chip("신규 선수" if not item["duplicate"] else "중복 선수 · ×%d" % card.tile.copies,
		Color("#2fd07a") if not item["duplicate"] else Color("#9fb1cc"))
	tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	words.add_child(tag)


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


# --- Pack opening --------------------------------------------------------------------------------------

func _build_opening() -> void:
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.visible = false
	_add(self, layer, "Opening")
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.03, 0.08, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var rays := Art.Rays.new()
	rays.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rays.spin = 0.5
	rays.count = 18
	_add(layer, rays, "OpeningRays")
	var pack := Art.PackArt.new()
	pack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_add(layer, pack, "OpeningPack")
	var flash := ColorRect.new()
	flash.color = Color(1, 1, 1, 0)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_add(self, flash, "Flash")
	flash.visible = false
	# Signature moment: dark stage, cyan light pillar and the player's name.
	_signature_layer = Control.new()
	_signature_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_signature_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_signature_layer.visible = false
	_add(self, _signature_layer, "SignatureMoment")
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.02, 0.07, 0.78)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_signature_layer.add_child(shade)
	var beam := Art.Rays.new()
	beam.color = Art.LIGHT["SIG"]
	beam.count = 22
	beam.spin = 0.7
	beam.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_add(_signature_layer, beam, "SignatureRays")
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_signature_layer.add_child(words)
	var tag := Kit.label("SIGNATURE", 58, Art.LIGHT["SIG"], true)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_constant_override("outline_size", 10)
	_add(words, tag, "SignatureTag")
	var name := Kit.label("", 40, Color.WHITE, true)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add(words, name, "SignatureName")
	var skill := Kit.label("", 22, Tokens.GOLD, true)
	skill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	skill.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add(words, skill, "SignatureSkill")


func _build_skip() -> void:
	var skip := Kit.action("건너뛰기  ▶▶", "Glass")
	skip.visible = false
	skip.custom_minimum_size = Vector2(240, Tokens.TARGET)
	skip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	skip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	skip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	skip.offset_left = -120
	skip.offset_right = 120
	skip.offset_bottom = -16
	skip.offset_top = -16 - Tokens.TARGET
	_add(self, skip, "Skip")
	skip.pressed.connect(_skip_reveal)


func _start_reveal() -> void:
	Presentation.current().play("pack")
	var cards: Array = %Results.get_children()
	var best := _best_grade()
	if not Presentation.current().options["effects"] or quick_reveal:
		if Kit.GRADE_ORDER.find(best) >= Kit.GRADE_ORDER.find("A"):
			Presentation.current().play("signature" if best == "SIG" else "rare")
		return
	_reveal = create_tween()
	%Skip.show()
	%ResultActions.hide()
	%ResultScroll.scroll_vertical = 0
	for card in cards:
		card.set_face(false)
		card.modulate.a = 0.0
	# 1. The pack drops in, shakes and glows in the colour of the best card inside.
	var light: Color = Art.LIGHT[best]
	var high := Kit.GRADE_ORDER.find(best) >= Kit.GRADE_ORDER.find("A")
	var pack: Art.PackArt = %OpeningPack
	pack.colors = Art.PACKS.get(cards.size(), Art.PACKS[10])
	pack.badge = "×%d" % cards.size()
	pack.glow = 0.0
	pack.glow_color = light
	pack.tear = 0.0
	pack.animate = true
	pack.pivot_offset = size * 0.5
	pack.scale = Vector2(0.3, 0.3)
	pack.rotation = 0.0
	%OpeningRays.color = light
	%OpeningRays.strength = 0.0
	%Opening.show()
	%Opening.modulate.a = 0.0
	%Spotlight.modulate.a = 0.0
	%BestLine.modulate.a = 0.0
	%GradeResults.modulate.a = 0.0
	_reveal.tween_property(%Opening, "modulate:a", 1.0, 0.15)
	_reveal.parallel().tween_property(pack, "scale", Vector2(0.62, 0.62), 0.38) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_reveal.parallel().tween_property(pack, "glow", 0.6 if high else 0.35, 0.38)
	if high:
		_reveal.parallel().tween_property(%OpeningRays, "strength", 0.55, 0.38)
	for swing in [0.07, -0.07, 0.06, -0.06, 0.04, -0.04, 0.0]:
		_reveal.tween_property(pack, "rotation", swing, 0.06)
	_reveal.parallel().tween_property(pack, "glow", 1.0, 0.3)
	if high:
		_reveal.parallel().tween_property(%OpeningRays, "strength", 1.0, 0.3)
		_reveal.tween_callback(Presentation.current().vibrate.bind(20))
	# 2. The seal tears off in a flash.
	_reveal.tween_property(pack, "tear", 1.0, 0.16)
	_reveal.tween_callback(func() -> void:
		%Flash.show()
		%Flash.color.a = 0.85
		Presentation.current().play("pack"))
	_reveal.tween_property(%Opening, "modulate:a", 0.0, 0.16)
	_reveal.parallel().tween_property(%Flash, "color:a", 0.0, 0.3)
	_reveal.tween_callback(func() -> void:
		%Opening.hide()
		%Flash.hide()
		pack.animate = false)
	# 3. Cards are dealt face down, then turn one by one.
	for index in cards.size():
		var card: ResultCard = cards[index]
		card.scale = Vector2(0.7, 0.7)
		_reveal.parallel().tween_property(card, "modulate:a", 1.0, 0.16).set_delay(index * 0.035)
		_reveal.parallel().tween_property(card, "scale", Vector2.ONE, 0.2).set_delay(index * 0.035) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_reveal.tween_interval(0.12)
	for card in cards:
		_queue_flip(card)
	_reveal.tween_callback(_end_reveal)


func _queue_flip(card: ResultCard) -> void:
	var grade := card.grade
	var rank := Kit.GRADE_ORDER.find(grade)
	if grade == "SIG":
		_reveal.tween_callback(_signature_moment.bind(card))
		_reveal.tween_interval(1.25)
		_reveal.tween_callback(func() -> void: _signature_layer.hide())
	elif rank >= Kit.GRADE_ORDER.find("A"):
		_reveal.tween_property(card, "hint", 1.0, HOLD[grade])
		_reveal.parallel().tween_property(card, "scale", Vector2(1.08, 1.08), HOLD[grade])
	_reveal.tween_property(card, "scale:x", 0.0, 0.08 if rank < 2 else 0.12)
	_reveal.tween_callback(_turn.bind(card))
	_reveal.tween_property(card, "scale", Vector2.ONE, 0.1 if rank < 2 else 0.2) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if rank >= Kit.GRADE_ORDER.find("A"):
		_reveal.tween_interval(0.12)


## The card face appears; grades from B upward add light, particles and sound.
func _turn(card: ResultCard) -> void:
	card.set_face(true)
	card.hint = 0.0
	var centre := card.get_global_rect().get_center() - _effects.get_global_rect().position
	match card.grade:
		"C":
			Presentation.current().play("flip")
		"B":
			Presentation.current().play("flip")
			Art.burst(_effects, centre, Art.LIGHT["B"], 10, 0.6)
		"A":
			Presentation.current().play("rare")
			Art.burst(_effects, centre, Art.LIGHT["A"], 26, 1.0)
			Presentation.current().vibrate(25)
		"S":
			Presentation.current().play("epic")
			Art.burst(_effects, centre, Art.LIGHT["S"], 40, 1.3)
			_card_rays(card, Art.LIGHT["S"])
			Presentation.current().vibrate(40)
		"SIG":
			Art.burst(_effects, centre, Art.LIGHT["SIG"], 48, 1.4)
			Art.burst(_effects, centre, Tokens.GOLD, 20, 1.0)
			_card_rays(card, Art.LIGHT["SIG"])


func _card_rays(card: ResultCard, color: Color) -> void:
	var rays := Art.Rays.new()
	rays.name = "CardRays"
	rays.color = color
	rays.spin = 0.8
	var reach := card.size * 2.4
	rays.size = reach
	rays.position = card.get_global_rect().get_center() - _effects.get_global_rect().position - reach * 0.5
	_effects.add_child(rays)
	var fade := rays.create_tween()
	fade.tween_property(rays, "strength", 0.0, 0.9).from(1.0)
	fade.tween_callback(rays.queue_free)


func _signature_moment(card: ResultCard) -> void:
	var player := _catalog.find_player(_store.club.find_card(card.card_id).player_id) \
		if _store.club.find_card(card.card_id) != null else {}
	%SignatureName.text = card.tile.player_name
	var skill: Variant = player.get("signature", {})
	%SignatureSkill.text = str(skill.get("name", "")) if skill is Dictionary else ""
	_signature_layer.show()
	_signature_layer.modulate.a = 0.0
	var appear := _signature_layer.create_tween()
	appear.tween_property(_signature_layer, "modulate:a", 1.0, 0.25)
	card.hint = 1.0
	Presentation.current().play("signature")
	Presentation.current().vibrate(60)


func _end_reveal() -> void:
	%Skip.hide()
	%Opening.hide()
	%Flash.hide()
	_signature_layer.hide()
	%OpeningPack.animate = false
	%ResultActions.show()
	for card in %Results.get_children():
		card.set_face(true)
		card.hint = 0.0
		card.modulate = Color.WHITE
		card.scale = Vector2.ONE
	for effect in _effects.get_children():
		effect.queue_free()
	_reveal = null
	_busy = false
	_buttons()
	_fit_results()
	if %Spotlight.visible and Presentation.current().options["effects"]:
		%Spotlight.pivot_offset = %Spotlight.size * 0.5
		%Spotlight.scale = Vector2(0.85, 0.85)
		%Spotlight.modulate.a = 0.0
		var pop := %Spotlight.create_tween().set_parallel()
		pop.tween_property(%Spotlight, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		pop.tween_property(%Spotlight, "modulate:a", 1.0, 0.2)


func _skip_reveal() -> void:
	if _reveal != null:
		_reveal.kill()
		_end_reveal()


func _best_grade() -> String:
	var best := "C"
	for card in %Results.get_children():
		if Kit.GRADE_ORDER.find(card.grade) > Kit.GRADE_ORDER.find(best):
			best = card.grade
	return best


# --- Odds ----------------------------------------------------------------------------------------------

func _build_odds() -> void:
	var sheet := _sheet("OddsLayer", "등급별 영입 확률")
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	_add(sheet, rows, "OddsRows")
	var note := Kit.label("등급을 먼저 정한 뒤 그 등급 선수 중에서 같은 확률로 뽑습니다. 1회·5회·10회 영입의 확률은 같습니다.",
		16, Tokens.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sheet.add_child(note)
	var close := Kit.action("닫기", "Menu")
	sheet.add_child(close)
	close.pressed.connect(func() -> void: %OddsLayer.hide())


func _show_odds_sheet() -> void:
	for row in %OddsRows.get_children():
		row.queue_free()
	var odds := _pack.grade_probabilities()
	var pools := {"C": 0, "B": 0, "A": 0}
	for player_id in _catalog.player_ids():
		var grade: String = _catalog.find_player(player_id)["grade"]
		pools[grade] = int(pools.get(grade, 0)) + 1
	pools["SIGNATURE"] = _catalog.signature_ids().size()
	for grade in ["C", "B", "A", "SIGNATURE"]:
		if not odds.has(grade):
			continue
		var key: String = "SIG" if grade == "SIGNATURE" else grade
		var chance := float(odds[grade]) * 100.0
		var players: int = maxi(int(pools.get(grade, 0)), 1)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var chip := _grade_chip(key, GRADE_NAMES[key])
		chip.custom_minimum_size.x = 120
		row.add_child(chip)
		var detail := Kit.label("%.2f%%  ·  %d명  ·  선수당 %.3f%%" % [chance, pools.get(grade, 0), chance / players],
			19, Color.WHITE)
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		detail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(detail)
		%OddsRows.add_child(row)
	%OddsLayer.show()


# --- Automatic recruitment -----------------------------------------------------------------------------

func _build_auto_setup() -> void:
	_auto_confirm = Sheet.new()
	var content := _sheet("AutoSetup", "자동 영입 설정", _auto_confirm)
	_auto_terms = Kit.label("", 17, Tokens.MUTED)
	_auto_terms.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_auto_terms)
	content.add_child(Kit.section("최대 영입 횟수"))
	_auto_draw_limit = Art.Stepper.new(1, 100, 10, "회")
	_auto_draw_limit.name = "DrawLimit"
	content.add_child(_auto_draw_limit)
	for preset in [10, 30, 50, 100]:
		_auto_draw_limit.add_preset("%d회" % preset, preset)
	content.add_child(Kit.section("골드 사용 한도"))
	_auto_budget_limit = Art.Stepper.new(1, 1000000000000, 3000, "")
	_auto_budget_limit.name = "BudgetLimit"
	content.add_child(_auto_budget_limit)
	content.add_child(Kit.section("획득 시 중단"))
	_auto_target = Art.Choice.new()
	_auto_target.name = "StopTarget"
	for option in STOP_TARGETS:
		_auto_target.add_item(option)
	content.add_child(_auto_target)
	var estimate := Kit.label("", 17, Tokens.GOLD)
	estimate.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add(content, estimate, "AutoEstimate")
	for input in [_auto_draw_limit, _auto_budget_limit]:
		input.changed.connect(_auto_estimate)
	_auto_target.item_selected.connect(func(_index: int) -> void: _auto_estimate())
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	content.add_child(buttons)
	var cancel := Kit.action("취소", "Menu")
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add(buttons, cancel, "AutoCancel")
	cancel.pressed.connect(_auto_confirm.hide)
	var start := Kit.action("확인하고 시작", "Active")
	start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add(buttons, start, "AutoStart")
	start.pressed.connect(func() -> void:
		_auto_confirm.hide()
		_auto_confirm.confirmed.emit())
	_auto_confirm.confirmed.connect(_start_auto)


func _auto_estimate() -> void:
	if _store == null or not is_instance_valid(_auto_budget_limit):
		return
	var cost := _store.facility_recruit_cost(1)
	_auto_budget_limit.step = maxf(cost, 1.0)
	var draws := mini(int(_auto_draw_limit.value), int(_auto_budget_limit.value) / maxi(cost, 1))
	draws = mini(draws, mini(_store.gold() / maxi(cost, 1), _store.recruitment_slots()))
	%AutoEstimate.text = "예상 최대 %d회 · %s 골드 사용  (보유 %s 골드)" % [maxi(draws, 0),
		Tokens.grouped(maxi(draws, 0) * cost), Tokens.grouped(_store.gold())]


func _build_auto_progress() -> void:
	var content := _sheet("AutoProgress", "자동 영입")
	content.get_parent().get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	_own(content.get_node("../Title"), "AutoTitle")
	var meters := GridContainer.new()
	meters.columns = 2
	meters.add_theme_constant_override("h_separation", 10)
	meters.add_theme_constant_override("v_separation", 6)
	content.add_child(meters)
	for entry in [["AutoDraws", "영입 횟수"], ["AutoGold", "소비 골드"]]:
		var caption := Kit.label(entry[1], 18, Tokens.MUTED)
		caption.custom_minimum_size.x = 110
		meters.add_child(caption)
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meters.add_child(column)
		var value := Kit.label("", 20, Color.WHITE, true)
		_add(column, value, entry[0] + "Value")
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size.y = 14
		var track := StyleBoxFlat.new()
		track.bg_color = Color(0.01, 0.04, 0.1, 0.9)
		track.set_corner_radius_all(7)
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color("#4fb2ff") if entry[0] == "AutoDraws" else Tokens.GOLD
		fill.set_corner_radius_all(7)
		bar.add_theme_stylebox_override("background", track)
		bar.add_theme_stylebox_override("fill", fill)
		_add(column, bar, entry[0] + "Bar")
	var grades := HFlowContainer.new()
	grades.add_theme_constant_override("h_separation", 6)
	grades.add_theme_constant_override("v_separation", 6)
	_add(content, grades, "AutoGrades")
	var summary := Kit.label("", 18, Color("#ffe3a3"))
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.visible = false
	_add(content, summary, "AutoSummary")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 150
	content.add_child(scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_top", 14)
	pad.add_theme_constant_override("margin_bottom", 14)
	scroll.add_child(pad)
	var cards := GridContainer.new()
	cards.columns = 5
	cards.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cards.add_theme_constant_override("h_separation", 8)
	cards.add_theme_constant_override("v_separation", 20)
	_add(pad, cards, "AutoCards")
	scroll.resized.connect(func() -> void:
		var width := _content_width() - 36.0 - 10.0 - scroll.get_v_scroll_bar().get_combined_minimum_size().x
		var columns := clampi(floori((width + 8.0) / 92.0), 3, 6)
		cards.columns = columns
		var tile := minf((width - 8.0 * (columns - 1)) / columns, 120.0)
		for card in cards.get_children():
			card.custom_minimum_size = Vector2(tile, tile * ResultCard.Tile.RATIO).floor())
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	content.add_child(buttons)
	var stop := Kit.action("자동 영입 중단", "Active")
	stop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add(buttons, stop, "AutoStop")
	stop.pressed.connect(_stop_auto.bind("사용자가 중단했습니다."))
	var close := Kit.action("확인", "Menu")
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close.visible = false
	_add(buttons, close, "AutoClose")
	close.pressed.connect(func() -> void: %AutoProgress.hide())
	var again := Kit.action("다시 설정", "Auto", AUTO_ICON)
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again.visible = false
	_add(buttons, again, "AutoAgain")
	again.pressed.connect(func() -> void:
		%AutoProgress.hide()
		_auto_action())


func _auto_action() -> void:
	if _auto_active:
		_stop_auto("사용자가 중단했습니다.")
	elif not _busy and _ready_to_draw and not _store.has_pending_recruitment() and _affordable(1):
		_auto_terms.text = "한 장씩 영입하고 매번 저장합니다.\n1회 %s 골드 · 보유 %s 골드" % [
			Tokens.grouped(_store.facility_recruit_cost(1)), Tokens.grouped(_store.gold())]
		_auto_estimate()
		_auto_confirm.show()


func _start_auto() -> void:
	if _busy or _auto_active or not _ready_to_draw or _store.has_pending_recruitment() or not _affordable(1):
		return
	_draw_cap = int(_auto_draw_limit.value)
	_budget_cap = int(_auto_budget_limit.value)
	_stop_tier = ["", "A", "SIG"][_auto_target.selected]
	_auto_count = 0
	_auto_spent = 0
	_auto_grades.clear()
	_auto_items.clear()
	for card in %AutoCards.get_children():
		%AutoCards.remove_child(card)
		card.queue_free()
	_auto_active = true
	_auto_status("진행 중")
	%AutoProgress.show()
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
	_auto_collect(_store.last_recruitment)
	if not _stop_tier.is_empty() and (counts.has("SIG") or (_stop_tier == "A" and (counts.has("A") or counts.has("S")))):
		_stop_auto("목표 등급을 획득했습니다.")
	else:
		_wallet.text = Tokens.grouped(_store.gold())
		_auto_status("진행 중")
		_auto_timer.start()
	save_status_changed.emit()


## Adds the newest automatic draw to the progress grid; high grades light up as they arrive.
func _auto_collect(items: Array) -> void:
	for item in items:
		_auto_items.append(item)
		var card := _result_card(item)
		var width: float = %AutoCards.get_child(0).custom_minimum_size.x if %AutoCards.get_child_count() > 0 else 96.0
		card.custom_minimum_size = Vector2(width, width * ResultCard.Tile.RATIO).floor()
		%AutoCards.add_child(card)
		%AutoCards.move_child(card, 0)
		if Kit.GRADE_ORDER.find(card.grade) >= Kit.GRADE_ORDER.find("A"):
			Presentation.current().play("signature" if card.grade == "SIG" else "rare")


func _auto_status(message: String) -> void:
	%AutoSummary.text = message
	%AutoSummary.show()
	%AutoTitle.text = "자동 영입 진행 중" if _auto_active else "자동 영입 결과"
	%AutoDrawsValue.text = "%d / %d회" % [_auto_count, _draw_cap]
	%AutoDrawsBar.max_value = maxi(_draw_cap, 1)
	%AutoDrawsBar.value = _auto_count
	%AutoGoldValue.text = "%s / %s 골드" % [Tokens.grouped(_auto_spent), Tokens.grouped(_budget_cap)]
	%AutoGoldBar.max_value = maxi(_budget_cap, 1)
	%AutoGoldBar.value = _auto_spent
	for chip in %AutoGrades.get_children():
		%AutoGrades.remove_child(chip)
		chip.queue_free()
	%AutoGrades.add_child(_plain_chip("획득 %d장" % _auto_items.size(), Color("#9fd4ff")))
	for grade in Kit.GRADE_ORDER:
		%AutoGrades.add_child(_grade_chip(grade, "%s %d" % [GRADE_NAMES[grade], _auto_grades.get(grade, 0)],
			int(_auto_grades.get(grade, 0)) == 0))
	%AutoStop.visible = _auto_active
	%AutoClose.visible = not _auto_active
	%AutoAgain.visible = not _auto_active


func _stop_auto(message: String) -> void:
	if not _auto_active:
		return
	_auto_timer.stop()
	_auto_active = false
	_auto_status(message)
	var best: ResultCard = null
	for card in %AutoCards.get_children():
		if best == null or Kit.GRADE_ORDER.find(card.grade) * 1000 + card.tile.rating \
				> Kit.GRADE_ORDER.find(best.grade) * 1000 + best.tile.rating:
			best = card
	if best != null and %AutoCards.get_child_count() > 1:
		best.best = true
	_render()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_stop_auto("앱이 백그라운드로 이동했습니다.")


# --- Navigation and layout -----------------------------------------------------------------------------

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


## Product buttons grow with the window (with pack art on tall screens); the showcase takes the rest.
func _layout() -> void:
	if not is_node_ready():
		return
	for margins in _margin_boxes:
		margins.add_theme_constant_override("margin_left", _side())
		margins.add_theme_constant_override("margin_right", _side())
	var products := clampf(size.y * 0.17, 64.0, 210.0)
	for count in _products:
		_products[count].custom_minimum_size.y = products
	%Footer.custom_minimum_size.y = Tokens.TARGET
	var stage := clampf(size.y * 0.3, 0.0, 520.0)
	%Stage.custom_minimum_size.y = stage if size.y >= 900.0 else (120.0 if size.y >= 640.0 else 0.0)
	%Stage.visible = size.y >= 640.0
	%MainBody.custom_minimum_size.y = maxf(%MainScroll.size.y, 0.0)
	%HeroRays.set_process(Presentation.current().options["effects"])
	%PackArt.animate = Presentation.current().options["effects"] and size.y >= 640.0


# --- Builders ------------------------------------------------------------------------------------------

## Width inside the capped screen margins (Kit.cap_width), from the screen size alone.
func _content_width() -> float:
	return size.x - _side() * 2.0


## Side margin that centres content within Tokens.MAX_WIDTH like the lobby. It is set from the screen
## size, never from a margin container's own size, so wide content cannot feed back into its margins.
func _side() -> int:
	return maxi(Tokens.EDGE, floori((size.x - Tokens.MAX_WIDTH) * 0.5))

func _sheet(id: String, title_text: String, layer: Control = null) -> VBoxContainer:
	if layer == null:
		layer = Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.visible = false
	_add(self, layer, id)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.02, 0.07, 0.74)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var margins := _margins(layer, id + "Margins")
	margins.add_theme_constant_override("margin_top", 24)
	margins.add_theme_constant_override("margin_bottom", 24)
	var center := VBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	margins.add_child(center)
	var panel := Kit.panel(18)
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)
	var title := Kit.label(title_text, 28, Color.WHITE, true)
	title.name = "Title"
	content.add_child(title)
	var body := VBoxContainer.new()
	body.name = "Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	content.add_child(body)
	return body


func _grade_chip(grade: String, caption: String, muted := false) -> PanelContainer:
	var chip := PanelContainer.new()
	var style := Kit.glass(16, 8)
	var palette: Dictionary = Kit.GRADES[grade]
	style.bg_color = Color(palette["deep"], 0.92)
	style.border_color = Color(palette["rim"], 0.4 if muted else 1.0)
	style.content_margin_left = 12
	style.content_margin_right = 12
	chip.add_theme_stylebox_override("panel", style)
	var label := Kit.label(caption, 18, Color(palette["rim"]).lightened(0.25) if not muted else Tokens.MUTED, true)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.add_child(label)
	chip.custom_minimum_size.y = 40
	return chip


func _plain_chip(caption: String, color: Color) -> PanelContainer:
	var chip := PanelContainer.new()
	var style := Kit.glass(16, 8)
	style.border_color = Color(color, 0.8)
	style.content_margin_left = 12
	style.content_margin_right = 12
	chip.add_theme_stylebox_override("panel", style)
	chip.add_child(Kit.label(caption, 18, color, true))
	chip.custom_minimum_size.y = 40
	return chip


func _margins(parent: Control, id: String) -> MarginContainer:
	var margins := MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margins.add_theme_constant_override("margin_top", 10)
	margins.add_theme_constant_override("margin_bottom", 12)
	_add(parent, margins, id)
	_margin_boxes.append(margins)
	return margins


func _vbox(parent: Control, id: String, gap: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	_add(parent, box, id)
	return box


func _add(parent: Node, node: Node, id: String) -> void:
	node.name = id
	parent.add_child(node)
	_own(node)


func _own(node: Node, id := "") -> void:
	if not id.is_empty():
		node.name = id
	node.owner = self
	node.unique_name_in_owner = true
