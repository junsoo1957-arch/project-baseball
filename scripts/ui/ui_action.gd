extends "res://scripts/ui/lobby_button.gd"
## PB-UI-008: the "action" button of the management screens in the approved lobby look (flat rounded fill,
## icon and bold caption, no gloss or outline). Keeps the lobby_action interface (title, set_title, set_alert).
## Tones: "Active" accent call to action, "Auto" green, "Menu" navy pill, "Glass" translucent, "Danger" red.

const TONES := {
	"Active": [Style.ACCENT, Style.ON_NAVY],
	"Auto": [Color("#2f9d6c"), Style.ON_NAVY],
	"Direct": [Style.ACCENT, Style.ON_NAVY],
	"Menu": [Color("#24407a"), Style.ON_NAVY],
	"Glass": [Color(1, 1, 1, 0.1), Style.ON_NAVY],
	"Danger": [Style.BAD, Style.ON_NAVY],
}
const HEIGHT := 64.0


func _build_action() -> void:
	custom_minimum_size.y = maxf(custom_minimum_size.y, HEIGHT)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 12
	row.offset_right = -12
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	if artwork != null:
		var image := _image()
		image.custom_minimum_size = Vector2(34, 34)
		image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(image)
	_title_label = _flat_label(tr(title), 21, _colors()[1], true)
	_title_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_title_label)


func _draw() -> void:
	if layout != "action":
		super._draw()
		return
	var fill: Color = _colors()[0]
	match get_draw_mode():
		DRAW_PRESSED, DRAW_HOVER_PRESSED: fill = fill.darkened(0.16)
		DRAW_HOVER: fill = fill.lightened(0.06)
		DRAW_DISABLED: fill = Color(fill, fill.a * 0.4)
	var box := Style.flat(fill, int(_radius()))
	if tone in ["Menu", "Glass"]:
		box.border_color = Color(1, 1, 1, 0.1)
		box.set_border_width_all(1)
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	if _title_label != null:
		_title_label.modulate.a = 0.45 if disabled else 1.0


func _radius() -> float:
	return 18.0 if layout == "action" else super._radius()


func _colors() -> Array:
	return TONES.get(tone, TONES["Menu"])
