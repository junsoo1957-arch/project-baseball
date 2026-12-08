extends RefCounted
## PB-ANIM-002 prototype motion driver (not used by matches). Poses a BallPlayerRig from key poses with:
##   - per-segment timing curves (holds, slow-in anticipation, explosive accelerations, overshooting settles),
##   - per-bone lag so joints break in sequence (hips -> torso -> shoulder -> elbow -> hand -> bat),
##   - a body-turn channel: shoulders and hips rotate about the vertical axis, so their width foreshortens,
##     the far side rises and its limbs draw behind the torso (2.5D cut-out turn without new drawings),
##   - squash and stretch on the whole body about the feet.
## Hand and foot targets, the bat angle and the turn are interpolated per field and solved by IK every frame.
## Key fields are those of rig_clips.json plus: over (limbs such as "leg_l" drawn in front of the body), turn and hips (degrees about the vertical axis), squash (+ squash,
## - stretch), ease ("hold", "linear", "in", "out", "inout", "back", "snap") and power (curve strength).
## The motion is a pure function of time: sample(t) gives the same pose every time.

const Library := preload("res://scripts/ui/characters/rig_library.gd")
## Screen rise per unit of depth for parts turned away from the camera (the camera looks slightly down).
const DEPTH_RISE := 0.22
## Limbs whose shoulder or hip is turned further back than this (rig pixels) draw behind the torso.
const BEHIND := 18.0
const ARMS := {"arm_upper_r": ["arm_upper_r", "arm_lower_r", "hand_r", "bat", "prop_r"],
	"arm_upper_l": ["arm_upper_l", "arm_lower_l", "hand_l", "glove", "prop_l"]}

var view := ""
var length := 0.0
var loop := false
var events: Dictionary = {}
var _times: PackedFloat32Array = []
var _eases: Array = []
var _powers: PackedFloat32Array = []
## Per key: the full state (values carried forward). Angles are authored as continuous numbers (no wrapping),
## so a swing keeps turning the same way through contact.
var _states: Array = []
var _lag: Dictionary = {}


## data: {"view", "length", "loop", "events", "lag": {field: seconds}, "keys": [...]} (keys carry values forward).
func _init(data: Dictionary) -> void:
	view = data["view"]
	length = float(data["length"])
	loop = bool(data.get("loop", false))
	events = data.get("events", {})
	_lag = data.get("lag", {})
	var state := Library.rest_state(view)
	state.merge({"turn": 0.0, "hips": 0.0, "squash": 0.0, "batlen": 1.0, "spine": 0.0, "head": 0.0,
		"bat": 0.0, "glove": 0.0, "foot_r_angle": 0.0, "foot_l_angle": 0.0, "over": []}, true)
	for key in data["keys"]:
		var bends: Dictionary = state["bend"].duplicate()
		bends.merge(key.get("bend", {}), true)
		state.merge(key, true)
		state["bend"] = bends
		_states.append(state.duplicate(true))
		_times.append(float(key["t"]))
		_eases.append(str(key.get("ease", "inout")))
		_powers.append(float(key.get("power", 2.0)))


## The interpolated key state at time t: each field with its own lag, so joints break in sequence.
func state_at(t: float) -> Dictionary:
	var out := {}
	for field in _states[0]:
		if field in ["t", "ease", "power", "pose"]:
			continue
		if field in ["bend", "over"]:
			out[field] = _pick(field, t)
		else:
			out[field] = _field(field, t)
	return out


func _local_time(field: String, t: float) -> float:
	t -= float(_lag.get(field, 0.0))
	return fposmod(t, length) if loop else clampf(t, 0.0, length)


func _segment(t: float) -> Vector2:
	var last := _times.size() - 1
	if t <= _times[0]:
		return Vector2(0, 0.0)
	if t >= _times[last]:
		return Vector2(last, 0.0)
	var i := 0
	while i < last and _times[i + 1] <= t:
		i += 1
	return Vector2(i, (t - _times[i]) / (_times[i + 1] - _times[i]))


func _pick(field: String, t: float) -> Variant:
	var seg := _segment(_local_time(field, t))
	var i := int(seg.x)
	return _states[mini(i + (1 if seg.y >= 0.5 else 0), _states.size() - 1)][field]


