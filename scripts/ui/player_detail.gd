extends VBoxContainer
## Player detail: framed hero, overall rating, drawn skill gauges, traits and equipment.
## Overlay screens add a header and an action dock; the growth screen embeds the body only.
## Training goes through ProfileStore.train_card, the same path as the growth screen.

signal back_requested
signal lineup_requested(card_id: String)
signal trained(award: Dictionary)

const Kit := preload("res://scripts/ui/roster_kit.gd")
const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Approved := preload("res://scripts/ui/approved_ui.gd")
const CardView := preload("res://scripts/ui/player_card_view.gd")
const Traits := preload("res://scripts/domain/player_traits.gd")
const Equipment := preload("res://scripts/domain/equipment_inventory.gd")
const EquipmentNames := preload("res://scripts/ui/equipment_screen.gd")
const Presentation := preload("res://scripts/ui/presentation.gd")
const GROWTH_ICON := preload("res://assets/ui/approved/icons/growth.png")
const ROSTER_ICON := preload("res://assets/ui/approved/icons/roster.png")
const SKILL_ICON := preload("res://assets/ui/approved/icons/skill.png")
const EQUIPMENT_ICON := preload("res://assets/ui/approved/icons/equipment.png")
## Hero art height as a share of the screen, bounded so the identity column keeps room on narrow screens.
const HERO_SHARE := {false: [0.30, 340.0, 520.0], true: [0.24, 280.0, 440.0]}

## True for the growth screen: no header, no hero XP gauge and no action dock.
var embedded := false
var card_id := ""
var _store
var _catalog
var _body: VBoxContainer
var _hero_slot: Control
var _identity: VBoxContainer
var _stats: VBoxContainer
var _extras: VBoxContainer
var _banner: Label
var _status: Label
var _lineup: Button
var _train: Button
var _training := false


func setup(store, catalog, embed := false) -> void:
	_store = store
	_catalog = catalog
	embedded = embed
	name = "PlayerDetail"
	add_theme_constant_override("separation", 10)
	if not embedded:
		var header := Kit.header(tr("Player profile"))
		add_child(header)
		var back: Button = header.get_node("Back")
		back.name = "DetailBack"
		back.accessibility_name = tr("Close player profile")
		back.pressed.connect(func() -> void: back_requested.emit())
		var scroll := ScrollContainer.new()
		scroll.name = "DetailScroll"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		add_child(scroll)
		_body = VBoxContainer.new()
		_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(_body)
	else:
		_body = self
	_body.add_theme_constant_override("separation", 12)
	_build_hero()
	var stats_panel := Kit.panel(16)
	stats_panel.name = "StatsPanel"
	_body.add_child(stats_panel)
	_stats = VBoxContainer.new()
	_stats.add_theme_constant_override("separation", 10)
	stats_panel.add_child(_stats)
	_extras = VBoxContainer.new()
	_extras.name = "Extras"
	_extras.add_theme_constant_override("separation", 12)
	_body.add_child(_extras)
	if not embedded:
		_build_dock()


## Shows one card. before = {"level", "experience", "skills"} from just before training marks what changed.
func show_card(id: String, before: Dictionary = {}) -> void:
	card_id = id
	var card = _store.club.find_card(id)
	if card == null:
		return
	var player: Dictionary = _catalog.find_player(card.player_id)
	var skills: Dictionary = _store.growth.effective_skills(player, card.level, id, _store.club.club_id)
	_show_hero(card, player, skills)
	_show_stats(player, skills, before.get("skills", {}))
	_show_extras(player, card)
	if not embedded:
		_refresh_actions(card, player)
	if before.has("level") and card.level > int(before["level"]):
		_celebrate(int(before["level"]), card.level)
	elif _banner != null:
		_banner.hide()


func skills_of(id: String) -> Dictionary:
	var card = _store.club.find_card(id)
	return {} if card == null else _store.growth.effective_skills(_catalog.find_player(card.player_id), card.level, id, _store.club.club_id)


func snapshot(id: String) -> Dictionary:
	var card = _store.club.find_card(id)
	return {} if card == null else {"level": card.level, "experience": card.experience, "skills": skills_of(id)}


