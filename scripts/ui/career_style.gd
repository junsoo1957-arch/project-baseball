extends RefCounted
## PB-UI-006: flat navy-white look for the player-career screens. Plain colours, no textures, borders or gloss.
## Builders only make controls; the career screen decides what they show and what they do.

const Rig = preload("res://scripts/ui/characters/ball_player_rig.gd")
const FONT = preload("res://assets/fonts/diamond_sans_korean.otf")

const NAVY := Color("#10213f")
const NAVY_SOFT := Color("#1b3260")
const PAGE := Color("#eef1f6")
const CARD := Color("#ffffff")
const TILE := Color("#f1f4f9")
const TILE_HOVER := Color("#e6ecf5")
const TILE_PRESSED := Color("#d9e1ee")
const INK := Color("#14223b")
const MUTED := Color("#66748b")
const ON_NAVY := Color("#ffffff")
const ON_NAVY_MUTED := Color("#a9b7cf")
const ACCENT := Color("#3d8bfd")
const GOOD := Color("#3fb37f")
const BAD := Color("#d9534f")
## Provisional values (growth, contract and pay figures still under review) carry this tag colour.
const HOLD := Color("#fdf0d5")
const HOLD_INK := Color("#8a5a00")
const SKILL_MAX := 100.0

static var _bold: FontVariation


static func bold() -> FontVariation:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = FONT
		_bold.variation_embolden = 0.65
	return _bold


static func flat(color: Color, radius := 18, pad_x := 22, pad_y := 18) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	style.anti_aliasing = true
	return style


static func label(parent: Control, text: String, size: int, color := INK, strong := false) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if strong:
		label.add_theme_font_override("font", bold())
	parent.add_child(label)
	return label


## A white card holding a vertical column; returns the column.
static func card(parent: Control, color := CARD, separation := 12) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", flat(color, 20, 24, 22))
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", separation)
	panel.add_child(column)
	return column


## Primary (navy), Secondary (light tile) or Ghost (text on navy) button. Caption only, centred.
static func button(parent: Control, caption: String, action: Callable, id: String, tone := "Primary",
		height := 84) -> Button:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.custom_minimum_size.y = height
	paint(button, tone)
	parent.add_child(button)
	button.pressed.connect(action)
	return button


## Applies a button tone to an existing button (also used for dialog buttons).
static func paint(button: Button, tone := "Primary") -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = maxf(button.custom_minimum_size.y, 58)
	button.add_theme_font_size_override("font_size", 25)
	button.add_theme_font_override("font", bold())
	var colors: Array = {"Primary": [NAVY_SOFT, NAVY, Color("#2a4677"), ON_NAVY],
		"Secondary": [TILE, TILE_HOVER, TILE_PRESSED, NAVY],
		"Ghost": [Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.08), Color(1, 1, 1, 0.16), ON_NAVY],
		"Light": [Color(1, 1, 1, 0.94), Color(1, 1, 1, 1), Color("#e3e9f3"), NAVY]}[tone]
	for state in ["normal", "hover", "pressed", "disabled"]:
		var index := {"normal": 0, "hover": 1, "pressed": 2, "disabled": 0}[state] as int
		button.add_theme_stylebox_override(state, flat(colors[index], 16, 18, 10))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, colors[3])
	button.add_theme_color_override("font_disabled_color", Color(colors[3], 0.4))


## A tile button with a title and one detail line (training choices, menu rows).
static func tile(parent: Control, title: String, detail: String, action: Callable, id: String,
		tint := TILE, height := 112) -> Button:
	var button := Button.new()
	button.name = id
	button.custom_minimum_size.y = height
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_stylebox_override("normal", flat(tint, 16))
	button.add_theme_stylebox_override("hover", flat(tint.darkened(0.04), 16))
	button.add_theme_stylebox_override("pressed", flat(tint.darkened(0.09), 16))
	button.add_theme_stylebox_override("disabled", flat(tint, 16))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	parent.add_child(button)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 20
	column.offset_right = -16
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 4)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(column)
	label(column, title, 25, INK, true).mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not detail.is_empty():
		label(column, detail, 19, MUTED).mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.pressed.connect(action)
	return button


## A small rounded tag.
static func chip(parent: Control, text: String, color := Color(1, 1, 1, 0.14), ink := ON_NAVY) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", flat(color, 13, 14, 5))
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(panel)
	label(panel, text, 19, ink, true).autowrap_mode = TextServer.AUTOWRAP_OFF
	return panel


## Name, a bar out of SKILL_MAX and the value, on one row.
static func meter(parent: Control, name: String, value: float, ink := ON_NAVY, track := Color(1, 1, 1, 0.16),
		fill := ACCENT, maximum := SKILL_MAX) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	var caption := label(row, name, 21, Color(ink, 0.78))
	caption.custom_minimum_size.x = 84
	caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	var bar := Bar.new()
	bar.ratio = clampf(value / maximum, 0.0, 1.0)
	bar.track = track
	bar.fill = fill
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.custom_minimum_size.y = 10
	row.add_child(bar)
	var number := label(row, str(int(value)), 27, ink, true)
	number.custom_minimum_size.x = 46
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.autowrap_mode = TextServer.AUTOWRAP_OFF
	return row