func _field(field: String, t: float) -> Variant:
	var seg := _segment(_local_time(field, t))
	var i := int(seg.x)
	var last := _states.size() - 1
	if i >= last:
		return _num(_states[last][field])
	var u := curve(_eases[i + 1], seg.y, _powers[i + 1])
	var a: Variant = _num(_states[i][field])
	var b: Variant = _num(_states[i + 1][field])
	if _eases[i + 1] == "hold":
		return lerp(a, b, u)
	# Catmull-Rom through the neighbouring keys keeps passing keys smooth; ends and holds flatten the tangent.
	var p0: Variant = a if i == 0 or _eases[i] == "hold" else _num(_states[i - 1][field])
	var p3: Variant = b if i + 2 > last or _eases[i + 2] == "hold" else _num(_states[i + 2][field])
	var u2 := u * u
	var u3 := u2 * u
	return 0.5 * ((2.0 * a) + (-p0 + b) * u + (2.0 * p0 - 5.0 * a + 4.0 * b - p3) * u2 + (-p0 + 3.0 * a - 3.0 * b + p3) * u3)


static func _num(value: Variant) -> Variant:
	if value is Array:
		return Vector2(float(value[0]), float(value[1]))
	return float(value)


## Bone rotations ("r:<bone>"), root/pelvis positions ("p:<bone>"), turned shoulder and hip joints ("j:<bone>")
## and the turn channels for one key state.
static func solve(view_name: String, state: Dictionary) -> Dictionary:
	var offsets := Library.rest(view_name)
	var bends: Dictionary = Library.spec()["views"][view_name]["bend"].duplicate()
	bends.merge(state.get("bend", {}), true)
	var turn := deg_to_rad(float(state.get("turn", 0.0)))
	var hips := deg_to_rad(float(state.get("hips", 0.0)))
	var pelvis: Vector2 = offsets["pelvis"] + _vec(state.get("pelvis", [0, 0]))
	var spine := deg_to_rad(float(state.get("spine", 0.0)))
	var waist: Vector2 = pelvis + offsets["spine"]
	var out := {"r:root": 0.0, "r:pelvis": 0.0, "r:spine": spine, "r:head": deg_to_rad(float(state.get("head", 0.0))),
		"p:root": offsets["root"] + _vec(state.get("root", [0, 0])), "p:pelvis": pelvis,
		"c:turn": turn, "c:hips": hips, "c:squash": float(state.get("squash", 0.0)),
		"c:batlen": float(state.get("batlen", 1.0))}
	for limb in Library.LIMBS:
		var chain: Array = Library.LIMBS[limb]
		var is_arm: bool = limb.begins_with("arm")
		var joint_offset := turned(offsets[chain[0]], turn if is_arm else hips)
		out["j:" + chain[0]] = joint_offset
		var joint: Vector2 = waist + joint_offset.rotated(spine) if is_arm else pelvis + joint_offset
		var parent := spine if is_arm else 0.0
		var angles := Library.two_bone(joint, _vec(state[chain[2]]), offsets[chain[1]].length(),
			offsets[chain[2]].length(), float(bends[limb]))
		out["r:" + chain[0]] = angles.x - parent
		out["r:" + chain[1]] = angles.y - angles.x
		var end_rotation := angles.y
		if chain[2] == "hand_r" and state.has("bat"):
			end_rotation = deg_to_rad(float(state["bat"]))
		elif chain[2] == "hand_l" and state.has("glove"):
			end_rotation = deg_to_rad(float(state["glove"]))
		elif chain[2].begins_with("foot"):
			end_rotation = deg_to_rad(float(state.get(chain[2] + "_angle", 0.0)))
		out["r:" + chain[2]] = end_rotation - angles.y
	return out


## A shoulder or hip offset turned by `angle` about the vertical axis: narrower, and higher when turned away.
static func turned(offset: Vector2, angle: float) -> Vector2:
	return Vector2(offset.x * cos(angle), offset.y - offset.x * sin(angle) * DEPTH_RISE)


## How far back (rig pixels, + = away from the camera) a joint is turned.
static func depth(offset: Vector2, angle: float) -> float:
	return offset.x * sin(angle)


