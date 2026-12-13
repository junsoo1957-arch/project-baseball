extends RefCounted
## Navy and gold design system for the main lobby (PB-UI-004). Sizes are logical Godot pixels
## on the 720 px wide portrait canvas. Other screens keep lobby_tokens.gd until they adopt this.

const Tokens := preload("res://scripts/ui/lobby_tokens.gd")

# Palette: three navy depths for surfaces, gold for the call to action and values, one alert red.
const NAVY_950 := Color("#050d1d")
const NAVY_900 := Color("#0a1830")
const NAVY_800 := Color("#102446")
const NAVY_700 := Color("#183460")
const NAVY_500 := Color("#2c5390")
const GOLD_100 := Color("#fff3cf")
const GOLD_300 := Color("#f6d68a")
const GOLD_500 := Color("#e6b655")
const GOLD_700 := Color("#a87a24")
const GOLD_900 := Color("#5a3d0a")
const TEXT := Color("#f4f6fb")
const TEXT_DIM := Color("#b9c6dc")
const ALERT := Color("#e5484d")

# Type scale: display, title, body, caption. Captions stay at 15 px or larger for readability.
const DISPLAY := 34
const TITLE := 24
const BODY := 19
const CAPTION := 15

# Spacing and component sizes.
const EDGE := 14
const GAP := 10
const RADIUS := 18
const HEADER_ROW := 76
const POWER_ROW := 58
const ACTION_HEIGHT := 128
const TILE_HEIGHT := 140
const NAV_HEIGHT := 108
const BADGE_SIZE := Vector2(96, 104)

## Gradient top, gradient bottom and rim for each lobby surface (see Tokens.draw_surface).
const SKINS := {
	"Primary": [Color("#ffdf8c"), Color("#c98b23"), GOLD_100],
	"Secondary": [Color("#1d3d70"), NAVY_900, GOLD_500],
	"Tile": [NAVY_700, NAVY_900, Color("#3a6198")],
	"Badge": [Color(0.09, 0.2, 0.38, 0.94), Color(0.03, 0.08, 0.18, 0.94), GOLD_500],
	"Panel": [Color(0.07, 0.16, 0.31, 0.92), Color(0.03, 0.08, 0.18, 0.94), Color("#c49a45")],
	"NavActive": [Color("#ffe39a"), Color("#d0962e"), GOLD_100],
	"Pressed": [NAVY_700, NAVY_800, GOLD_700],
}


static func draw(canvas: CanvasItem, rect: Rect2, skin: String, radius: float, shade := 0.0, rim_width := 2.5) -> void:
	var colors: Array = SKINS[skin]
	Tokens.draw_surface(canvas, rect, colors[0], colors[1], colors[2], radius, shade, rim_width)


## Panel style for containers (header cards, wallet).
static func panel(skin := "Panel", radius := RADIUS, padding := 10) -> StyleBoxFlat:
	var colors: Array = SKINS[skin]
	var style := StyleBoxFlat.new()
	style.bg_color = colors[1].lerp(colors[0], 0.5)
	style.border_color = colors[2]
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.shadow_color = Color(0, 0, 0, 0.4)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0, 3)
	style.anti_aliasing = true
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, padding)
	return style


## Applies a heading look: bold variation, colour and a dark outline for legibility over art.
static func heading(label: Label, size: int, color := TEXT, outline := 6) -> void:
	label.add_theme_font_override("font", Tokens.title_font(label.get_theme_default_font()))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", NAVY_950)
	label.add_theme_constant_override("outline_size", outline)


static func body(label: Label, size: int, color := TEXT_DIM) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", NAVY_950)
	label.add_theme_constant_override("outline_size", 4)
