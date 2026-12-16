extends RefCounted
## PB-ART-004-R1 broadcast stage backgrounds from data/ui/stadium_venues.json. A venue is one background image
## with its anchors (bases, fielders, batter's box, umpire, fence) and character sizes, so a new stadium or a
## portrait background is a data change. Display only.

const PATH := "res://data/ui/stadium_venues.json"
const POSITIONS := ["P", "C", "1B", "2B", "3B", "SS", "LF", "CF", "RF"]
const FIGURES := ["fielder", "pitcher", "catcher", "batter", "runner", "umpire"]

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data


## The broadcast venue, or a named one, with anchors as Vector2 and the texture loaded.
static func venue(id := "") -> Dictionary:
	var table: Dictionary = data().get("venues", {})
	if not table.has(id):
		id = data().get("broadcast", "")
	var raw: Dictionary = table[id]
	var fielders := {}
	for position in raw["fielders"]:
		fielders[position] = _vec(raw["fielders"][position])
	var bases := PackedVector2Array()
	for point in raw["bases"]:
		bases.append(_vec(point))
	return {"id": id, "texture": load(raw["texture"]), "visible": _vec(raw["visible"]),
		"top_bias": float(raw.get("top_bias", 0.5)), "backdrop_tint": Color(raw.get("backdrop_tint", "#3a5271")),
		"bases": bases, "fielders": fielders, "batter_box": _vec(raw["batter_box"]), "umpire": _vec(raw["umpire"]),
		"fence_y": float(raw["fence_y"]), "figures": raw["figures"], "depth": raw["depth"],
		"frame_shadows": bool(raw.get("frame_shadows", false))}


static func _vec(value: Array) -> Vector2:
	return Vector2(float(value[0]), float(value[1]))


static func validate(source: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	if int(source.get("schema_version", 0)) != 1:
		errors.append("schema_version must be 1")
	var venues: Dictionary = source.get("venues", {})
	if not venues.has(source.get("broadcast", "")):
		errors.append("broadcast names no venue")
	for id in venues:
		var raw: Dictionary = venues[id]
		if not ResourceLoader.exists(raw.get("texture", "")):
			errors.append("%s texture is missing" % id)
		var anchors: Array = raw.get("bases", []).duplicate()
		if anchors.size() != 4:
			errors.append("%s needs four bases" % id)
		for position in POSITIONS:
			if not raw.get("fielders", {}).has(position):
				errors.append("%s has no %s" % [id, position])
			else:
				anchors.append(raw["fielders"][position])
		anchors.append_array([raw.get("batter_box", []), raw.get("umpire", [])])
		for point in anchors:
			if not point is Array or point.size() != 2 or float(point[0]) < 0.0 or float(point[0]) > 1.0 \
					or float(point[1]) < 0.0 or float(point[1]) > 1.0:
				errors.append("%s has an anchor outside the image: %s" % [id, point])
		var visible: Array = raw.get("visible", [])
		if visible.size() != 2 or float(visible[0]) <= 0.0 or float(visible[0]) > 1.0 or float(visible[1]) <= 0.0 \
				or float(visible[1]) > 1.0:
			errors.append("%s visible must be two shares in (0, 1]" % id)
		for figure in FIGURES:
			if float(raw.get("figures", {}).get(figure, 0.0)) <= 0.0:
				errors.append("%s needs a %s height" % [id, figure])
		var depth: Dictionary = raw.get("depth", {})
		if float(depth.get("near_y", 0.0)) <= float(depth.get("far_y", 1.0)) or float(depth.get("far_scale", 0.0)) <= 0.0:
			errors.append("%s depth needs far_y < near_y and a positive far_scale" % id)
	return errors


## The drawn image rect for a stage of `size`: the visible share always fits, spare height goes by top_bias.
static func image_rect(info: Dictionary, size: Vector2) -> Rect2:
	var source: Vector2 = (info["texture"] as Texture2D).get_size()
	var visible: Vector2 = info["visible"]
	var scale := minf(size.x / (source.x * visible.x), size.y / (source.y * visible.y))
	var drawn := source * scale
	var top := size.y - drawn.y
	if top > 0.0:
		top *= float(info["top_bias"])
	return Rect2(Vector2((size.x - drawn.x) * 0.5, top), drawn)


## Character scale for an anchor's depth: far figures are smaller.
static func depth_scale(info: Dictionary, anchor_y: float) -> float:
	var depth: Dictionary = info["depth"]
	var near := float(depth["near_y"])
	var far := float(depth["far_y"])
	return lerpf(float(depth["far_scale"]), 1.0, clampf((anchor_y - far) / (near - far), 0.0, 1.0))
