extends RefCounted
## Shared player-management presentation. No game rules live here.
## PB-UI-008: every builder follows the approved lobby and career look (career_style.gd): flat navy surfaces,
## plain text without outlines, accent blue for the call to action, 64 px touch targets.

const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Style := preload("res://scripts/ui/career_style.gd")
const Action := preload("res://scripts/ui/ui_action.gd")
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
## Page, card, inset tile and hairline colours of the management screens.
const PAGE := Style.NAVY
const SURFACE := Color("#1b3260")
const INSET := Color(1, 1, 1, 0.06)
const LINE := Color(1, 1, 1, 0.1)
const MUTED := Style.ON_NAVY_MUTED
const VALUE := Color("#ffd977")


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
	item.add_theme_constant_override("outline_size", 0)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if bold:
		item.add_theme_font_override("font", Style.bold())
	return item


## Flat navy card with a hairline edge (the lobby menu surface).
static func glass(radius := 18, padding := 14) -> StyleBoxFlat:
	var style := Style.flat(SURFACE, radius, padding, padding)
	style.border_color = LINE
	style.set_border_width_all(1)
	return style


## Recessed row inside a card (list rows, table lines, tiles).
static func inset(radius := 14, padding := 12, tint := INSET) -> StyleBoxFlat:
	return Style.flat(tint, radius, padding, padding)


static func panel(padding := 14) -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", glass(18, padding))
	return box


static func backdrop() -> TextureRect:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	gradient.colors = PackedColorArray([PAGE.lightened(0.03), PAGE.darkened(0.22)])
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


## Flat action button; tone is a ui_action.gd TONES key ("Active" is the accent call to action).
static func action(title: String, tone := "Menu", icon: Texture2D = null) -> Button:
	var button: Button = Action.new()
	button.layout = "action"
	button.tone = tone
	button.title = title
	button.artwork = icon
	button.custom_minimum_size.y = Tokens.TARGET
	return button


## Plain Button in an action tone, for screens that set its text directly.
static func paint(button: Button, tone := "Menu", height := 64.0) -> Button:
	var colors: Array = Action.TONES.get(tone, Action.TONES["Menu"])
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = maxf(button.custom_minimum_size.y, height)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.add_theme_font_override("font", Style.bold())
	button.add_theme_font_size_override("font_size", 21)
	var fill: Color = colors[0]
	for state in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		var tint: Color = {"normal": fill, "hover": fill.lightened(0.06), "pressed": fill.darkened(0.16),
			"hover_pressed": fill.darkened(0.16), "disabled": Color(fill, fill.a * 0.4)}[state]
		var box := Style.flat(tint, 18, 16, 8)
		if tone in ["Menu", "Glass"]:
			box.border_color = LINE
			box.set_border_width_all(1)
		button.add_theme_stylebox_override(state, box)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(key, colors[1])
	button.add_theme_color_override("font_disabled_color", Color(colors[1], 0.45))
	button.add_theme_constant_override("outline_size", 0)
	return button


