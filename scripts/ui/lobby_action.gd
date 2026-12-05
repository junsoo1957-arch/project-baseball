extends Button
## Native button interaction with a drawn lobby skin, independent artwork and localized text.

const Tokens := preload("res://scripts/ui/lobby_tokens.gd")

## Skin key from Tokens.SKINS. Navigation tabs draw no surface unless the tone is "Active".
@export var tone := "Menu"
@export var artwork: Texture2D
@export var title := ""
@export var subtitle := ""
@export_enum("feature", "menu", "badge", "navigation", "action") var layout := "menu"
var _subtitle_label: Label
var _title_label: Label
var _alert: Label


func _ready() -> void:
	text = ""
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "disabled", "hover_pressed",
			"normal_mirrored", "hover_mirrored", "pressed_mirrored", "disabled_mirrored", "hover_pressed_mirrored"]:
		add_theme_stylebox_override(state, empty)
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Tokens.GOLD
	ring.set_border_width_all(3)
	ring.set_corner_radius_all(int(_radius()) + 3)
	ring.set_expand_margin_all(3)
	add_theme_stylebox_override("focus", ring)
	clip_contents = false
	match layout:
		"feature": _build_feature()
		"badge": _build_badge()
		"action": _build_action()
		_: _build_stack()
	set_subtitle(subtitle)


func set_subtitle(value: String) -> void:
	var localized := tr(value)
	if _subtitle_label != null:
		_subtitle_label.text = localized
	accessibility_name = tr(title) if localized.is_empty() else "%s · %s" % [tr(title), localized]


## Replaces the heading at runtime, for actions whose caption carries live values.
func set_title(value: String) -> void:
	title = value
	if _title_label != null:
		_title_label.text = tr(value)
	set_subtitle(subtitle if _subtitle_label == null else _subtitle_label.text)


## Shows a small notification chip in the top-right corner. An empty value hides it.
func set_alert(value: String) -> void:
	if _alert == null:
		_alert = _label("", 16, Color.WHITE)
		_alert.name = "Alert"
		_alert.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		var chip := StyleBoxFlat.new()
		chip.bg_color = Tokens.ALERT
		chip.border_color = Color("#ffd3d8")
		chip.set_border_width_all(2)
		chip.set_corner_radius_all(14)
		chip.content_margin_left = 8
		chip.content_margin_right = 8
		_alert.add_theme_stylebox_override("normal", chip)
		_alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_alert.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_alert.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_alert.offset_top = -8
		_alert.offset_right = 8
		_alert.custom_minimum_size = Vector2(28, 28)
		add_child(_alert)
	_alert.text = value
	_alert.visible = not value.is_empty()


func _draw() -> void:
	var shade := 0.0
	match get_draw_mode():
		DRAW_PRESSED, DRAW_HOVER_PRESSED: shade = 0.22
		DRAW_HOVER: shade = -0.06
		DRAW_DISABLED: shade = 0.45
	if layout == "navigation" and tone != "Active":
		if shade > 0.0:
			Tokens.draw_card(self, Rect2(Vector2(4, 4), size - Vector2(8, 8)), "Glass", _radius(), 0.0)
		return
	Tokens.draw_card(self, Rect2(Vector2.ZERO, size), tone, _radius(), shade)
	if layout == "feature":
		var middle := size.y * 0.5
		for index in 2:
			var x := size.x - 50.0 + index * 17.0
			var chevron := PackedVector2Array([Vector2(x, middle - 15), Vector2(x + 13, middle), Vector2(x, middle + 15)])
			draw_polyline(chevron, Color(0.02, 0.06, 0.16, 0.75), 11.0, true)
			draw_polyline(chevron, Tokens.GOLD, 6.0, true)


func _radius() -> float:
	return {"feature": 26.0, "badge": 22.0, "navigation": 20.0, "action": 18.0}.get(layout, 20.0)


func _build_feature() -> void:
	var image := _image()
	image.anchor_right = 0.34
	image.anchor_top = -0.17
	image.anchor_bottom = 1.0
	image.offset_left = 2
	image.offset_bottom = -4
	add_child(image)
	var words := VBoxContainer.new()
	words.anchor_left = 0.34
	words.anchor_right = 1.0
	words.anchor_bottom = 1.0
	words.offset_left = 6
	words.offset_right = -54
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(words)
	var heading := _label(tr(title), 36, Color.WHITE)
	heading.add_theme_font_override("font", Tokens.title_font(get_theme_default_font()))
	heading.add_theme_constant_override("outline_size", 8)
	words.add_child(heading)
	_subtitle_label = _label("", 16, Color("#e2eeff"))
	words.add_child(_subtitle_label)


func _build_action() -> void:
	custom_minimum_size.y = maxf(custom_minimum_size.y, Tokens.TARGET)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -10
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	if artwork != null:
		var image := _image()
		image.custom_minimum_size = Vector2(40, 40)
		row.add_child(image)
	var active := tone == "Active"
	_title_label = _label(tr(title), 22, Color.WHITE)
	_title_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_title_label.add_theme_font_override("font", Tokens.title_font(get_theme_default_font()))
	if active:
		_title_label.add_theme_color_override("font_outline_color", Color("#6b3500"))
	row.add_child(_title_label)


func _build_badge() -> void:
	custom_minimum_size = Tokens.BADGE_SIZE
	var image := _image()
	image.anchor_left = 0.12
	image.anchor_right = 0.88
	image.anchor_top = 0.05
	image.anchor_bottom = 0.70
	add_child(image)
	var caption := _label(tr(title), 18, Color.WHITE)
	caption.add_theme_font_override("font", Tokens.title_font(get_theme_default_font()))
	caption.add_theme_constant_override("outline_size", 7)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.anchor_top = 0.68
	caption.anchor_right = 1.0
	caption.anchor_bottom = 1.0
	caption.offset_left = 2
	caption.offset_right = -2
	caption.offset_bottom = -5
	add_child(caption)


func _build_stack() -> void:
	var navigation := layout == "navigation"
	var content := VBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 4
	content.offset_right = -4
	content.offset_top = 6
	content.offset_bottom = -6
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 0 if navigation else 2)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	var image := _image()
	image.custom_minimum_size.y = 50 if navigation else 70
	image.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(image)
	var active := tone == "Active"
	var heading := _label(tr(title), 18 if navigation else 21, Color.WHITE if active or not navigation else Color("#c9dbf2"))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_override("font", Tokens.title_font(get_theme_default_font()))
	if active:
		heading.add_theme_color_override("font_outline_color", Color("#6b3500"))
	content.add_child(heading)
	if not navigation:
		_subtitle_label = _label("", 14, Tokens.MUTED)
		_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		content.add_child(_subtitle_label)


func _image() -> TextureRect:
	var image := TextureRect.new()
	image.name = "Artwork"
	image.texture = artwork
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return image


func _label(value: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_outline_color", Tokens.INK)
	label.add_theme_constant_override("outline_size", 5)
	return label
