extends RefCounted
## Portrait layout and component tokens. Sizes are logical Godot pixels.

const EDGE := 18
const MAX_WIDTH := 820
const GAP := 12
const TARGET := 64
const HERO_FRACTION := 0.43
const NAV_HEIGHT := 96
const ACTION_HEIGHT := 138
const TILE_HEIGHT := 100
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
