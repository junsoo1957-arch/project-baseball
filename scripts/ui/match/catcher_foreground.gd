extends Control
## Catcher seen from behind for the catcher-rear live camera, kept below the strike zone and cropped by the
## bottom edge. PB-ART-004-R1: the PB-ART-003 drawing is replaced by the shared 2D bone rig (catcher role) in
## the fielding club's colours; it crouches and reaches for every pitch that is not put in play. Display only.
## PB-CHAR-002: drawn from the close-up tier and in the fielding catcher's own skin when kit carries
## "catcher_player_id" (MatchDirector.direct_info()).

const Rig := preload("res://scripts/ui/characters/ball_player_rig.gd")
const Library := preload("res://scripts/ui/characters/rig_library.gd")
const Skins := preload("res://scripts/ui/characters/character_skins.gd")
## Rig height and foot position as shares of this control's height: only helmet and shoulders stay in frame.
const HEIGHT := 0.34
const FOOT := 1.17

var kit: Dictionary = {}:
	set(value):
		kit = value
		if _rig != null:
			_rig.set_kit(value)
			_rig.set_skin(Skins.skin_for(value.get("catcher_player_id", ""), "catcher"))
		_arrange()

## PB-ANIM-001: how far the glove and the upper body may travel toward the ball, in rig pixels.
const MAX_REACH := 210.0
const MAX_RISE := 120.0

var _rig: Node2D
var _clock := 0.0
var _catch := -1.0
var _target := Vector2.INF
var _arrival_mitt := Vector2.INF
var _mitt_layers := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_rig = Rig.new()
	add_child(_rig)
	_rig.setup("catcher", Skins.skin_for(kit.get("catcher_player_id", ""), "catcher"), kit, "close")
	resized.connect(_arrange)
	_arrange()


func _arrange() -> void:
	if _rig == null:
		return
	_rig.visible = not kit.is_empty() and size.y >= 40.0
	_rig.place(Vector2(size.x * 0.5, size.y * FOOT), size.y * HEIGHT)
	_arrival_mitt = Vector2.INF


## Seconds since the pitch reached the glove (negative before it arrives); below zero the catcher waits.
## PB-ANIM-001: with `target` (this control's coordinates, where the pitch crosses the plate) the catcher rises
## and reaches the glove toward it, gives with the catch and settles back into the crouch.
func receive(seconds_after_arrival: float, target := Vector2.INF) -> void:
	var changed := target != _target
	_catch = seconds_after_arrival
	_target = target
	if _rig != null and _rig.visible and target.is_finite() and (changed or not _arrival_mitt.is_finite()):
		# Sample the receiving pose once. Its socket is the flight destination even while the glove is still rising.
		var catch_at := Library.event_time("back/catch", "catch")
		_rig.pose("catch", catch_at)
		_catch = 0.0
		_reach_for_ball(catch_at)
		_arrival_mitt = mitt()
		_catch = seconds_after_arrival
		_process(0.0)


func arrival_mitt() -> Vector2:
	return _arrival_mitt


func _process(delta: float) -> void:
	if _rig == null or not is_visible_in_tree():
		return
	_clock += delta
	var catch_at := Library.event_time("back/catch", "catch")
	if _catch > -catch_at and _catch < Library.clip_length("back/catch") - catch_at:
		_rig.pose("catch", catch_at + _catch)
		if _target.is_finite():
			_reach_for_ball(catch_at)
	else:
		_raise_mitt(false)
		_rig.pose("crouch", _clock)


## The mitt's position in this control's coordinates, where the drawn ball ends.
func mitt() -> Vector2:
	return _rig.bone_point("hand_l") if _rig != null and _rig.visible else Vector2.INF


func _reach_for_ball(catch_at: float) -> void:
	var weight := smoothstep(-catch_at, -.03, _catch) * (1.0 - smoothstep(.12, .28, _catch))
	var unit: float = absf(_rig.scale.y)
	_raise_mitt(weight > .35)
	if weight <= 0.0 or unit <= 0.0:
		return
	var wanted: Vector2 = (_target - _rig.bone_point("hand_l")) / unit
	var rise := Vector2(0, clampf(wanted.y * .45, -MAX_RISE, 0.0))
	var arm: Vector2 = (wanted - rise).limit_length(MAX_REACH)
	# The mitt gives a little toward the body as the ball arrives.
	arm.y += 9.0 * sin(PI * clampf(_catch / .1, 0.0, 1.0))
	_rig.reach(arm * weight, 0.0, rise * weight)


## Seen from behind, the raised mitt and its arm are drawn over the helmet while they reach up for the ball.
## The skin's own layer order comes back afterwards.
func _raise_mitt(raised: bool) -> void:
	if raised == not _mitt_layers.is_empty():
		return
	for slot in ["arm_upper_l", "arm_lower_l", "glove"]:
		var part: Sprite2D = _rig.sprite(slot)
		if part == null:
			continue
		if raised:
			_mitt_layers[slot] = part.z_index
			part.z_index = 3
		else:
			part.z_index = int(_mitt_layers.get(slot, part.z_index))
	if not raised:
		_mitt_layers.clear()
