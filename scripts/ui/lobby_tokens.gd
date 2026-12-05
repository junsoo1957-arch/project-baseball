extends RefCounted
## Portrait layout and component tokens. Sizes are logical Godot pixels.

const EDGE := 12
const MAX_WIDTH := 820
const GAP := 8
const TARGET := 64
const NAV_HEIGHT := 112
const ACTION_HEIGHT := 150
const TILE_HEIGHT := 148
const BADGE_SIZE := Vector2(104, 112)
const STAGE_MIN := 600
const STAGE_MAX_RATIO := 1.3
const INK := Color("#07172d")
const PANEL := Color("#122d52")
const BORDER := Color("#355f8f")
const MUTED := Color("#adcae9")
const GOLD := Color("#ffe197")
const ALERT := Color("#ff3b4e")
## Gradient top, gradient bottom and rim for each drawn lobby surface.
const SKINS := {
	"Direct": [Color("#47a6ff"), Color("#103a9a"), Color("#a6dcff")],
	"Auto": [Color("#a774ff"), Color("#36188a"), Color("#dcc2ff")],
	"Menu": [Color("#1f4880"), Color("#0b2148"), Color("#4f8bd0")],
	"Badge": [Color(0.12, 0.27, 0.49, 0.94), Color(0.04, 0.11, 0.25, 0.94), Color("#6aa2e0")],
	"Active": [Color("#ffd977"), Color("#c87412"), Color("#fff1bd")],
	"Glass": [Color(0.05, 0.13, 0.28, 0.86), Color(0.02, 0.07, 0.17, 0.90), Color("#3d6ea8")],
}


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


## Draws a rounded card with a vertical gradient, soft drop shadow, top gloss and anti-aliased rim.
static func draw_card(canvas: CanvasItem, rect: Rect2, skin: String, radius: float, shade := 0.0) -> void:
	var colors: Array = SKINS[skin]
	draw_surface(canvas, rect, colors[0], colors[1], colors[2], radius, shade)


## Same surface with explicit gradient and rim colors, for grade-coloured cards and panels.
static func draw_surface(canvas: CanvasItem, rect: Rect2, top_color: Color, bottom_color: Color, rim: Color,
		radius: float, shade := 0.0, rim_width := 2.5) -> void:
	var top: Color = top_color.lerp(Color.BLACK, shade) if shade > 0.0 else top_color.lightened(-shade)
	var bottom: Color = bottom_color.lerp(Color.BLACK, shade) if shade > 0.0 else bottom_color.lightened(-shade)
	var shadow := rounded(Rect2(rect.position + Vector2(0, 5), rect.size), radius)
	canvas.draw_colored_polygon(shadow, Color(0, 0, 0, 0.38))
	var outline := rounded(rect, radius)
	var fill := PackedColorArray()
	for point in outline:
		fill.append(top.lerp(bottom, clampf((point.y - rect.position.y) / rect.size.y, 0.0, 1.0)))
	canvas.draw_polygon(outline, fill)
	var gloss_rect := Rect2(rect.position + Vector2(4, 4), Vector2(rect.size.x - 8, rect.size.y * 0.46))
	var gloss := rounded(gloss_rect, maxf(radius - 4, 2))
	var sheen := PackedColorArray()
	for point in gloss:
		var depth := (point.y - gloss_rect.position.y) / gloss_rect.size.y
		sheen.append(Color(1, 1, 1, lerpf(0.20, 0.0, clampf(depth, 0.0, 1.0))))
	canvas.draw_polygon(gloss, sheen)
	outline.append(outline[0])
	canvas.draw_polyline(outline, rim, rim_width, true)


## Convex rounded-rectangle outline, clockwise from the top-right corner.
static func rounded(rect: Rect2, radius: float) -> PackedVector2Array:
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	var corners := [
		[rect.position + Vector2(rect.size.x - r, r), -PI * 0.5],
		[rect.end - Vector2(r, r), 0.0],
		[rect.position + Vector2(r, rect.size.y - r), PI * 0.5],
		[rect.position + Vector2(r, r), PI],
	]
	var points := PackedVector2Array()
	for corner in corners:
		for step in 7:
			var angle: float = corner[1] + PI * 0.5 * step / 6.0
			points.append(corner[0] + Vector2(cos(angle), sin(angle)) * r)
	return points


static func grouped(value: int) -> String:
	var digits := str(absi(value))
	var result := ""
	while digits.length() > 3:
		result = "," + digits.right(3) + result
		digits = digits.left(-3)
	return ("-" if value < 0 else "") + digits + result
