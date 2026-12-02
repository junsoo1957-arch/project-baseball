extends RefCounted

const FRAMES := {
	"blue": preload("res://assets/ui/arcade/blue.svg"),
	"violet": preload("res://assets/ui/arcade/violet.svg"),
	"gold": preload("res://assets/ui/arcade/gold.svg"),
	"navy": preload("res://assets/ui/arcade/navy.svg"),
}


static func frame(texture: Texture2D) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = texture
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_texture_margin(side, 18.0)
		style.set_content_margin(side, 11.0)
	return style


static func button(control: Button, tint: String, icon: Texture2D = null, stacked := false) -> void:
	var normal := frame(FRAMES[tint])
	var hover := normal.duplicate() as StyleBoxTexture
	hover.modulate_color = Color(1.13, 1.13, 1.13)
	var pressed := normal.duplicate() as StyleBoxTexture
	pressed.modulate_color = Color(0.78, 0.82, 0.90)
	var disabled := normal.duplicate() as StyleBoxTexture
	disabled.modulate_color = Color(0.56, 0.60, 0.67)
	control.add_theme_stylebox_override("normal", normal)
	control.add_theme_stylebox_override("hover", hover)
	control.add_theme_stylebox_override("pressed", pressed)
	control.add_theme_stylebox_override("disabled", disabled)
	control.add_theme_color_override("font_outline_color", Color("#101b38"))
	control.add_theme_constant_override("outline_size", 5)
	control.add_theme_constant_override("icon_max_width", 35 if stacked else 32)
	control.icon = icon
	if stacked:
		control.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		control.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP


static func panel(control: PanelContainer) -> void:
	control.add_theme_stylebox_override("panel", frame(FRAMES["navy"]))
