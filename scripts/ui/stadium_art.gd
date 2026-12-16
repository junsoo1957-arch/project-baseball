extends RefCounted

const LABELS := ["Sunset stadium", "Indoor dome", "Indoor wide", "Dusk ballpark"]
const TEXTURES := [
	preload("res://assets/stadiums/outdoor_sunset.webp"),
	preload("res://assets/stadiums/indoor_dome.webp"),
	preload("res://assets/stadiums/indoor_wide.webp"),
	preload("res://assets/stadiums/v2/direct.webp")
]
## PB-VISUAL-002: the rendered dusk ballpark. Its camera matches the common player's frames, so it has its own
## framing (cover_v2) and anchors (data/ui/v2_park.json); MOUNDS and PLATES hold its rubber and plate shares too.
const V2 := 3
const V2_PARK := "res://data/ui/v2_park.json"
static var _park: Dictionary = {}
# The mound is the standing mark on the rubber, not the near edge of the dirt.
const MOUNDS := [Vector2(.516, .565), Vector2(.500, .705), Vector2(.500, .735), Vector2(.6013, .46)]
const PLATES := [Vector2(.500, .924), Vector2(.500, .915), Vector2(.500, .881), Vector2(.5395, .8734)]


## zoom > 1 enlarges the art about its home plate (PB-ART-003: the wide dome seen from behind the catcher).
static func cover(area: Vector2, index: int, zoom := 1.0) -> Rect2:
	if index == V2:
		return cover_v2(area)
	var source: Vector2 = TEXTURES[index].get_size()
	var scale := maxf(area.x / source.x, area.y / source.y)
	var rendered := source * scale
	var origin := (area - rendered) * .5
	if zoom != 1.0:
		var plate: Vector2 = origin + PLATES[index] * rendered
		rendered *= zoom
		origin = plate - PLATES[index] * rendered
	# Keep the image's home plate visible even on wide split-screen canvases.
	var home_y: float = origin.y + PLATES[index].y * rendered.y
	origin.y += minf(0.0, area.y * .93 - home_y)
	return Rect2(origin, rendered)


static func point(rect: Rect2, anchor: Vector2) -> Vector2:
	return rect.position + rect.size * anchor


static func park() -> Dictionary:
	if _park.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(V2_PARK))
		_park = parsed if parsed is Dictionary else {}
	return _park


## An anchor of the v2 park as a share of its image (Vector2.INF when unknown).
static func park_anchor(key: String) -> Vector2:
	var value: Array = park().get("anchors", {}).get(key, [])
	return Vector2(float(value[0]), float(value[1])) if value.size() == 2 else Vector2.INF


## PB-VISUAL-002: the v2 park covers the screen height (and width) like the other art, but never shows less than
## min_visible_x of its width: on a narrow screen (a folded phone) it fits that width instead, sits on the bottom
## edge and the sky above is filled from the image's top row (sky_fill). Horizontally it centres on focus_x
## (between the batter and the plate) inside the screen.
static func cover_v2(area: Vector2) -> Rect2:
	var info := park()
	var source: Vector2 = TEXTURES[V2].get_size()
	var scale := minf(area.y / source.y, area.x / (source.x * float(info.get("min_visible_x", .36))))
	scale = maxf(scale, area.x / source.x)
	var rendered := source * scale
	var x := clampf(area.x * .5 - float(info.get("focus_x", .5)) * rendered.x, area.x - rendered.x, 0.0)
	return Rect2(Vector2(x, area.y - rendered.y), rendered)


## Draws the strip above a v2 park rect that does not reach the top of the screen (its top row stretched up).
static func sky_fill(canvas: CanvasItem, rect: Rect2) -> void:
	if rect.position.y <= 0.0:
		return
	var texture: Texture2D = TEXTURES[V2]
	canvas.draw_texture_rect_region(texture, Rect2(rect.position.x, rect.position.y - 4000.0, rect.size.x, 4000.0),
		Rect2(0, 0, texture.get_width(), 1))