## Lineup slot this card can fill: its own position when that position starts (RP never starts).
func lineup_position(id: String) -> String:
	var card = _store.club.find_card(id)
	if card == null:
		return ""
	var position := str(_catalog.find_player(card.player_id).get("position", ""))
	var slots: PackedStringArray = _store.club.batting_order()
	slots.append(_store.club.pitcher_position)
	return position if position in slots else ""


func is_starter(id: String) -> bool:
	var position := lineup_position(id)
	return not position.is_empty() and _store.club.starter_id(position) == id


func set_status(text: String) -> void:
	if _status != null:
		_status.text = text


func _build_hero() -> void:
	var hero := PanelContainer.new()
	hero.name = "Hero"
	var style := Kit.glass(22, 14)
	hero.add_theme_stylebox_override("panel", style)
	_body.add_child(hero)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	hero.add_child(row)
	_hero_slot = Control.new()
	_hero_slot.name = "HeroArt"
	_hero_slot.custom_minimum_size = _hero_size()
	_hero_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_hero_slot)
	_identity = VBoxContainer.new()
	_identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_identity.alignment = BoxContainer.ALIGNMENT_CENTER
	_identity.add_theme_constant_override("separation", 6)
	row.add_child(_identity)


func _hero_size() -> Vector2:
	var screen := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(720, 1280)
	var share: Array = HERO_SHARE[embedded]
	var content := minf(screen.x, Tokens.MAX_WIDTH) - 52.0
	var height := minf(clampf(screen.y * share[0], share[1], share[2]), content * 0.5 / 0.75)
	return Vector2(roundf(height * 0.75), roundf(height))


func _show_hero(card, player: Dictionary, skills: Dictionary) -> void:
	var grade := Kit.grade_key(player)
	var palette: Dictionary = Kit.GRADES[grade]
	var style: StyleBoxFlat = (_hero_slot.get_parent().get_parent() as PanelContainer).get_theme_stylebox("panel")
	style.border_color = palette["rim"]
	style.bg_color = Color(palette["deep"], 0.92)
	for child in _hero_slot.get_children():
		_hero_slot.remove_child(child)
		child.queue_free()
	var glow := TextureRect.new()
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(palette["rim"], 0.55), Color(palette["glow"], 0.0)])
	var light := GradientTexture2D.new()
	light.gradient = gradient
	light.fill = GradientTexture2D.FILL_RADIAL
	light.fill_from = Vector2(0.5, 0.45)
	light.fill_to = Vector2(0.5, 0.0)
	glow.texture = light
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hero_slot.add_child(glow)
	var framed := Approved.framed_portrait(CardView.portrait(player), grade, int(_hero_slot.custom_minimum_size.y))
	framed.name = "Frame"
	framed.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	framed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hero_slot.add_child(framed)
	for child in _identity.get_children():
		_identity.remove_child(child)
		child.queue_free()
	_banner = Kit.label("", 26, Tokens.GOLD, true)
	_banner.name = "LevelUp"
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_constant_override("outline_size", 7)
	_banner.add_theme_color_override("font_outline_color", Color("#6b3500"))
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.32, 0.17, 0.0, 0.9)
	plate.border_color = Tokens.GOLD
	plate.set_border_width_all(2)
	plate.set_corner_radius_all(16)
	plate.content_margin_top = 4
	plate.content_margin_bottom = 4
	_banner.add_theme_stylebox_override("normal", plate)
	_banner.hide()
	_identity.add_child(_banner)
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 6)
	_identity.add_child(chips)
	var grade_text := tr("Signature") if grade == "SIG" else tr("Grade %s") % grade
	chips.add_child(_chip(grade_text, palette["rim"], Color("#0b1222")))
	chips.add_child(_chip(str(player.get("position", "")), Color("#2c5fa8"), Color.WHITE))
	chips.add_child(_chip(tr("Pitcher") if player.get("role") == "pitcher" else tr("Batter"), Color("#173764"), Color("#cfe2ff")))
	if is_starter(card.card_instance_id):
		chips.add_child(_chip(tr("Starter"), Tokens.GOLD, Color("#2a1600")))
	var title := Kit.label(tr(str(player.get("name", ""))), 34, Color.WHITE, true)
	title.name = "PlayerName"
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_constant_override("outline_size", 6)
	_identity.add_child(title)
	var rating := HBoxContainer.new()
	rating.add_theme_constant_override("separation", 10)
	_identity.add_child(rating)
	var number := Kit.label(str(Kit.ovr(skills)), 72, Tokens.GOLD, true)
	number.name = "Overall"
	number.add_theme_constant_override("outline_size", 10)
	number.add_theme_color_override("font_outline_color", Color("#4a2600"))
	rating.add_child(number)
	var caption := VBoxContainer.new()
	caption.alignment = BoxContainer.ALIGNMENT_CENTER
	caption.add_theme_constant_override("separation", -4)
	caption.add_child(Kit.label("OVR", 24, Color("#ffe9b8"), true))
	caption.add_child(Kit.label(tr("Overall"), 16, Tokens.MUTED))
	rating.add_child(caption)
	var level_row := HBoxContainer.new()
	level_row.add_theme_constant_override("separation", 6)
	_identity.add_child(level_row)
	var level_label := Kit.label("Lv %d" % card.level, 26, Color.WHITE, true)
	level_label.name = "Level"
	level_row.add_child(level_label)
	level_row.add_child(Kit.label("/ %d" % _store.growth.max_level, 20, Tokens.MUTED))
	if not embedded:
		var progress: Dictionary = _store.growth.progress(card.level, card.experience)
		var bar := TextureProgressBar.new()
		bar.name = "XpBar"
		Approved.gauge(bar)
		bar.custom_minimum_size.y = 22
		bar.value = float(progress["fraction"]) * 100.0
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.accessibility_name = tr("XP progress")
		_identity.add_child(bar)
		var remaining := tr("MAX LEVEL") if card.level >= _store.growth.max_level else tr("%d XP to next level") % progress["remaining"]
		_identity.add_child(Kit.label("%d XP · %s" % [card.experience, remaining], 17, Color("#d9e8ff")))
	var copies := _copies(card.player_id)
	var meta: String = tr("Owned %d") % copies + " · #" + card.card_instance_id.right(6)
	_identity.add_child(Kit.label(meta, 16, Tokens.MUTED))


