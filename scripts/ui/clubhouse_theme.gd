extends RefCounted
## Shared presentation resources for the clubhouse screens.

const BASE := preload("res://assets/ui/diamond_theme.tres")
const Style := preload("res://scripts/ui/career_style.gd")
const CARDS := {
	"A": preload("res://art/r5/cards/grade_A.png"),
	"B": preload("res://art/r5/cards/grade_B.png"),
	"C": preload("res://art/r5/cards/grade_C.png"),
}
static var _theme: Theme


## PB-UI-007: flat career-style tones (career_style.gd colours); the old glossy textures are no longer used.
## Each tone: normal, hover, pressed, text. Buttons sit on the navy match and settings screens.
const TONES := {
	"Primary": [Style.ACCENT, Color("#5a9cff"), Color("#2f74d9"), Style.ON_NAVY],
	"Reward": [Color(1, 1, 1, 0.94), Color.WHITE, Color("#dbe3f0"), Style.NAVY],
	"Secondary": [Style.NAVY_SOFT, Color("#24407a"), Color("#152a52"), Style.ON_NAVY],
	"Neutral": [Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0.22), Style.ON_NAVY],
}


static func shared() -> Theme:
	if _theme == null:
		_theme = BASE.duplicate() as Theme
		for key in TONES:
			var variant: String = "Club" + key
			var colors: Array = TONES[key]
			_theme.set_type_variation(variant, "Button")
			_theme.set_font("font", variant, Style.bold())
			for state in ["normal", "hover", "pressed", "disabled"]:
				var index: int = {"normal": 0, "hover": 1, "pressed": 2, "disabled": 0}[state]
				var style := Style.flat(colors[index], 16, 16, 8)
				if state == "disabled":
					style.bg_color.a *= 0.45
				_theme.set_stylebox(state, variant, style)
			_theme.set_stylebox("focus", variant, _focus())
			for name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color",
					"font_hover_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
				_theme.set_color(name, variant, colors[3])
			_theme.set_color("font_disabled_color", variant, Color(colors[3], 0.4))
			_theme.set_constant("outline_size", variant, 0)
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
	control.add_theme_stylebox_override("panel", Style.flat(Style.NAVY_SOFT, 20, 22, 18))


## PB-UI-007: judgement and pitch chips over the field (auto and direct): navy glass, optional colour line.
static func badge(tint := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var style := Style.flat(Color(Style.NAVY, 0.9), 16, 18, 10)
	if tint.a > 0.0:
		style.border_width_bottom = 4
		style.border_color = tint
	return style


static func _focus() -> StyleBoxFlat:
	var style := Style.flat(Color(0, 0, 0, 0), 16, 0, 0)
	style.draw_center = false
	style.border_color = Style.ACCENT.lightened(0.3)
	style.set_border_width_all(3)
	return style


static func _texture(texture: Texture2D, patch: int, padding: int) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = texture
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_texture_margin(side, patch)
		style.set_content_margin(side, padding)
	return style
