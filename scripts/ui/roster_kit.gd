extends RefCounted
## Shared player-management presentation on the lobby design tokens. No game rules live here.

const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Action := preload("res://scripts/ui/lobby_action.gd")
const BACK_ICON := preload("res://art/r5/icons/back.png")
const GOLD_ICON := preload("res://assets/ui/approved/icons/gold.png")
const GRADE_ORDER := ["C", "B", "A", "S", "SIG"]
## Rim, glow (top of the card) and deep (bottom of the card) colours for each grade.
const GRADES := {
	"C": {"rim": Color("#d39465"), "glow": Color("#6f4a33"), "deep": Color("#1d1512")},
	"B": {"rim": Color("#d5e1ef"), "glow": Color("#4d6585"), "deep": Color("#111d2e")},
	"A": {"rim": Color("#c29bff"), "glow": Color("#5b2fb5"), "deep": Color("#170e33")},
	"S": {"rim": Color("#ffd666"), "glow": Color("#b8720c"), "deep": Color("#2a1b06")},
	"SIG": {"rim": Color("#86e8ff"), "glow": Color("#1f6fe0"), "deep": Color("#08183a")},
}
const UP := Color("#6ff0a4")


static func grade_key(player: Dictionary) -> String:
	if str(player.get("player_id", "")).begins_with("signature-"):
		return "SIG"
	var grade := str(player.get("grade", "C"))
	return grade if GRADES.has(grade) else "C"


static func grade_rank(player: Dictionary) -> int:
	return GRADE_ORDER.find(grade_key(player))


## Display-only overall rating: the rounded mean of the applied skills.
static func ovr(skills: Dictionary) -> int:
	if skills.is_empty():
		return 0
	var total := 0.0
	for value in skills.values():
		total += float(value)
	return roundi(total / skills.size())


static func phrase(key: String) -> String:
	return str(TranslationServer.translate(key))


static func skill_name(key: Variant) -> String:
	return phrase(str(key).capitalize())


## Labels keep their full width by default; callers that expand a label opt into ellipsis.
static func label(text: String, font_size: int, color := Color.WHITE, bold := false) -> Label:
	var item := Label.new()
	item.text = text
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", color)
	item.add_theme_color_override("font_outline_color", Tokens.INK)
	item.add_theme_constant_override("outline_size", 4)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if bold:
		item.add_theme_font_override("font", Tokens.title_font(item.get_theme_default_font()))
	return item


static func glass(radius := 18, padding := 14) -> StyleBoxFlat:
	var style := Tokens.panel(Color(0.03, 0.09, 0.2, 0.86), Color("#3f6fae"), radius)
	style.shadow_color = Color(0, 0, 0, 0.32)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0, 3)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, padding)
	return style


static func panel(padding := 14) -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", glass(18, padding))
	return box


