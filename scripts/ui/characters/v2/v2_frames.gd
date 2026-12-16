extends RefCounted
## PB-VISUAL-002 a prerendered frame set of the common player (tools/visual2/render_frames.py): one atlas, its mask
## atlas (R team colour, G skin, B hair at half size) and per frame the clip time, atlas rectangle, origin and anchors.
## Direct sets are in plate pixels of the direct camera; broadcast sets are relative to the feet in standing heights.
## Frame sets, the eligibility rule and each player's look come from data/characters/v2_characters.json.
## Display only: nothing here touches the judge, records or saves.

const DATA := "res://data/characters/v2_characters.json"
const SELF := "res://scripts/ui/characters/v2/v2_frames.gd"
const SHADER := preload("res://scripts/ui/characters/v2/v2_tint.gdshader")
const Skins := preload("res://scripts/ui/characters/character_skins.gd")
const Cast := preload("res://scripts/ui/characters/mesh/mesh_cast.gd")

static var _data: Dictionary = {}
static var _sets: Dictionary = {}

var texture: Texture2D
var mask: Texture2D
## [{t, clip, rect: Rect2, origin: Vector2, anchors: {name: Vector2}}], in file order (clip by clip, time order).
var frames: Array = []
## clip name -> [first index, last index + 1].
var clips: Dictionary = {}
## Atlas pixels per set unit (plate pixel or standing height).
var density := 1.0
var meta: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_data = parsed if parsed is Dictionary else {}
	return _data


static func enabled() -> bool:
	return bool(data().get("enabled", false))


## The frame set named in the data file ("batter", "pitcher", "fielder", ...), loaded once; null when missing.
static func named(set_name: String) -> RefCounted:
	if _sets.has(set_name):
		return _sets[set_name]
	var path: String = data().get("sets", {}).get(set_name, "")
	var frame_set: RefCounted = null
	if not path.is_empty() and FileAccess.file_exists(path):
		frame_set = load_set(path)
	_sets[set_name] = frame_set
	return frame_set


static func load_set(path: String) -> RefCounted:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not raw is Dictionary:
		return null
	var folder := path.get_base_dir() + "/"
	var result = load(SELF).new()
	result.meta = raw
	result.texture = load(folder + str(raw["atlas"]))
	result.mask = load(folder + str(raw["mask"]))
	result.density = float(raw["unit_px"]) if raw.has("unit_px") else float(raw.get("scale", 1.0))
	for entry: Dictionary in raw["frames"]:
		var rect: Array = entry["rect"]
		var anchors := {}
		for key in entry["anchors"]:
			anchors[key] = Vector2(float(entry["anchors"][key][0]), float(entry["anchors"][key][1]))
		var clip := str(entry.get("clip", ""))
		if not result.clips.has(clip):
			result.clips[clip] = [result.frames.size(), result.frames.size()]
		result.clips[clip][1] = result.frames.size() + 1
		result.frames.append({"t": float(entry["t"]), "clip": clip,
			"rect": Rect2(float(rect[0]), float(rect[1]), float(rect[2]), float(rect[3])),
			"origin": Vector2(float(entry["origin"][0]), float(entry["origin"][1])), "anchors": anchors})
	return result if result.texture != null and result.mask != null and not result.frames.is_empty() else null


## True when a generic batter (no stage skin, mesh skin or signature of its own) uses the common player.
static func batter_eligible(player_id: String) -> bool:
	return enabled() and named("batter") != null and not player_id.begins_with("signature-") \
		and Skins.stage_skin(player_id, "batter") == Skins.default_skin() \
		and Cast.batter_skin(player_id) == str(Cast.data()["batter"]["default"])


## True when a pitcher without a signature id or pitch uses the common player.
static func pitcher_eligible(player_id: String) -> bool:
	return enabled() and named("pitcher") != null and not player_id.begins_with("signature-") \
		and not Cast.data()["pitcher"].get("motions", {}).has(player_id)


## The broadcast frame set of a role, or null (that role keeps the Build 35 rig).
static func broadcast_set(role: String) -> RefCounted:
	if not enabled():
		return null
	return named(str(data().get("broadcast_roles", {}).get(role, "")))


