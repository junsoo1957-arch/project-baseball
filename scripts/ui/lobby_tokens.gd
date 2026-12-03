extends RefCounted
## Portrait layout and component tokens. Sizes are logical Godot pixels.

const EDGE := 9
const MAX_WIDTH := 820
const GAP := 8
const TARGET := 64
const HERO_FRACTION := 0.43
const NAV_HEIGHT := 114
const ACTION_HEIGHT := 130
const TILE_HEIGHT := 127
const REWARD_HEIGHT := 143
const INK := Color("#07172d")
const PANEL := Color("#122d52")
const BORDER := Color("#355f8f")
const MUTED := Color("#adcae9")
const GOLD := Color("#ffe197")


static func panel(color: Color = PANEL, edge: Color = BORDER, radius: int = 17) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = edge
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, GAP)
	return style


static func title_font(base: Font) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = base
	font.variation_embolden = 0.65
	return font