static func backdrop() -> TextureRect:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gradient.colors = PackedColorArray([Color(0.03, 0.08, 0.18), Color(0.05, 0.15, 0.32), Color(0.02, 0.06, 0.14)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2(0, 1)
	var view := TextureRect.new()
	view.name = "Backdrop"
	view.texture = texture
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return view


## Lobby-style action button; tone is a Tokens.SKINS key ("Active" is the gold call to action).
static func action(title: String, tone := "Menu", icon: Texture2D = null) -> Button:
	var button: Button = Action.new()
	button.layout = "action"
	button.tone = tone
	button.title = title
	button.artwork = icon
	button.custom_minimum_size.y = Tokens.TARGET
	return button


## Screen title bar: back arrow, bold title and a slot on the right for chips.
static func header(title_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Header"
	row.add_theme_constant_override("separation", 10)
	row.custom_minimum_size.y = Tokens.TARGET
	var back := Button.new()
	back.name = "Back"
	back.flat = true
	back.icon = BACK_ICON
	back.expand_icon = true
	back.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.custom_minimum_size = Vector2(Tokens.TARGET, Tokens.TARGET)
	back.add_theme_constant_override("icon_max_width", 44)
	back.accessibility_name = phrase("BACK TO MAIN")
	back.tooltip_text = back.accessibility_name
	row.add_child(back)
	var title := label(title_text, 32, Color.WHITE, true)
	title.name = "Title"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_constant_override("outline_size", 6)
	row.add_child(title)
	return row


## Gold pill showing a value next to the approved coin icon.
static func gold_chip() -> PanelContainer:
	var chip := PanelContainer.new()
	var style := glass(24, 8)
	style.border_color = Color("#b08a3e")
	chip.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	chip.add_child(row)
	var coin := TextureRect.new()
	coin.texture = GOLD_ICON
	coin.custom_minimum_size = Vector2(34, 34)
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(coin)
	var amount := label("—", 22, Color(1, 0.88, 0.55), true)
	amount.name = "Amount"
	row.add_child(amount)
	return chip


static func style_option(control: OptionButton) -> void:
	control.custom_minimum_size.y = 56
	control.add_theme_font_size_override("font_size", 19)
	control.add_theme_stylebox_override("normal", glass(16, 10))
	var hover := glass(16, 10)
	hover.border_color = Color("#7fb2ef")
	control.add_theme_stylebox_override("hover", hover)
	control.add_theme_stylebox_override("pressed", hover)
	control.add_theme_stylebox_override("focus", hover)


## Rounded toggle chip; the pressed state is filled gold.
static func style_chip(control: Button, accent := Color("#ffd977")) -> void:
	control.toggle_mode = true
	control.custom_minimum_size = Vector2(maxf(control.custom_minimum_size.x, 64), 56)
	control.add_theme_font_size_override("font_size", 19)
	var normal := glass(28, 12)
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6
	var active := normal.duplicate() as StyleBoxFlat
	active.bg_color = accent.darkened(0.15)
	active.border_color = accent.lightened(0.35)
	for state in ["normal", "hover", "focus"]:
		control.add_theme_stylebox_override(state, normal)
	for state in ["pressed", "hover_pressed"]:
		control.add_theme_stylebox_override(state, active)
	control.add_theme_color_override("font_pressed_color", Color("#1c1203"))
	control.add_theme_color_override("font_hover_pressed_color", Color("#1c1203"))


## Horizontal skill gauge: applied value with the growth/equipment bonus in a brighter segment.
class StatBar extends Control:
	var value := 0.0
	var base := 0.0
	var maximum := 100.0
	var tint := Color("#4fb2ff")

	func _init() -> void:
		custom_minimum_size = Vector2(80, 18)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func show_values(base_value: float, applied: float, top := 100.0, color := Color("#4fb2ff")) -> void:
		base = base_value
		value = applied
		maximum = maxf(top, 1.0)
		tint = color
		queue_redraw()

	func _draw() -> void:
		if size.x < 8.0 or size.y < 4.0:
			return
		var height := minf(size.y, 18.0)
		var track := Rect2(0, (size.y - height) * 0.5, size.x, height)
		draw_colored_polygon(Tokens.rounded(track, _cap(track)), Color(0.01, 0.04, 0.1, 0.9))
		var base_width := track.size.x * clampf(minf(base, value) / maximum, 0.0, 1.0)
		var full_width := track.size.x * clampf(value / maximum, 0.0, 1.0)
		if full_width > 2.0:
			var boosted := Rect2(track.position, Vector2(full_width, height))
			draw_colored_polygon(Tokens.rounded(boosted, _cap(boosted)), Tokens.GOLD)
		if base_width > 2.0:
			var core := Rect2(track.position, Vector2(base_width, height))
			draw_colored_polygon(Tokens.rounded(core, _cap(core)), tint)
			var shine := Rect2(core.position + Vector2(2, 2), Vector2(maxf(core.size.x - 4, 1), height * 0.35))
			if shine.size.x > 4.0:
				draw_colored_polygon(Tokens.rounded(shine, minf(height * 0.2, _cap(shine))), Color(1, 1, 1, 0.22))
		var rim := Tokens.rounded(track, _cap(track))
		rim.append(rim[0])
		draw_polyline(rim, Color("#3f6fae"), 1.5, true)

	## Corner radius just under half the short side, so a rounded outline never repeats a vertex.
	func _cap(rect: Rect2) -> float:
		return maxf(minf(rect.size.x, rect.size.y) * 0.5 - 0.5, 0.5)


## Full-screen layer over owner with the backdrop and screen margins; returns the margin container.
static func overlay(owner: Control, id := "DetailLayer") -> MarginContainer:
	var layer := Control.new()
	layer.name = id
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	owner.add_child(layer)
	layer.add_child(backdrop())
	var margins := MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margins.add_theme_constant_override("margin_top", 10)
	margins.add_theme_constant_override("margin_bottom", 12)
	layer.add_child(margins)
	cap_width(margins)
	return margins


## Keeps a margin container's content within Tokens.MAX_WIDTH, centred, like the lobby.
static func cap_width(margins: MarginContainer, edge := Tokens.EDGE) -> void:
	var fit := func() -> void:
		var side := maxi(edge, floori((margins.size.x - Tokens.MAX_WIDTH) * 0.5))
		margins.add_theme_constant_override("margin_left", side)
		margins.add_theme_constant_override("margin_right", side)
	margins.resized.connect(fit)
	fit.call()


## Section title with an optional muted hint on the right.
static func section(title_text: String, hint := "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var bar := ColorRect.new()
	bar.color = Tokens.GOLD
	bar.custom_minimum_size = Vector2(5, 26)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	var title := label(title_text, 24, Color.WHITE, true)
	title.name = "Title"
	row.add_child(title)
	var note := label(hint, 16, Tokens.MUTED)
	note.name = "Hint"
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(note)
	return row
