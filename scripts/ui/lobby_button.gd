extends "res://scripts/ui/lobby_action.gd"
## Lobby button in the official career design system (PB-UI-007, scripts/ui/career_style.gd): flat rounded
## surfaces, plain text, no gloss, gold rims, outlines or ornaments. Keeps the lobby_action interface (title,
## subtitle, alert chip, accessible name) so routes and tests are unchanged.
## PB-UI-007-R2 layouts on the navy night scene:
## "feature" primary mode card (icon, title, one line) that stands as a column or lies as a row (arrange());
##   tones "Feature" accent fill, "Primary" / "Secondary" navy glass with an accent or green icon disc.
## "badge" secondary menu pill (icon and caption). "navigation" tab, "NavActive" for the current one.

const Style := preload("res://scripts/ui/career_style.gd")
const PILL_HEIGHT := 62.0
const CARD_HEIGHT := 164.0
const ROW_HEIGHT := 104.0

var _content: BoxContainer
var _disc: PanelContainer


func _ready() -> void:
	super._ready()
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Color.WHITE if tone == "Feature" else Style.ACCENT
	ring.set_border_width_all(3)
	ring.set_corner_radius_all(int(_radius()) + 3)
	ring.set_expand_margin_all(3)
	add_theme_stylebox_override("focus", ring)
	if _alert != null:
		_alert.add_theme_stylebox_override("normal", Style.flat(Style.BAD, 14, 8, 2))


func set_alert(value: String) -> void:
	super.set_alert(value)
	_alert.add_theme_stylebox_override("normal", Style.flat(Style.BAD, 14, 8, 2))
	_alert.add_theme_constant_override("outline_size", 0)
	_alert.add_theme_font_override("font", Style.bold())


func _draw() -> void:
	var pressed := get_draw_mode() in [DRAW_PRESSED, DRAW_HOVER_PRESSED]
	var hover := get_draw_mode() == DRAW_HOVER
	var rect := Rect2(Vector2.ZERO, size)
	match layout:
		"navigation":
			if tone == "NavActive":
				draw_style_box(Style.flat(Color(1, 1, 1, 0.12), 18), rect.grow(-6))
				draw_rect(Rect2(size.x * 0.5 - 18, 2, 36, 5), Style.ACCENT)
			elif pressed:
				draw_style_box(Style.flat(Color(1, 1, 1, 0.08), 18), rect.grow(-6))
		"badge":
			var glass := Color(Style.NAVY_SOFT.lightened(0.12 if pressed else (0.06 if hover else 0.0)), 0.92)
			var pill := Style.flat(glass, 20)
			pill.border_color = Color(1, 1, 1, 0.1)
			pill.set_border_width_all(1)
			draw_style_box(pill, rect)
		"feature":
			var fill := Color(Style.NAVY_SOFT, 0.94)
			if tone == "Feature":
				fill = Style.ACCENT
			var card := Style.flat(fill.darkened(0.12) if pressed else (fill.lightened(0.05) if hover else fill), 24)
			if tone != "Feature":
				card.border_color = Color(1, 1, 1, 0.12)
				card.set_border_width_all(1)
			draw_style_box(card, rect)
		_:
			draw_style_box(Style.flat(Style.TILE_PRESSED if pressed else (Style.TILE_HOVER if hover else Style.CARD), 22), rect)


func _radius() -> float:
	return {"feature": 24.0, "badge": 20.0, "navigation": 18.0}.get(layout, 22.0)


## Primary mode card: an icon disc, the mode name and one line on what it offers.
func _build_feature() -> void:
	_content = BoxContainer.new()
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)
	_disc = PanelContainer.new()
	var disc_color := Color(1, 1, 1, 0.2)
	if tone == "Primary":
		disc_color = Color(Style.ACCENT, 0.32)
	elif tone == "Secondary":
		disc_color = Color(Style.GOOD, 0.3)
	_disc.add_theme_stylebox_override("panel", Style.flat(disc_color, 34, 6, 6))
	_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_disc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_content.add_child(_disc)
	var image := _image()
	image.custom_minimum_size = Vector2(48, 48)
	_disc.add_child(image)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 2)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(words)
	_title_label = _flat_label(tr(title), 25, Style.ON_NAVY, true)
	_title_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	words.add_child(_title_label)
	_subtitle_label = _flat_label("", 16, Color(1, 1, 1, 0.86) if tone == "Feature" else Style.ON_NAVY_MUTED)
	_subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(_subtitle_label)
	arrange(false)


## Column card (icon above the words) or row card (icon beside them) for narrow panes, at least `height` tall.
func arrange(row: bool, height := 0.0) -> void:
	if _content == null:
		return
	_content.vertical = not row
	_content.alignment = BoxContainer.ALIGNMENT_CENTER if row else BoxContainer.ALIGNMENT_BEGIN
	_content.add_theme_constant_override("separation", 16 if row else 10)
	var pad := Vector2(20, 18) if row else Vector2(18, 18)
	_content.offset_left = pad.x
	_content.offset_top = pad.y
	_content.offset_right = -pad.x
	_content.offset_bottom = -pad.y
	(_content.get_child(1) as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER if row else Control.SIZE_EXPAND_FILL
	custom_minimum_size.y = maxf(height, ROW_HEIGHT if row else CARD_HEIGHT)


## Secondary menu pill: icon and caption in one line.
func _build_badge() -> void:
	custom_minimum_size = Vector2(0, PILL_HEIGHT)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -8
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var image := _image()
	image.custom_minimum_size = Vector2(38, 38)
	image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(image)
	_title_label = _flat_label(tr(title), 18, Style.ON_NAVY, true)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_title_label)


## Navigation tab (small icon over a caption) or a light menu tile.
func _build_stack() -> void:
	var navigation := layout == "navigation"
	var content := VBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 4
	content.offset_right = -4
	content.offset_top = 10 if navigation else 14
	content.offset_bottom = -8 if navigation else -12
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 4 if navigation else 8)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	var image := _image()
	image.custom_minimum_size.y = 40 if navigation else 58
	image.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if navigation and tone != "NavActive":
		image.modulate = Color(1, 1, 1, 0.6)
	content.add_child(image)
	var ink := Style.INK
	if navigation:
		ink = Style.ON_NAVY if tone == "NavActive" else Style.ON_NAVY_MUTED
	var heading := _flat_label(tr(title), 17 if navigation else 20, ink, not navigation or tone == "NavActive")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(heading)
	_title_label = heading


func _flat_label(value: String, font_size: int, tint: Color, strong := false) -> Label:
	var label := _label(value, font_size, tint)
	label.add_theme_constant_override("outline_size", 0)
	if strong:
		label.add_theme_font_override("font", Style.bold())
	return label