static func _vec(value: Variant) -> Vector2:
	if value is Vector2:
		return value
	return Vector2(float(value[0]), float(value[1])) if value is Array else Vector2.ZERO


static func curve(kind: String, u: float, power: float) -> float:
	u = clampf(u, 0.0, 1.0)
	match kind:
		"hold":
			return 0.0 if u < 1.0 else 1.0
		"linear":
			return u
		"in":
			return pow(u, power)
		"out":
			return 1.0 - pow(1.0 - u, power)
		"back":
			# Overshoots by about 10% * power before settling.
			var s := 1.2 * power
			var v := u - 1.0
			return 1.0 + v * v * ((s + 1.0) * v + s)
		"snap":
			# Explosive: almost all of the move happens in the first third.
			return 1.0 - pow(1.0 - u, power * 2.5)
		_:
			return pow(u, power) / (pow(u, power) + pow(1.0 - u, power))


## Poses `rig` (a BallPlayerRig of this motion's view) at time t.
func apply(rig: Node2D, t: float) -> void:
	pose_state(rig, state_at(t))


## Poses `rig` from one key state.
func pose_state(rig: Node2D, state: Dictionary) -> void:
	var solved := solve(view, state)
	var bones: Dictionary = rig._bones
	for bone in bones:
		bones[bone].rotation = solved["r:" + bone]
	bones["root"].position = solved["p:root"]
	bones["pelvis"].position = solved["p:pelvis"]
	var offsets := Library.rest(view)
	for joint in ["arm_upper_r", "arm_upper_l", "leg_upper_r", "leg_upper_l"]:
		bones[joint].position = solved["j:" + joint]
	var squash: float = solved["c:squash"]
	bones["root"].scale = Vector2(1.0 + squash * 0.6, 1.0 - squash)
	rig._sync()
	_foreshorten(rig, solved["c:turn"], solved["c:hips"], offsets, state.get("over", []))
	var sprites: Dictionary = rig._sprites
	if sprites.has("bat") and rig._drawn.get("bat", false):
		sprites["bat"].transform = rig._local["hand_r"] \
			* Transform2D(0.0, Vector2(1.0, solved["c:batlen"]), 0.0, Vector2.ZERO) * rig._part_scale["bat"]


## Narrows the torso and pelvis drawings with the turn and sends the far arm or leg behind the body.
func _foreshorten(rig: Node2D, turn: float, hips: float, offsets: Dictionary, over: Array) -> void:
	var sprites: Dictionary = rig._sprites
	var local: Dictionary = rig._local
	for slot in ["torso", "pelvis"]:
		if sprites.has(slot) and rig._drawn.get(slot, false):
			var narrow := lerpf(0.62, 1.0, absf(cos(turn if slot == "torso" else hips)))
			sprites[slot].transform = local[Library.spec()["parts"][slot]["bone"]] \
				* Transform2D(0.0, Vector2(narrow, 1.0), 0.0, Vector2.ZERO) * rig._part_scale[slot]
	for joint in ARMS:
		var back := depth(offsets[joint], turn) > BEHIND
		for slot in ARMS[joint]:
			if sprites.has(slot) and slot != "bat":
				var base: int = sprites[slot].get_meta("base_z", 0)
				sprites[slot].z_index = base + 2 if ("arm_" + joint.right(1)) in over else (base - 2 if back else base)
	for side in ["r", "l"]:
		var back := depth(offsets["leg_upper_" + side], hips) > BEHIND * 0.6
		for slot in ["leg_upper_" + side, "leg_lower_" + side, "foot_" + side]:
			if sprites.has(slot):
				var base_leg: int = sprites[slot].get_meta("base_z", 0)
				sprites[slot].z_index = base_leg + 1 if ("leg_" + side) in over else base_leg - (3 if back else 1)


## Remembers each sprite's skin z order so turns can restore it.
## The parts layer is lifted so parts sent behind the torso still draw above the scenery; the bat stays in front.
static func prepare(rig: Node2D) -> void:
	rig.get_node("Parts").z_index = 4
	if rig._sprites.has("bat"):
		rig._sprites["bat"].z_index = 3
	for slot in rig._sprites:
		var sprite: Sprite2D = rig._sprites[slot]
		sprite.set_meta("base_z", sprite.z_index)
