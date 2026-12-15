extends PanelContainer

const Approved = preload("res://scripts/ui/approved_ui.gd")
const Clubhouse = preload("res://scripts/ui/clubhouse_theme.gd")

const COLORS := {"C": Color("#b7c7da"), "B": Color("#72b5ff"), "A": Color("#ffce77")}
const PORTRAITS := [
	preload("res://assets/cards/portrait_0.webp"), preload("res://assets/cards/portrait_1.webp"),
	preload("res://assets/cards/portrait_2.webp"), preload("res://assets/cards/portrait_3.webp"),
	preload("res://assets/cards/portrait_4.webp"), preload("res://assets/cards/portrait_5.webp"),
]


@export var compact := false
@export var showcase := false
@export var approved_frame := false


static func portrait(player: Dictionary) -> Texture2D:
	var index := posmod(str(player.get("player_id", "")).hash(), 3)
	return PORTRAITS[index + (3 if player.get("role") == "pitcher" else 0)]


static func card_style(accent: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#142842").lerp(accent, 0.095)
	style.border_color = accent
	style.set_border_width_all(2)
	style.border_width_top = 5
	style.set_corner_radius_all(15)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 9
	return style


func show_player(player: Dictionary, level: int, xp: int, fraction: float, note: String = "",
		effective: Dictionary = {}) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var grade: String = player.get("grade", "C")
	var special := str(player.get("player_id", "")).begins_with("signature-")
	var accent: Color = Color("#ff8edb") if special else COLORS.get(grade, Color("#ffdb8c"))
	if special:
		grade = "SIG"
	if showcase:
		_showcase(player, level, xp, fraction, note, effective, accent)
		return
	# PB-UI-007: the small match cards are flat navy tiles; the grade shows in the name colour only.
	add_theme_stylebox_override("panel", Clubhouse.Style.flat(Clubhouse.Style.NAVY_SOFT, 14, 12, 8) if compact else card_style(accent))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	var artwork := TextureRect.new()
	artwork.texture = portrait(player)
	artwork.custom_minimum_size = Vector2(50, 57) if compact else Vector2(94, 98)
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(artwork)
	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(detail)
	var title := _label("%s   %s" % [tr(str(player["name"])), grade], 18 if compact else 25, accent)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail.add_child(title)
	if compact:
		detail.add_child(_label(tr("%s · Lv %d") % [player["position"], level], 16, Color("#d4e3f6")))
		return
	detail.add_child(_label(tr("%s · Lv %d · %d XP") % [player["position"], level, xp], 19, Color("#d4e3f6")))
	var skills := PackedStringArray()
	var values: Dictionary = player["skills"] if effective.is_empty() else effective
	for key in values:
		skills.append("%s %d" % [tr(str(key).capitalize()), values[key]])
	detail.add_child(_label("  ·  ".join(skills), 17, Color("#c1d5ea")))
	var progress := ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size.y = 9
	progress.value = clampf(fraction, 0.0, 1.0) * 100.0
	detail.add_child(progress)
	if not note.is_empty():
		detail.add_child(_label(note, 17, accent))


func _showcase(player: Dictionary, level: int, xp: int, fraction: float, note: String,
		effective: Dictionary, accent: Color) -> void:
	var special := str(player.get("player_id", "")).begins_with("signature-")
	var grade: String = "SIG" if special else player["grade"]
	if not approved_frame:
		add_theme_stylebox_override("panel", card_style(accent) if special else Clubhouse.card(grade))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	add_child(column)
	if approved_frame:
		column.add_child(Approved.framed_portrait(portrait(player), grade, 244))
	else:
		var artwork := TextureRect.new()
		artwork.texture = portrait(player)
		artwork.custom_minimum_size.y = 168
		artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		column.add_child(artwork)
	var title := _label("%s  ·  %s" % ["SIG" if special else player["grade"], tr(str(player["name"]))], 22, accent)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var meta := _label(tr("%s · Lv %d · %d XP") % [player["position"], level, xp], 16, Color("#d4e3f6"))
	meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(meta)
	var stats := PackedStringArray()
	var values: Dictionary = player["skills"] if effective.is_empty() else effective
	for item in values:
		stats.append("%s %d" % [tr(str(item).capitalize()), values[item]])
	var summary := _label("  ·  ".join(stats), 16, Color.WHITE)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(summary)
	if not approved_frame:
		var progress := ProgressBar.new()
		progress.show_percentage = false
		progress.custom_minimum_size.y = 9
		progress.value = clampf(fraction, 0.0, 1.0) * 100.0
		progress.accessibility_name = tr("XP progress")
		column.add_child(progress)
	if not note.is_empty():
		var tag := _label(note, 16, accent)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(tag)


func _label(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