## A player's skin and hair colours: the same original player id always gets the same pair.
static func look(player_id: String) -> Dictionary:
	var looks: Dictionary = data().get("looks", {})
	var skins: Array = looks.get("skin", ["#fcc0a0"])
	var hairs: Array = looks.get("hair", ["#2a2128"])
	var seed := absi(player_id.hash()) if not player_id.is_empty() else 0
	return {"skin": Color(str(skins[seed % skins.size()])), "hair": Color(str(hairs[(seed / 7) % hairs.size()]))}


## A tint material for this set (one per drawn character: it carries the team and look colours).
func material() -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = SHADER
	result.set_shader_parameter("mask_atlas", mask)
	var looks: Dictionary = data().get("looks", {})
	result.set_shader_parameter("base_skin", Color(str(looks.get("base_skin", "#fcc0a0"))))
	result.set_shader_parameter("base_hair", Color(str(looks.get("base_hair", "#2a2128"))))
	return result


static func dress(target: ShaderMaterial, team: Color, player_look: Dictionary) -> void:
	target.set_shader_parameter("team_color", team)
	target.set_shader_parameter("skin_color", player_look.get("skin", Color("#fcc0a0")))
	target.set_shader_parameter("hair_color", player_look.get("hair", Color("#2a2128")))


func has_clip(clip: String) -> bool:
	return clips.has(clip)


func length(clip := "") -> float:
	var info: Dictionary = meta.get("clips", {}).get(clip, {})
	if info.has("length"):
		return float(info["length"])
	var span: Array = clips.get(clip, [0, frames.size()])
	return float(frames[int(span[1]) - 1]["t"])


## The two frames around `time` in a clip and the weight of the second: [first, second, weight].
func bracket(time: float, clip := "") -> Array:
	var span: Array = clips.get(clip, [0, frames.size()])
	var low := int(span[0])
	var high := int(span[1]) - 1
	if time <= float(frames[low]["t"]):
		return [low, low, 0.0]
	if time >= float(frames[high]["t"]):
		var loops := bool(meta.get("clips", {}).get(clip, {}).get("loop", false))
		if loops:
			# A looping clip wraps from its last frame back to its first.
			var gap := length(clip) - float(frames[high]["t"])
			return [high, low, clampf((time - float(frames[high]["t"])) / maxf(gap, 0.0001), 0.0, 1.0)]
		return [high, high, 0.0]
	while high - low > 1:
		var middle := (low + high) / 2
		if float(frames[middle]["t"]) <= time:
			low = middle
		else:
			high = middle
	var t0 := float(frames[low]["t"])
	var t1 := float(frames[high]["t"])
	return [low, high, (time - t0) / maxf(t1 - t0, 0.0001)]


## The frame shown at `time` (the nearest).
func index_at(time: float, clip := "") -> int:
	var around := bracket(time, clip)
	return int(around[1]) if float(around[2]) >= 0.5 else int(around[0])


## An anchor at `time`, interpolated between the frames around it (set units); Vector2.INF when the set has none.
func anchor_at(time: float, key: String, clip := "") -> Vector2:
	var around := bracket(time, clip)
	var first: Dictionary = frames[int(around[0])]["anchors"]
	var second: Dictionary = frames[int(around[1])]["anchors"]
	if not first.has(key) or not second.has(key):
		return Vector2.INF
	return (first[key] as Vector2).lerp(second[key], float(around[2]))


func anchor(index: int, key: String) -> Vector2:
	return frames[index]["anchors"].get(key, Vector2.INF)


## The frame's rectangle in set units.
func frame_rect(index: int) -> Rect2:
	var frame: Dictionary = frames[index]
	return Rect2(frame["origin"], (frame["rect"] as Rect2).size / density)


## Draws a frame on `canvas` (whose material is this set's) in set units.
func draw(canvas: CanvasItem, index: int, modulate := Color.WHITE) -> void:
	canvas.draw_texture_rect_region(texture, frame_rect(index), frames[index]["rect"], modulate)