## Screen title bar: back arrow, bold title and a slot on the right for chips.
static func header(title_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Header"
	row.add_theme_constant_override("separation", 10)
	row.custom_minimum_size.y = Tokens.TARGET
	var back := Button.new()
	back.name = "Back"
	back_button(back)
	row.add_child(back)
	var title := label(title_text, 30, Color.WHITE, true)
	title.name = "Title"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(title)
	return row


## Square icon-only back button (64 px) on a translucent tile.
static func back_button(back: Button) -> void:
	back.text = ""
	back.focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed", "focus"]:
		var tint := {"normal": 0.08, "hover": 0.12, "pressed": 0.18, "focus": 0.08}[state] as float
		back.add_theme_stylebox_override(state, Style.flat(Color(1, 1, 1, tint), 20, 8, 8))
	back.icon = BACK_ICON
	back.expand_icon = true
	back.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.custom_minimum_size = Vector2(Tokens.TARGET, Tokens.TARGET)
	back.add_theme_constant_override("icon_max_width", 36)
	back.accessibility_name = phrase("BACK TO MAIN")
	back.tooltip_text = back.accessibility_name


## Applies the kit text look to an existing label (scene-built screens).
static func text(item: Label, font_size: int, color := Color.WHITE, bold := false) -> void:
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", color)
	item.add_theme_constant_override("outline_size", 0)
	if bold:
		item.add_theme_font_override("font", Style.bold())


## Flat progress bar look for an existing ProgressBar.
static func style_progress(bar: ProgressBar, fill := Style.ACCENT) -> void:
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", Style.flat(Color(1, 1, 1, 0.12), 8, 0, 0))
	bar.add_theme_stylebox_override("fill", Style.flat(fill, 8, 0, 0))


## Gold pill showing a value next to the approved coin icon.
static func gold_chip() -> PanelContainer:
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", Style.flat(Color(1, 1, 1, 0.1), 24, 14, 6))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	chip.add_child(row)
	var coin := TextureRect.new()
	coin.texture = GOLD_ICON
	coin.custom_minimum_size = Vector2(34, 34)
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(coin)
	var amount := label("—", 22, Color.WHITE, true)
	amount.name = "Amount"
	row.add_child(amount)
	return chip


static func style_option(control: OptionButton) -> void:
	control.custom_minimum_size.y = 56
	control.focus_mode = Control.FOCUS_NONE
	control.add_theme_font_size_override("font_size", 19)
	control.add_theme_stylebox_override("normal", Style.flat(Color(1, 1, 1, 0.08), 16, 16, 8))
	var hover := Style.flat(Color(1, 1, 1, 0.13), 16, 16, 8)
	control.add_theme_stylebox_override("hover", hover)
	control.add_theme_stylebox_override("pressed", hover)
	control.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	control.add_theme_stylebox_override("disabled", Style.flat(Color(1, 1, 1, 0.04), 16, 16, 8))
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		control.add_theme_color_override(key, Color.WHITE)
	var popup := control.get_popup()
	popup.add_theme_stylebox_override("panel", Style.flat(SURFACE, 16, 8, 8))
	popup.add_theme_stylebox_override("hover", Style.flat(Style.ACCENT, 10, 8, 6))
	popup.add_theme_font_size_override("font_size", 22)
	popup.add_theme_constant_override("v_separation", 18)
	popup.add_theme_color_override("font_color", Color.WHITE)
	popup.add_theme_color_override("font_hover_color", Color.WHITE)


## Rounded toggle chip (filters and tabs); the pressed state is filled with the accent.
static func style_chip(control: Button, accent := Style.ACCENT) -> void:
	control.toggle_mode = true
	control.focus_mode = Control.FOCUS_NONE
	control.custom_minimum_size = Vector2(maxf(control.custom_minimum_size.x, 64), 56)
	control.add_theme_font_size_override("font_size", 19)
	control.add_theme_font_override("font", Style.bold())
	control.add_theme_constant_override("outline_size", 0)
	var normal := Style.flat(Color(1, 1, 1, 0.07), 28, 14, 6)
	var hover := Style.flat(Color(1, 1, 1, 0.12), 28, 14, 6)
	var active := Style.flat(Style.ACCENT, 28, 14, 6)
	for state in ["normal", "focus"]:
		control.add_theme_stylebox_override(state, normal)
	control.add_theme_stylebox_override("hover", hover)
	for state in ["pressed", "hover_pressed"]:
		control.add_theme_stylebox_override(state, active)
	control.add_theme_color_override("font_color", MUTED if accent == Style.ACCENT else accent)
	control.add_theme_color_override("font_hover_color", Color.WHITE)
	control.add_theme_color_override("font_pressed_color", Color.WHITE)
	control.add_theme_color_override("font_hover_pressed_color", Color.WHITE)


## Horizontal skill gauge: applied value with the growth/equipment bonus in a brighter segment.
class StatBar extends Control:
	var value := 0.0
	var base := 0.0
	var maximum := 100.0
	var tint := Style.ACCENT

	func _init() -> void:
		custom_minimum_size = Vector2(80, 18)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func show_values(base_value: float, applied: float, top := 100.0, color := Style.ACCENT) -> void:
		base = base_value
		value = applied
		maximum = maxf(top, 1.0)
		tint = color
		queue_redraw()

	func _draw() -> void:
		if size.x < 8.0 or size.y < 4.0:
			return
		var height := minf(size.y, 12.0)
		var track := Rect2(0, (size.y - height) * 0.5, size.x, height)
		draw_colored_polygon(Tokens.rounded(track, _cap(track)), Color(1, 1, 1, 0.12))
		var base_width := track.size.x * clampf(minf(base, value) / maximum, 0.0, 1.0)
		var full_width := track.size.x * clampf(value / maximum, 0.0, 1.0)
		if full_width > 2.0:
			var boosted := Rect2(track.position, Vector2(full_width, height))
			draw_colored_polygon(Tokens.rounded(boosted, _cap(boosted)), Style.GOOD)
		if base_width > 2.0:
			var core := Rect2(track.position, Vector2(base_width, height))
			draw_colored_polygon(Tokens.rounded(core, _cap(core)), tint)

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


## Keeps a margin container's content within max_width (Tokens.MAX_WIDTH by default), centred, like the lobby.
static func cap_width(margins: MarginContainer, edge := Tokens.EDGE, max_width := Tokens.MAX_WIDTH) -> void:
	var fit := func() -> void:
		var side := maxi(edge, floori((margins.size.x - max_width) * 0.5))
		margins.add_theme_constant_override("margin_left", side)
		margins.add_theme_constant_override("margin_right", side)
	margins.resized.connect(fit)
	fit.call()


## Section title with an optional muted hint on the right.
static func section(title_text: String, hint := "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var bar := ColorRect.new()
	bar.color = Style.ACCENT
	bar.custom_minimum_size = Vector2(4, 24)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	var title := label(title_text, 23, Color.WHITE, true)
	title.name = "Title"
	row.add_child(title)
	var note := label(hint, 16, MUTED)
	note.name = "Hint"
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(note)
	return row


## Builds a management page inside `owner`: navy backdrop, width-capped margins, header with the back button
## and an optional gold chip. Returns {"body": VBoxContainer, "back": Button, "gold": Label or null, "header"}.
static func page(owner: MarginContainer, title_text: String, gold := false, max_width := 1180) -> Dictionary:
	for edge in ["left", "right", "top", "bottom"]:
		owner.add_theme_constant_override("margin_" + edge, 0)
	owner.add_child(backdrop())
	var margins := MarginContainer.new()
	margins.name = "Page"
	margins.add_theme_constant_override("margin_top", 12)
	margins.add_theme_constant_override("margin_bottom", 14)
	owner.add_child(margins)
	cap_width(margins, 16, max_width)
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 12)
	margins.add_child(body)
	var head := header(title_text)
	body.add_child(head)
	var amount: Label = null
	if gold:
		var chip := gold_chip()
		head.add_child(chip)
		amount = chip.find_child("Amount", true, false)
	return {"body": body, "back": head.get_node("Back"), "gold": amount, "header": head}


## Vertical scroll area that fills the rest of a page; returns its content column.
static func scroll(parent: Control, separation := 12) -> VBoxContainer:
	var area := ScrollContainer.new()
	area.name = "Scroll"
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(area)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", separation)
	area.add_child(column)
	return column


## Card grid with one column on phones and two once the grid is `wide` px across (unfolded fold, split).
static func columns(parent: Control, wide := 900.0) -> GridContainer:
	var grid := GridContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	parent.add_child(grid)
	var fit := func() -> void:
		grid.columns = 2 if grid.size.x >= wide else 1
	grid.resized.connect(fit)
	return grid


## Round icon well for list rows and section heads.
static func disc(texture: Texture2D, side := 56.0, tint := Color(Style.ACCENT, 0.22)) -> PanelContainer:
	var well := PanelContainer.new()
	well.add_theme_stylebox_override("panel", Style.flat(tint, int(side * 0.5), 8, 8))
	well.custom_minimum_size = Vector2(side, side)
	well.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var image := TextureRect.new()
	image.texture = texture
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	well.add_child(image)
	return well


## Thin rounded progress bar (0..1).
static func meter(ratio: float, fill := Style.ACCENT, height := 10.0) -> Control:
	var bar: Control = Style.Bar.new()
	bar.ratio = clampf(ratio, 0.0, 1.0)
	bar.track = Color(1, 1, 1, 0.12)
	bar.fill = fill
	bar.custom_minimum_size.y = height
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar


## Small rounded tag (reward amounts, states).
static func tag(text: String, tint := Color(1, 1, 1, 0.1), ink := Color.WHITE, size := 17) -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Style.flat(tint, 12, 10, 3))
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var caption := label(text, size, ink, true)
	caption.name = "Text"
	box.add_child(caption)
	return box


## Confirmation dialog in the page look: navy card, no title bar, accent confirm and navy cancel buttons.
static func style_dialog(dialog: AcceptDialog) -> void:
	dialog.borderless = true
	dialog.min_size = Vector2i(560, 0)
	dialog.add_theme_stylebox_override("panel", Style.flat(SURFACE, 22, 28, 24))
	dialog.add_theme_font_size_override("font_size", 23)
	dialog.add_theme_color_override("font_color", Color.WHITE)
	dialog.add_theme_constant_override("buttons_separation", 12)
	dialog.add_theme_constant_override("buttons_min_height", 64)
	dialog.get_label().add_theme_font_size_override("font_size", 23)
	dialog.get_label().add_theme_color_override("font_color", Color.WHITE)
	dialog.get_label().horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	paint(dialog.get_ok_button(), "Active")
	dialog.get_ok_button().custom_minimum_size.x = 200
	if dialog is ConfirmationDialog:
		paint((dialog as ConfirmationDialog).get_cancel_button(), "Menu")
		(dialog as ConfirmationDialog).get_cancel_button().custom_minimum_size.x = 200
