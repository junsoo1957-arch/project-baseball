extends RefCounted
## Shared presentation resources for the clubhouse screens.

const BASE := preload("res://assets/ui/diamond_theme.tres")
const BUTTONS := {
	"Primary": preload("res://art/r5/buttons/primary.png"),
	"Secondary": preload("res://art/r5/buttons/secondary.png"),
	"Reward": preload("res://art/r5/buttons/reward.png"),
	"Neutral": preload("res://art/r5/buttons/neutral.png"),
}
const CARDS := {
	"A": preload("res://art/r5/cards/grade_A.png"),
	"B": preload("res://art/r5/cards/grade_B.png"),
	"C": preload("res://art/r5/cards/grade_C.png"),
}
const RIBBONS := {
	"WIN": preload("res://art/r5/results/win.png"),
	"LOSS": preload("res://art/r5/results/loss.png"),
	"DRAW": preload("res://art/r5/results/draw.png"),
}
static var _theme: Theme


static func shared() -> Theme:
	if _theme == null:
		_theme = BASE.duplicate() as Theme
		for key in BUTTONS:
			var variant: String = "Club" + key
			_theme.set_type_variation(variant, "Button")
			for state in ["normal", "hover", "pressed", "disabled"]:
				var style := _texture(BUTTONS[key], 30, 9)
				match state:
					"hover": style.modulate_color = Color(1.12, 1.12, 1.12)
					"pressed": style.modulate_color = Color("#bacce7")
					"disabled": style.modulate_color = Color("#8193ac")
				_theme.set_stylebox(state, variant, style)
	return _theme


static func button(control: Button, tone: String = "Neutral", icon: Texture2D = null, stacked := false) -> void:
	control.theme = shared()
	control.theme_type_variation = "Club" + tone
	control.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if icon != null:
		control.icon = icon
		control.expand_icon = true
		control.add_theme_constant_override("icon_max_width", 37)
		if stacked:
			control.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			control.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP


static func card(grade: String) -> StyleBoxTexture:
	return _texture(CARDS[grade], 0, 14)


static func panel(control: PanelContainer) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#102544")
	style.border_color = Color("#355884")
	style.set_border_width_all(2)
	style.set_corner_radius_all(15)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 14)
	control.add_theme_stylebox_override("panel", style)


static func _texture(texture: Texture2D, patch: int, padding: int) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = texture
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_texture_margin(side, patch)
		style.set_content_margin(side, padding)
	return style