## A row of big numbers with small captions: [[caption, value], ...].
static func stats(parent: Control, items: Array, ink := INK, muted := MUTED) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	for item in items:
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)
		row.add_child(cell)
		var value := label(cell, shown(item[1]), 31, ink, true)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		var caption := label(cell, item[0], 18, muted)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	return row


## Whole numbers read from JSON arrive as floats; show them without ".0".
static func shown(value: Variant) -> String:
	if value is float and is_equal_approx(value, roundf(value)):
		return str(int(value))
	return str(value)


## A clipped stage with one standing rig character whose feet sit on the stage's bottom edge.
static func figure(parent: Control, role: String, skin: String, kit: Dictionary, height_ratio := 0.96,
		expression := "", facing := 1.0) -> Rig:
	var stage := Control.new()
	stage.clip_contents = true
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(stage)
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rig := Rig.new()
	stage.add_child(rig)
	rig.setup(role, skin, kit, "close")
	rig.pose("front/idle", 0.0)
	if not expression.is_empty() and rig.has_expression(expression):
		rig.set_expression(expression)
	var arrange := func():
		rig.place(Vector2(stage.size.x * 0.5, stage.size.y), stage.size.y * height_ratio, facing)
	stage.resized.connect(arrange)
	arrange.call()
	return rig


## Head-and-shoulders crop of a standing rig: the figure is drawn `ratio` times the box height with its head near the
## top edge and its feet hanging below the box, so only the upper body shows.
static func portrait(parent: Control, role: String, skin: String, kit: Dictionary, box: Vector2, ratio := 1.9,
		tint := NAVY_SOFT, expression := "") -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", flat(tint, 18, 0, 0))
	frame.custom_minimum_size = box
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(frame)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(holder)
	var stand := Control.new()
	stand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stand.set_anchors_preset(Control.PRESET_FULL_RECT)
	stand.offset_bottom = box.y * (ratio - 0.92)
	holder.add_child(stand)
	var rig := figure(stand, role, skin, kit, ratio / (ratio + 0.08), expression)
	frame.set_meta("rig", rig)
	return frame


## Tag for a number that is still a review value, not a release value.
static func provisional(parent: Control, text: String) -> PanelContainer:
	var tag := chip(parent, text, HOLD, HOLD_INK)
	tag.name = "Provisional"
	return tag


## Flat look for text fields, number boxes and drop-downs.
static func field(control: Control) -> void:
	var target: Control = control.get_line_edit() if control is SpinBox else control
	for state in ["normal", "focus", "hover", "pressed", "read_only", "disabled"]:
		var box := flat(TILE if state != "focus" else Color("#e6eefb"), 14, 18, 10)
		target.add_theme_stylebox_override(state, box)
	target.add_theme_font_size_override("font_size", 25)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		target.add_theme_color_override(key, INK)
	target.add_theme_color_override("font_placeholder_color", MUTED)
	target.add_theme_color_override("caret_color", ACCENT)
	control.custom_minimum_size.y = 66


## A strip of day cells: [[title, caption, state]] with state "done", "now" or "next".
static func timeline(parent: Control, items: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	for item in items:
		var state: String = item[2]
		var tint: Color = {"done": TILE, "now": NAVY, "next": Color("#e3ebf8")}[state]
		var ink: Color = ON_NAVY if state == "now" else (MUTED if state == "done" else INK)
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel", flat(tint, 12, 2, 9))
		row.add_child(cell)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 0)
		cell.add_child(column)
		for part in [[item[0], 21, true], [item[1], 16, false]]:
			var text := label(column, part[0], part[1], ink, part[2])
			text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			text.autowrap_mode = TextServer.AUTOWRAP_OFF
	return row


## Signed change for before/after values, coloured by direction.
static func change(parent: Control, before: int, after: int, size := 21) -> Label:
	var delta := after - before
	var color := GOOD if delta > 0 else (BAD if delta < 0 else MUTED)
	var text := label(parent, "%d → %d  (%+d)" % [before, after, delta] if delta != 0 else "변동 없음", size, color, true)
	text.autowrap_mode = TextServer.AUTOWRAP_OFF
	return text


## Vertical fade from `top` to `bottom`, for laying over photographs.
static func fade(parent: Control, top: Color, bottom: Color, offset := 0.0) -> TextureRect:
	var gradient := Gradient.new()
	gradient.set_color(0, top)
	gradient.set_color(1, bottom)
	gradient.set_offset(0, offset)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(0, 1)
	texture.width = 4
	texture.height = 256
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(rect)
	return rect


## A photograph filling its parent.
static func backdrop(parent: Control, texture: Texture2D, tint := Color.WHITE) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.modulate = tint
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(rect)
	return rect


class Bar extends Control:
	var ratio := 0.0
	var track := Color(1, 1, 1, 0.16)
	var fill := Color("#3d8bfd")

	func _draw() -> void:
		var radius := size.y * 0.5
		draw_style_box(_box(track, radius), Rect2(Vector2.ZERO, size))
		if ratio > 0.0:
			draw_style_box(_box(fill, radius), Rect2(Vector2.ZERO, Vector2(maxf(size.y, size.x * ratio), size.y)))

	func _box(color: Color, radius: float) -> StyleBoxFlat:
		var box := StyleBoxFlat.new()
		box.bg_color = color
		box.set_corner_radius_all(int(radius))
		box.anti_aliasing = true
		return box
