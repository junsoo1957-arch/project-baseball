extends RefCounted

const LABELS := ["Sunset stadium", "Indoor dome", "Indoor wide"]
const TEXTURES := [
	preload("res://assets/stadiums/outdoor_sunset.webp"),
	preload("res://assets/stadiums/indoor_dome.webp"),
	preload("res://assets/stadiums/indoor_wide.webp")
]
# The mound is the standing mark on the rubber, not the near edge of the dirt.
const MOUNDS := [Vector2(.516, .565), Vector2(.500, .705), Vector2(.500, .735)]
const PLATES := [Vector2(.500, .924), Vector2(.500, .915), Vector2(.500, .881)]


## zoom > 1 enlarges the art about its home plate (PB-ART-003: the wide dome seen from behind the catcher).
static func cover(area: Vector2, index: int, zoom := 1.0) -> Rect2:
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
