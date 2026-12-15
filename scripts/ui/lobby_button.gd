extends "res://scripts/ui/lobby_action.gd"
## Lobby button in the official career design system (PB-UI-007, scripts/ui/career_style.gd): flat rounded
## surfaces, plain text, no gloss, gold rims, outlines or ornaments. Keeps the lobby_action interface (title,
## subtitle, alert chip, accessible name) so routes and tests are unchanged.
## Tones: "Primary" navy action, "Secondary" white card, "Tile" white menu card, "Badge" glass pill on the navy
## stage, "Feature" accent pill on the stage, "NavActive" / "Glass" current / other navigation tab.

const Style := preload("res://scripts/ui/career_style.gd")
const BADGE := Vector2(248, 66)


func _ready() -> void:
	super._ready()
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Style.ACCENT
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
				draw_style_box(Style.flat(Style.TILE, 18), rect.grow(-6))
				draw_rect(Rect2(size.x * 0.5 - 18, 2, 36, 5), Style.ACCENT)
			elif pressed:
				draw_style_box(Style.flat(Style.TILE_PRESSED, 18), rect.grow(-6))
			return
		"badge":
			var glass := Color(Style.NAVY_SOFT if pressed else Style.NAVY, 0.86 if hover or pressed else 0.78)
			var color := Style.ACCENT.darkened(0.15 if pressed else 0.0) if tone == "Feature" else glass
			draw_style_box(Style.flat(color, 33), rect)
		"feature":
			var base := Style.NAVY if tone == "Primary" else Style.CARD
			draw_style_box(Style.flat(base.lerp(Style.NAVY_SOFT if tone == "Primary" else Style.TILE_PRESSED,
				0.7 if pressed else (0.3 if hover else 0.0)), 24), rect)
		_:
			draw_style_box(Style.flat(Style.TILE_PRESSED if pressed else (Style.TILE_HOVER if hover else Style.CARD), 22), rect)


func _radius() -> float:
	return {"feature": 24.0, "badge": 33.0, "navigation": 18.0}.get(layout, 22.0)


## Icon on the left, title and one short line on the right; no artwork spilling out of the card.
func _build_feature() -> void:
	var primary := tone == "Primary"
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 22
	row.offset_right = -18
	row.add_theme_constant_override("separation", 16)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var image := _image()
	image.custom_minimum_size = Vector2(64, 64)
	image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(image)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 2)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	_title_label = _flat_label(tr(title), 30, Style.ON_NAVY if primary else Style.INK, true)
	words.add_child(_title_label)
	_subtitle_label = _flat_label("", 18, Style.ON_NAVY_MUTED if primary else Style.MUTED)
	words.add_child(_subtitle_label)


## A pill on the stage: icon and caption in one line.
func _build_badge() -> void:
	custom_minimum_size = BADGE
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 14
	row.offset_right = -18
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var image := _image()
	image.custom_minimum_size = Vector2(44, 44)
	image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(image)
	_title_label = _flat_label(tr(title), 21, Style.ON_NAVY, true)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_title_label)


## Menu tile (icon over a title) or navigation tab (small icon over a caption). Menu tiles drop their second line:
## the title says where the tile goes.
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
	var ink := Style.MUTED
	if not navigation:
		ink = Style.INK
	elif tone == "NavActive":
		ink = Style.NAVY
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
