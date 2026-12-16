extends "res://scripts/ui/characters/direct_batter.gd"
## PB-VISUAL-002 the common batter of the direct batting screen: prerendered frames of the 3D SD player
## (tools/visual2) seen through the direct camera, tinted in club colours with the player's own skin and hair.
## It keeps DirectBatter's clocks unchanged (approach, swing, take, return, home-run hold): the swing frames are on
## the same clock as the Build 35 swing clip, so the batter shows the frame at the clip time DirectBatter computes.
## The mesh rig stays as the clock source but is hidden and no longer posed. An off-centre ball is met by the body
## leaning (a shear about the feet, at most MAX_LEAN of the height) and then a short shift. Display only.

const Frames := preload("res://scripts/ui/characters/v2/v2_frames.gd")

## Seconds of a swing that is returning to the stance: the clip plays on, then crossfades into the stance.
const FADE_SHARE := 0.3

var frames: RefCounted
## Field pixels per plate pixel of the frame set, and the field position of the park image's top-left corner.
var plate_scale := 0.0
var park_origin := Vector2.ZERO
## On the v2 park the batter stands where it was rendered (feet on the drawn box). The bat's sweet spot at contact
## misses the plate crossing by this much; the swing leans it in (see _swing_weight), so the stance is untouched.
var _bias := Vector2.ZERO
var _frame := 0
var _fade_index := -1
var _fade := 0.0
var _origin := Vector2.ZERO
var _scale := 1.0
var _look: Dictionary = {}
var _sprite: Node2D


func _init() -> void:
	super._init()
	_review_art_enabled = false
	frames = Frames.named("batter")
	_sprite = Node2D.new()
	_sprite.name = "Frames"
	_lean.add_child(_sprite)
	_sprite.material = frames.material()
	_sprite.draw.connect(_draw_frame)


func setup(player: String, kit: Dictionary) -> void:
	super.setup(player, kit)
	rig.visible = false
	_look = Frames.look(player)
	_tint()


## The common batter has no review layer (its frames are the art).
func set_review_art_enabled(_enabled: bool) -> void:
	pass


func set_kit(kit: Dictionary) -> void:
	super.set_kit(kit)
	_tint()


func _tint() -> void:
	if _sprite != null:
		Frames.dress(_sprite.material, _kit.get("main", Color("#1d2c52")), _look)


## On the v2 park the frames keep the park's own scale and place (plate_scale, park_origin) and the swing leans the
## sweet spot onto the plate crossing; elsewhere the batter stands as tall as the style asks, placed so that the sweet
## spot of the contact frame meets the crossing.
func arrange(crossing: Vector2, zone_unit: Vector2, field_size: Vector2) -> void:
	_crossing = crossing
	_zone_unit = zone_unit
	_field_size = field_size
	var standing: float = frames.anchor(0, "feet").y - frames.anchor(0, "head").y
	_scale = plate_scale if plate_scale > 0.0 else minf(field_size.y * float(style.get("height", 0.36)),
		field_size.x * float(style.get("max_width", 0.62))) / (standing * 1.25)
	_height = standing * 1.25 * _scale
	_origin = crossing - _anchor(_contact_time(), "sweet") * _scale
	_bias = Vector2.ZERO
	if plate_scale > 0.0:
		_bias = _origin - park_origin
		_origin = park_origin
	_sprite.position = _origin
	_sprite.scale = Vector2(_scale, _scale)
	_lean.transform = Transform2D.IDENTITY
	_trail.clear()
	_show(_shown)


func _show(time: float, reach := Vector2.ZERO) -> void:
	_shown = clampf(time, 0.0, driver.length)
	_frame = frames.index_at(_shown)
	_fade_index = -1
	_lean_toward(reach + _bias * _swing_weight(_shown), _point("sweet"))
	_sprite.queue_redraw()


## 0 in the stance, 1 from the launch through the contact, back to 0 over the finish: how much of _bias applies.
func _swing_weight(time: float) -> float:
	var launch := driver.event("launch")
	var contact := _contact_time()
	return smoothstep(launch - 0.35, launch, time) * (1.0 - smoothstep(contact + 0.05, contact + 0.45, time))


## A forward blend from clip time `from` to `to` (DirectBatter's take and return). Before the swing has launched the
## batter unloads back along the clip; a swing under way plays on to its end and then crossfades into the stance.
func _show_blend(from: float, to: float, w: float, _seconds: float, _reach := Vector2.ZERO) -> void:
	if from <= driver.event("launch"):
		_shown = lerpf(from, to, w)
		_frame = frames.index_at(_shown)
		_fade_index = -1
	else:
		var play := clampf(w / (1.0 - FADE_SHARE), 0.0, 1.0)
		_shown = lerpf(from, driver.length, play)
		_frame = frames.index_at(_shown)
		_fade = smoothstep(1.0 - FADE_SHARE, 1.0, w)
		_fade_index = frames.index_at(to) if _fade > 0.0 else -1
	_lean_toward(_bias * _swing_weight(_shown), _point("sweet"))
	_sprite.queue_redraw()


func _bat_path(from: float, to: float) -> Array:
	var path := []
	for i in SMEAR_SAMPLES:
		var time := lerpf(from, to, float(i) / float(SMEAR_SAMPLES - 1))
		path.append([_set_point(_anchor(time, "hands")), _set_point(_anchor(time, "tip"))])
	return path


func _point(key: String) -> Vector2:
	return _origin + _anchor(_shown, key) * _scale


## An anchor of the frames at clip `time` in set units ("hands" is the middle of the two hands).
func _anchor(time: float, key: String) -> Vector2:
	if key == "hands":
		return (frames.anchor_at(time, "hand_l") + frames.anchor_at(time, "hand_r")) * 0.5
	return frames.anchor_at(time, key)


func _set_point(point: Vector2) -> Vector2:
	return _lean.transform * (_origin + point * _scale)


func _to_field(point: Vector2) -> Vector2:
	return _lean.transform * point


func _feet() -> Vector2:
	return _point("feet")


func points() -> Dictionary:
	var hands := _to_field(_point("hands"))
	return {"tip": _to_field(_point("tip")), "sweet": _to_field(_point("sweet")), "hands": hands, "grip": hands,
		"feet": _to_field(_feet()), "head": _to_field(_point("head"))}


## The frame shown now (index into the set), for tests and captures.
func frame_index() -> int:
	return _frame


func _draw() -> void:
	# The frames carry their own ground shadow.
	pass


func _draw_frame() -> void:
	if _fade_index >= 0 and _fade >= 1.0:
		frames.draw(_sprite, _fade_index)
		return
	frames.draw(_sprite, _frame)
	if _fade_index >= 0:
		frames.draw(_sprite, _fade_index, Color(1, 1, 1, _fade))