func _show_stats(player: Dictionary, skills: Dictionary, before: Dictionary) -> void:
	for child in _stats.get_children():
		_stats.remove_child(child)
		child.queue_free()
	var heading := HBoxContainer.new()
	_stats.add_child(heading)
	var title := Kit.label(tr("Abilities"), 24, Color.WHITE, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	var legend := Kit.label(tr("Base + bonus"), 16, Tokens.MUTED)
	heading.add_child(legend)
	var grid := GridContainer.new()
	grid.name = "StatRows"
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_stats.add_child(grid)
	var tint := Color("#ff8a5c") if player.get("role") == "pitcher" else Color("#4fb2ff")
	for skill in skills:
		var base := int(player["skills"].get(skill, skills[skill]))
		var value := int(skills[skill])
		var name_label := Kit.label(Kit.skill_name(skill), 20, Color("#dbe9ff"), true)
		name_label.custom_minimum_size.x = 88
		grid.add_child(name_label)
		var bar := Kit.StatBar.new()
		bar.name = "Bar_" + str(skill)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size.y = 24
		bar.show_values(base, value, 100.0, tint)
		grid.add_child(bar)
		var number := Kit.label(str(value), 26, Color.WHITE, true)
		number.name = "Value_" + str(skill)
		number.custom_minimum_size.x = 44
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(number)
		var note := "%d +%d" % [base, value - base]
		var note_color := Tokens.MUTED
		if before.has(skill) and value != int(before[skill]):
			note = "%d → %d" % [int(before[skill]), value]
			note_color = Kit.UP
		var detail := Kit.label(note, 16, note_color, note_color == Kit.UP)
		detail.name = "Delta_" + str(skill)
		detail.custom_minimum_size.x = 76
		grid.add_child(detail)


func _show_extras(player: Dictionary, card) -> void:
	var id: String = card.card_instance_id
	for child in _extras.get_children():
		_extras.remove_child(child)
		child.queue_free()
	_extras.add_child(_info_panel("GrowthPanel", tr("Growth preview"), GROWTH_ICON, _growth_rows(player, card)))
	var rows: Array = []
	var ability := Traits.describe(player)
	if not ability.is_empty():
		rows.append([tr("Trait"), str(ability["name"]), "%s +%d" % [Kit.skill_name(ability["skill"]), int(ability["bonus"])], Color("#9fd4ff")])
	var signature: Variant = player.get("signature")
	if signature is Dictionary and signature.has("name"):
		rows.append([tr("Signature skill"), str(signature["name"]),
			"%s +%d" % [Kit.skill_name(signature.get("skill", "")), int(signature.get("bonus", 0))], Kit.GRADES["SIG"]["rim"]])
	if not rows.is_empty():
		_extras.add_child(_info_panel("SkillsPanel", tr("Skills"), SKILL_ICON, rows))
	var equipment: Dictionary = _store.equipment_snapshot()
	var gear: Array = []
	var equipped: Dictionary = equipment.get("equipped", {})
	for item in equipment.get("items", []):
		if equipped.get(item.get("id", ""), "") != id:
			continue
		var slot := str(item.get("slot", ""))
		var grade_index := Equipment.GRADES.find(str(item.get("grade", "")))
		var bonus := Equipment.base_bonus(str(item["grade"])) + Equipment.upgrade_bonus(int(item.get("upgrade", 0)))
		var skill: String = Equipment.SLOTS.get(slot, {}).get("skill", "")
		var grade_name: String = EquipmentNames.GRADES[grade_index] if grade_index >= 0 else str(item.get("grade", ""))
		var tint := Color("#" + EquipmentNames.COLORS[grade_index]) if grade_index >= 0 else Color.WHITE
		gear.append([EquipmentNames.NAMES.get(slot, slot), "%s +%d" % [grade_name, int(item.get("upgrade", 0))],
			"%s +%d" % [Kit.skill_name(skill), bonus], tint])
	if not gear.is_empty():
		_extras.add_child(_info_panel("EquipmentPanel", tr("Equipped gear"), EQUIPMENT_ICON, gear))


## What the next level and the level cap add, read from the growth rules (display only).
func _growth_rows(player: Dictionary, card) -> Array:
	var growth = _store.growth
	var id: String = card.card_instance_id
	var now: Dictionary = growth.effective_skills(player, card.level, id, _store.club.club_id)
	if card.level >= growth.max_level:
		return [["Lv %d" % card.level, tr("MAX LEVEL"), tr("Growth complete"), Tokens.GOLD]]
	var remaining: int = growth.progress(card.level, card.experience)["remaining"]
	var rows: Array = [["Lv %d" % (card.level + 1), tr("%d XP needed") % remaining,
		_gains(now, growth.effective_skills(player, card.level + 1, id, _store.club.club_id)), Color.WHITE]]
	if card.level + 1 < growth.max_level:
		rows.append(["Lv %d" % growth.max_level, tr("MAX LEVEL"),
			_gains(now, growth.effective_skills(player, growth.max_level, id, _store.club.club_id)), Tokens.GOLD])
	return rows


func _gains(now: Dictionary, later: Dictionary) -> String:
	var parts := PackedStringArray()
	for skill in later:
		var gain := int(later[skill]) - int(now.get(skill, later[skill]))
		if gain > 0:
			parts.append("%s +%d" % [Kit.skill_name(skill), gain])
	return tr("No ability change") if parts.is_empty() else " · ".join(parts)


func _info_panel(id: String, heading: String, icon: Texture2D, rows: Array) -> PanelContainer:
	var panel := Kit.panel(16)
	panel.name = id
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	column.add_child(top)
	var art := TextureRect.new()
	art.texture = icon
	art.custom_minimum_size = Vector2(34, 34)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(art)
	top.add_child(Kit.label(heading, 22, Color.WHITE, true))
	for row in rows:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		column.add_child(line)
		var kind := Kit.label(str(row[0]), 17, Tokens.MUTED)
		kind.custom_minimum_size.x = 120
		line.add_child(kind)
		var title := Kit.label(str(row[1]), 20, row[3], true)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.add_child(title)
		var effect := Kit.label(str(row[2]), 19, Kit.UP, true)
		line.add_child(effect)
	return panel


func _build_dock() -> void:
	var dock := PanelContainer.new()
	dock.name = "DetailDock"
	dock.add_theme_stylebox_override("panel", Kit.glass(22, 10))
	add_child(dock)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	dock.add_child(column)
	_status = Kit.label("", 18, Color("#e2eeff"))
	_status.name = "DetailStatus"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	column.add_child(buttons)
	_lineup = Kit.action(tr("Set as starter"), "Menu", ROSTER_ICON)
	_lineup.name = "AssignStarter"
	_lineup.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lineup.pressed.connect(func() -> void:
		if not _lineup.disabled:
			lineup_requested.emit(card_id))
	buttons.add_child(_lineup)
	_train = Kit.action(tr("Train"), "Active", GROWTH_ICON)
	_train.name = "DetailTrain"
	_train.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_train.pressed.connect(_on_train)
	buttons.add_child(_train)


func _refresh_actions(card, _player: Dictionary) -> void:
	var position := lineup_position(card.card_instance_id)
	var starting := is_starter(card.card_instance_id)
	_lineup.disabled = position.is_empty() or starting
	_lineup.set_title(tr("In lineup") if starting else (tr("Not a starting slot") if position.is_empty() else tr("Set as starter")))
	var cost: int = _store.economy.training_cost
	var maxed: bool = card.level >= _store.growth.max_level
	_train.disabled = _training or maxed or _store.gold() < cost
	_train.set_title(tr("MAX LEVEL") if maxed else tr("Train"))
	if _status.text.is_empty() or not _status.has_meta("result"):
		_status.text = _price_line(card.card_instance_id)


func _price_line(id: String) -> String:
	var card = _store.club.find_card(id)
	var cost: int = _store.economy.training_cost
	var line := tr("Training %s GOLD · Owned %s GOLD · +%d XP") % [Tokens.grouped(cost), Tokens.grouped(_store.gold()),
		_store.facility_training_xp(id)]
	if card != null and card.level < _store.growth.max_level and _store.gold() < cost:
		line += "\n" + tr("Not enough GOLD for training.")
	return line


func _on_train() -> void:
	if _train.disabled or _training or card_id.is_empty():
		return
	_training = true
	_train.disabled = true
	var before := snapshot(card_id)
	if _store.train_card(card_id):
		var award: Dictionary = _store.last_training
		var text := tr("+%d XP · Saved") % award["xp"]
		if award["level"] > award["old_level"]:
			text += tr(" · LEVEL UP %d → %d") % [award["old_level"], award["level"]]
		_status.set_meta("result", true)
		_status.text = text + "\n" + _price_line(card_id)
		show_card(card_id, before)
		trained.emit(award)
	else:
		_status.text = Presentation.status(_store.status)
	_release.call_deferred()


func _release() -> void:
	if is_queued_for_deletion():
		return
	_training = false
	_status.remove_meta("result")
	var card = _store.club.find_card(card_id)
	if card != null:
		var keep := _status.text
		_refresh_actions(card, {})
		_status.text = keep


## Level-up feedback: sound cue, gold banner and a short pop on the hero, honouring the effects option.
func _celebrate(from: int, to: int) -> void:
	var presentation := Presentation.current()
	if presentation != null:
		presentation.play("level")
	_banner.text = tr("LEVEL UP!  Lv %d → %d") % [from, to]
	_banner.show()
	if presentation == null or presentation.options.get("effects", true):
		_hero_slot.pivot_offset = _hero_slot.size * 0.5
		_hero_slot.scale = Vector2(1.12, 1.12)
		_hero_slot.modulate = Color("#fff1bd")
		var tween := create_tween().set_parallel()
		tween.tween_property(_hero_slot, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(_hero_slot, "modulate", Color.WHITE, 0.6)
		_banner.modulate = Color(1, 1, 1, 0)
		tween.tween_property(_banner, "modulate", Color.WHITE, 0.25)


func _copies(player_id: String) -> int:
	var count := 0
	for id in _store.club.card_ids():
		if _store.club.find_card(id).player_id == player_id:
			count += 1
	return count


func _chip(text: String, fill: Color, ink: Color) -> Label:
	var chip := Kit.label(text, 17, ink, true)
	chip.add_theme_constant_override("outline_size", 0)
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = fill.lightened(0.35)
	style.set_border_width_all(1)
	style.set_corner_radius_all(14)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	chip.add_theme_stylebox_override("normal", style)
	return chip
