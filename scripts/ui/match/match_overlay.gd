extends RefCounted
## PB-VISUAL-002-R2: the HUD that floats over the full-screen ballpark in direct batting and in the auto match
## broadcast (approved concept): a compact navy glass score bar, round icon buttons and the round swing button.
## Builders only style controls; the screens own them and decide what they do.

const Style := preload("res://scripts/ui/career_style.gd")
const BACK := preload("res://assets/ui/match/back.svg")
const PAUSE := preload("res://assets/ui/match/pause.svg")
const PLAY := preload("res://assets/ui/match/play.svg")
const MIC := preload("res://assets/ui/match/mic.svg")
const GLASS := Color(0.063, 0.129, 0.247, 0.86)
const RIM := Color(1, 1, 1, 0.18)
const ICON_BUTTON := 60.0
const SWING_BUTTON := 156.0
const SCORE_BAR_WIDTH := 520.0


## Navy glass panel with a faint white rim and a soft drop shadow, readable over sky, crowd and grass.
static func glass(radius := 18, pad_x := 14, pad_y := 8) -> StyleBoxFlat:
	var style := Style.flat(GLASS, radius, pad_x, pad_y)
	style.set_border_width_all(1)
	style.border_color = RIM
	style.shadow_color = Color(0, 0, 0, 0.3)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0, 3)
	return style


## Circle button: navy glass at rest, accent when pressed, dimmed but still legible when disabled.
static func round_button(button: Button, diameter: float, icon: Texture2D = null, ring := 2) -> void:
	button.custom_minimum_size = Vector2(diameter, diameter)
	button.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	button.clip_text = false
	var radius := int(diameter / 2.0)
	# The large swing button is near-opaque like the concept so it reads over bright clay and grass.
	var rest := Color(GLASS, 0.95) if diameter > ICON_BUTTON else GLASS
	var states := {"normal": rest, "hover": Color("#1d3767", 0.95), "pressed": Style.ACCENT,
		"disabled": Color(GLASS, 0.8)}
	for state in states:
		var style := Style.flat(states[state], radius, 0, 0)
		style.set_border_width_all(ring)
		style.border_color = Color(1, 1, 1, 0.88 if state != "disabled" else 0.45)
		style.shadow_color = Color(0, 0, 0, 0.32)
		style.shadow_size = 10 if diameter > ICON_BUTTON else 6
		style.shadow_offset = Vector2(0, 4)
		button.add_theme_stylebox_override(state, style)
	var focus := Style.flat(Color(0, 0, 0, 0), radius, 0, 0)
	focus.draw_center = false
	focus.set_border_width_all(3)
	focus.border_color = Style.ACCENT.lightened(0.3)
	button.add_theme_stylebox_override("focus", focus)
	for name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color",
			"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		button.add_theme_color_override(name, Style.ON_NAVY)
	button.add_theme_color_override("font_disabled_color", Color(Style.ON_NAVY, 0.62))
	button.add_theme_color_override("icon_disabled_color", Color(Style.ON_NAVY, 0.55))
	button.add_theme_font_override("font", Style.bold())
	if icon != null:
		button.icon = icon
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_theme_constant_override("icon_max_width", int(diameter * 0.42))


## Rounded pill for the secondary match controls (next pitch, auto continue, speed).
static func pill(button: Button, height := 56.0, accent := false) -> void:
	button.custom_minimum_size.y = height
	button.flat = false  # MenuButton (tactics) is flat by default and would skip the pill.
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var base := Style.ACCENT if accent else GLASS
	var states := {"normal": base, "hover": base.lightened(0.12), "pressed": base.darkened(0.15),
		"disabled": Color(base, base.a * 0.7)}
	for state in states:
		var style := Style.flat(states[state], int(height / 2.0), 18, 6)
		style.set_border_width_all(1)
		style.border_color = RIM
		style.shadow_color = Color(0, 0, 0, 0.28)
		style.shadow_size = 6
		style.shadow_offset = Vector2(0, 3)
		button.add_theme_stylebox_override(state, style)
	var focus := Style.flat(Color(0, 0, 0, 0), int(height / 2.0), 0, 0)
	focus.draw_center = false
	focus.set_border_width_all(3)
	focus.border_color = Style.ACCENT.lightened(0.3)
	button.add_theme_stylebox_override("focus", focus)
	for name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(name, Style.ON_NAVY)
	button.add_theme_color_override("font_disabled_color", Color(Style.ON_NAVY, 0.58))
	button.add_theme_font_override("font", Style.bold())


## "▲5회 초" / "▼6회 말": the half arrow the concept score bar shows before the inning.
static func inning_caption(inning_text: String, bottom: bool) -> String:
	return ("▼" if bottom else "▲") + inning_text
