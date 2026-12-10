extends RefCounted
## 2.5D swing driver (PB-ANIM-003; in the game since PB-INTEGRATION-007, prototypes/anim_003 extends it).
## Turns the key poses of swing.json into bone poses for the mesh rig (mesh_rig.gd), independent of the skin, so any
## body art drawn on the same bind pose plays the same motion.
##   - Key fields are interpolated with per-key easing; each field may lag (hips lead, then shoulders, hands, cello).
##   - Feet: the planted back foot is keyed by its toe, so a heel lift pivots on the toe and the foot never slides;
##     foot channels never overshoot between keys.
##   - Arms reach the cello grip by two-bone IK; the lower hand sits a fixed spacing down the handle. Arms may
##     stretch a little (cartoon reach); past that the shoulder slides toward the grip (rig.shoulder_reach), so the
##     hands never leave the grip or their forearms.
##   - Turn: shoulder and hip joints move on circles about the spine, the head and hair shift and narrow with the
##     head's share of the turn (an affine twist carried by the bones), and the rig swaps the torso drawing.
##   - Secondary motion: hair, ribbon and coat tails are verlet chains simulated at a fixed 240 Hz step from the
##     start of the clip, so pose_at(t) is the same whatever order times are asked in. A turn about the spine
##     barely moves a chain's anchor on screen, so each chain also takes a push from the turn (or hips) speed:
##     it lags the rotation, flares outward and overshoots when the rotation stops (spec "swing", "lift").
##   - Prop foreshortening (R1): the cello never shortens below rig.prop_min_len, and as it shortens toward the
##     camera it widens (rig.prop_near_gain), so it does not shrink suddenly.
##   - Hands (R1): each fist sits on its grip point and turns partly with the cello (rig.hand_follow), keeping the
##     wrap it has around the handle at the stance.
##   - Arm depth (R2): keys reach_r / reach_l (0..1) say how far an arm points along the camera axis (toward the
##     pitcher at the extension). Its bones shorten to 1 - (1 - rig.arm_near_share) * reach on screen, so the IK
##     bends it less, and pose.arm_share tells the rig to show the foreshortened drawing.
##   - pose.head_turn and pose.head_twist (centre, angle, radius) let the rig pick and skin head drawings by angle.
## PB-ANIM-004: the pitcher driver (pitch_driver.gd) extends this one: it reuses the key
## interpolation, lags, IK, twist and the spring chains and overrides solve(), _prepare(), _planted() and _picked().
## PB-ANIM-005-R1: a motion with "arms": "constrained" takes its arms from arm_solver.gd (no rubber stretch: a grip out
## of reach slides the shoulder and then the bat toward the body, pose.grip_shift; continuous elbow swivel; wrist
## limit). Its swivel curves and fist wraps are baked offline into the motion (swivel_bake, tools/bake_arm_swivels.gd),
## so run time reads them back by clip time and does no search and no set-up solve. Motions without the flag (the
## PB-ANIM-003/004 prototypes) keep the earlier arm.

const STEP := 1.0 / 240.0
const DEPTH_RISE := 0.22
## Fields interpolated without neighbour tangents (no overshoot): positions that must hold still between equal keys.
const PLANTED := ["toe_r", "foot_l", "foot_r_angle", "foot_l_angle"]
const PICKED := ["layers", "elbow_r", "elbow_l", "pose"]
## Fields the held prop needs (prop_at: the smear and ghosts sample past times without the whole body).
const PROP_FIELDS := ["grip", "cello", "cello_len"]
## Most an arm may stretch (cartoon reach) before the shoulder has to slide toward the grip.
const ARM_STRETCH := 1.4
## Constrained arms: the fields the grip shift needs besides PROP_FIELDS (shoulders: chest, lean, turn, arm depth).
const SHOULDER_FIELDS := ["pelvis", "tilt", "spine", "turn", "reach_r", "reach_l"]
const ArmSolver := preload("res://scripts/ui/characters/mesh/arm_solver.gd")

var length := 0.0
var events: Dictionary = {}
var rig: Dictionary = {}
var _times: PackedFloat32Array = []
var _eases: Array = []
var _powers: PackedFloat32Array = []
var _states: Array = []
var _lag: Dictionary = {}
var _rest: Dictionary = {}
var _tails: Dictionary = {}
var _parent: Dictionary = {}
var _len: Dictionary = {}
var _bend: Dictionary = {}
var _chains: Array = []
## PB-INTEGRATION-007 (game): when the asked time goes back, keep the chains instead of re-simulating from 0
## (pose_at then depends on the order of times asked; the prototypes keep it off).
var continuous := false
var _sim_time := -1.0
var _sim: Dictionary = {}
var _hand_wrap: Dictionary = {}
var _sim_turn := {}
var _planted_fields: Array = PLANTED
var _picked_fields: Array = PICKED
## PB-ANIM-005-R1 constrained arms ("arms": "constrained"), the stored swivel_bake and whether a bake is being made.
var constrained := false
var _bake: Dictionary = {}
var _baking := false


func _init(rig_data: Dictionary, motion: Dictionary) -> void:
	rig = rig_data
	constrained = str(motion.get("arms", "")) == "constrained"
	if constrained:
		motion = ArmSolver.add_swivels(motion)
		_bake = motion.get("swivel_bake", {})
	length = float(motion["length"])
	events = motion.get("events", {})
	_lag = motion.get("lag", {})
	for bone in rig["bones"]:
		var head := _vec(bone[2])
		var tail := _vec(bone[3])
		_rest[bone[0]] = Transform2D((tail - head).angle(), head)
		_tails[bone[0]] = tail
		_parent[bone[0]] = bone[1]
		_len[bone[0]] = head.distance_to(tail)
	for side in ["r", "l"]:
		# Knee bend that reproduces the bind pose (the B01 stance).
		var hip: Vector2 = _rest["leg_upper_" + side].origin
		var knee: Vector2 = _rest["leg_lower_" + side].origin
		var ankle: Vector2 = _rest["foot_" + side].origin
		_bend["leg_" + side] = 1.0 if (ankle - hip).cross(knee - hip) < 0.0 else -1.0
	for chain_name in rig.get("springs", {}):
		var spec: Dictionary = rig["springs"][chain_name]
		var bones: Array = spec["bones"]
		var anchor: String = _parent[bones[0]]
		var points: Array = [_rest[bones[0]].origin]
		for bone in bones:
			points.append(_tails[bone])
		var local := []
		for p in points:
			local.append(_rest[anchor].affine_inverse() * p)
		_chains.append({"name": chain_name, "bones": bones, "anchor": anchor, "local": local, "spec": spec})
	var state := {"pelvis": _rest["pelvis"].origin, "tilt": 0.0, "spine": 0.0, "turn": 0.0, "hips": 0.0, "head": 0.0,
		"head_turn": 0.0, "grip": Vector2.ZERO, "cello": 0.0, "cello_len": 1.0, "toe_r": _tails["foot_r"],
		"foot_r_angle": 0.0, "foot_l": _rest["foot_l"].origin, "foot_l_angle": 0.0, "elbow_r": -1.0,
		"elbow_l": -1.0, "layers": {}, "pose": "", "reach_r": 0.0, "reach_l": 0.0}
	_default_state(state)
	for key in motion["keys"]:
		for field in key:
			if field in ["t", "ease", "power"]:
				continue
			state[field] = _value(key[field])
		_states.append(state.duplicate(true))
		_times.append(float(key["t"]))
		_eases.append(str(key.get("ease", "inout")))
		_powers.append(float(key.get("power", 2.0)))
	_planted_fields = _planted()
	_picked_fields = _picked()
	_prepare()


## Key fields every key state starts from; a subclass adds its own. Constrained arms add the swivel channels.
func _default_state(state: Dictionary) -> void:
	if constrained:
		state["swivel_r"] = -1.0
		state["swivel_l"] = -1.0


## Fields interpolated without overshoot (planted feet); a subclass names its own.
func _planted() -> Array:
	return PLANTED


## Fields that switch at the segment midpoint instead of blending.
func _picked() -> Array:
	return PICKED


## Once the keys are read: the fists' wrap around the handle at the stance (the angle between the cello axis and
## each forearm). Constrained arms read it from the bake (tools/bake_arm_swivels.gd stores it with the swivels).
func _prepare() -> void:
	if _bake.has("wrap"):
		for side: String in ["r", "l"]:
			_hand_wrap[side] = float(_bake["wrap"][side])
		return
	var stance := solve(state_at(0.0))
	for side: String in ["r", "l"]:
		_hand_wrap[side] = angle_difference(stance["bones"]["arm_lower_" + side].get_rotation(),
			(stance["prop"]["axis"] as Vector2).angle())


## Key fields the spring steps need (empty: all); a subclass whose chains hang from a few bones names them.
func _sim_fields() -> Array:
	return []


## Bones the spring steps read (the chain anchors) for one key state; the full solve unless a subclass has a cheaper
## one.
func _sim_bones(s: Dictionary) -> Dictionary:
	return solve(s)["bones"]


## Time of a named event (visual contact includes the cello's lag).
func event(name: String) -> float:
	return float(events.get(name, 0.0))


## The interpolated key fields at time t (each field shifted by its lag); `fields` limits the work to some fields.
func state_at(t: float, fields: Array = []) -> Dictionary:
	var out := {}
	for field in (fields if not fields.is_empty() else _states[0].keys()):
		var local_t := clampf(t - float(_lag.get(field, 0.0)), 0.0, length)
		var seg := _segment(local_t)
		var i := int(seg.x)
		var last := _states.size() - 1
		if field in _picked_fields:
			out[field] = _states[mini(i + (1 if seg.y >= 0.5 else 0), last)][field]
			continue
		if i >= last:
			out[field] = _states[last][field]
			continue
		var u := curve(_eases[i + 1], seg.y, _powers[i + 1])
		var a: Variant = _states[i][field]
		var b: Variant = _states[i + 1][field]
		if field in _planted_fields or _eases[i + 1] == "hold" or _same(a, b):
			out[field] = a if _same(a, b) else lerp(a, b, u)
			continue
		var p0: Variant = a if i == 0 or _eases[i] == "hold" else _states[i - 1][field]
		var p3: Variant = b if i + 2 > last or _eases[i + 2] == "hold" else _states[i + 2][field]
		var u2 := u * u
		var u3 := u2 * u
		out[field] = 0.5 * ((2.0 * a) + (-p0 + b) * u + (2.0 * p0 - 5.0 * a + 4.0 * b - p3) * u2 \
			+ (-p0 + 3.0 * a - 3.0 * b + p3) * u3)
	if constrained and not _baking and not _bake.is_empty():
		var at := clampf(t, 0.0, length)
		for side in ["r", "l"]:
			if out.has("swivel_" + side):
				out["swivel_" + side] = ArmSolver.read_bake(_bake, side, at)
	return out


## Bone poses (global, rig units) for one key state, without the secondary chains.
func solve(s: Dictionary) -> Dictionary:
	var bones := {}
	var tilt := deg_to_rad(s["tilt"])
	var lean := tilt + deg_to_rad(s["spine"])
	var turn := deg_to_rad(s["turn"])
	var hips := deg_to_rad(s["hips"])
	var pelvis: Vector2 = s["pelvis"]
	bones["pelvis"] = Transform2D(_rest["pelvis"].get_rotation() + tilt, pelvis)
	var chest: Vector2 = pelvis + (_rest["chest"].origin - _rest["pelvis"].origin).rotated(lean)
	bones["chest"] = Transform2D(_rest["chest"].get_rotation() + lean, chest)
	var neck: Vector2 = chest + (_rest["head"].origin - _rest["chest"].origin).rotated(lean)
	var head := Transform2D(_rest["head"].get_rotation() + lean + deg_to_rad(s["head"]), neck)
	var head_twist := {"centre": neck.x, "angle": deg_to_rad(s["head_turn"]), "radius": float(rig.get("head_radius", 60.0))}
	bones["head"] = twist(neck.x, head_twist["angle"], head_twist["radius"]) * head
	var shoulders := _shoulders(chest, lean, turn)
	var prop := _prop(s)
	var arms := {}
	if constrained:
		arms = _constrained_arms(s, shoulders, prop, bones)
		prop = arms["prop"]
	var axis: Vector2 = prop["axis"]
	var grip: Vector2 = prop["grip"]
	var targets := {"r": grip, "l": grip - axis * float(rig["grip_spacing"]) * maxf(float(prop["len"]), 0.45)}
	var stretch := {}
	var arm_share := {}
	var reach_slide := float(rig.get("shoulder_reach", 0.0))
	var near_share := float(rig.get("arm_near_share", 1.0))
	for side: String in ([] if constrained else ["r", "l"]):
		var upper: String = "arm_upper_" + side
		var lower: String = "arm_lower_" + side
		# Arm pointing along the camera axis: shorter on screen (both bones alike).
		var share := 1.0 - (1.0 - near_share) * clampf(float(s["reach_" + side]), 0.0, 1.0)
		var l1: float = _len[upper] * share
		var l2: float = _len[lower] * share
		# Out of reach even stretched: the shoulder slides toward the grip first (protraction), so the fist that
		# holds the handle stays on the end of its forearm.
		var to_hand: Vector2 = targets[side] - shoulders[side]
		var excess: float = to_hand.length() - (l1 + l2) * 0.995 * ARM_STRETCH
		if excess > 0.0 and reach_slide > 0.0:
			shoulders[side] += to_hand.normalized() * minf(excess, reach_slide)
		var arm := ik(shoulders[side], targets[side], l1, l2, float(s["elbow_" + side]), ARM_STRETCH)
		bones[upper] = Transform2D(arm[0], Vector2(arm[2] * share, 1.0), 0.0, shoulders[side])
		bones[lower] = Transform2D(arm[1], Vector2(arm[2] * share, 1.0), 0.0, arm[3])
		stretch[side] = arm[2]
		arm_share[side] = share
	# Legs: hips on their own circle; the back foot from its planted toe, the front foot from its ankle.
	var hip_half := float(rig["hip_half_width"])
	var feet := {}
	var foot_r_angle := deg_to_rad(s["foot_r_angle"])
	var toe: Vector2 = s["toe_r"]
	feet["r"] = toe + (_rest["foot_r"].origin - _tails["foot_r"]).rotated(foot_r_angle)
	feet["l"] = s["foot_l"]
	var foot_angles := {"r": foot_r_angle, "l": deg_to_rad(s["foot_l_angle"])}
	for side: String in ["r", "l"]:
		var sign := 1.0 if side == "r" else -1.0
		var rest_hip: Vector2 = _rest["leg_upper_" + side].origin - _rest["pelvis"].origin
		var hip: Vector2 = pelvis + Vector2(rest_hip.x * cos(hips), rest_hip.y - sign * hip_half * sin(hips) * DEPTH_RISE) \
			.rotated(tilt)
		var leg := ik(hip, feet[side], _len["leg_upper_" + side], _len["leg_lower_" + side], _bend["leg_" + side], 1.03)
		bones["leg_upper_" + side] = Transform2D(leg[0], Vector2(leg[2], 1.0), 0.0, hip)
		bones["leg_lower_" + side] = Transform2D(leg[1], Vector2(leg[2], 1.0), 0.0, leg[3])
		bones["foot_" + side] = Transform2D(_rest["foot_" + side].get_rotation() + foot_angles[side],
			leg[3] + Vector2.from_angle(leg[1]) * _len["leg_lower_" + side] * leg[2])
	# Fists on their grip points, turned part of the way with the cello (relative to their stance wrap).
	var hands := {}
	var follow := float(rig.get("hand_follow", 0.0))
	for side: String in ([] if constrained else ["r", "l"]):
		var forearm: float = bones["arm_lower_" + side].get_rotation()
		var wrapped: float = axis.angle() - float(_hand_wrap.get(side, 0.0))
		hands[side] = {"at": targets[side], "angle": lerp_angle(forearm, wrapped, follow)}
	var pose := {"bones": bones, "turn": s["turn"], "hips": s["hips"], "layers": s["layers"], "pose": s["pose"],
		"shoulders": shoulders, "stretch": stretch, "hands": hands, "prop": prop, "arm_share": arm_share,
		"head_turn": s["head_turn"], "head_twist": head_twist}
	if constrained:
		for field in ["shoulders", "stretch", "hands", "arm_share", "grip_shift", "swivel"]:
			pose[field] = arms[field]
		pose["state"] = s
	return pose


## PB-ANIM-005-R1 (constrained arms): re-solves the arms of a solved pose for its held prop moved afterwards
## (direct_batter.gd turns the bat about the top hand's grip toward an off-centre ball), so the lower fist stays on
## the handle; the elbows keep the baked swivel (a search here, as in the bake but unsmoothed, folded the lead elbow
## to the limit in one frame). The grip stays where it is (no shift: the aimed sweet spot must stay on the ball).
func reaim(pose: Dictionary, prop: Dictionary) -> void:
	if not constrained or not pose.has("state"):
		pose["prop"] = prop
		return
	var arms := _constrained_arms(pose["state"], pose["shoulders"], prop, pose["bones"], false)
	for field in ["shoulders", "stretch", "hands", "arm_share", "swivel"]:
		pose[field] = arms[field]
	pose["prop"] = arms["prop"]


## Lengths of the two arm bones on screen for a key state: [upper, lower, share] (arm depth shortens both alike).
func _arm_lengths(s: Dictionary, side: String) -> Array:
	var share := 1.0 - (1.0 - float(rig.get("arm_near_share", 1.0))) * clampf(float(s["reach_" + side]), 0.0, 1.0)
	return [float(_len["arm_upper_" + side]) * share, float(_len["arm_lower_" + side]) * share, share]


## Constrained arms: the shoulders slide toward the grip as far as rig.shoulder_reach allows, then the bat comes
## toward the body until both fists are in reach (a few rounds: the hands share one handle); returns the shifted
## prop, the slid shoulders and the shift.
func _fit_grip(s: Dictionary, shoulders: Dictionary, prop: Dictionary) -> Dictionary:
	var axis: Vector2 = prop["axis"]
	var spacing := float(rig["grip_spacing"]) * maxf(float(prop["len"]), 0.45)
	var slide := float(rig.get("shoulder_reach", 0.0))
	var shift := Vector2.ZERO
	var reached := shoulders.duplicate()
	for round in 4:
		var worst := Vector2.ZERO
		for side: String in ["r", "l"]:
			var lengths := _arm_lengths(s, side)
			var target: Vector2 = prop["grip"] + shift - (axis * spacing if side == "l" else Vector2.ZERO)
			var fit := ArmSolver.reach(shoulders[side], target, lengths[0], lengths[1], slide)
			reached[side] = fit[0]
			if (fit[1] as Vector2).length() > worst.length():
				worst = fit[1]
		if worst.length() < 0.01:
			break
		shift += worst
	var out := prop.duplicate()
	out["grip"] = prop["grip"] + shift
	return {"prop": out, "shoulders": reached, "shift": shift}


func _constrained_arms(s: Dictionary, shoulders: Dictionary, prop: Dictionary, bones: Dictionary, fit_grip := true) -> Dictionary:
	var fit := _fit_grip(s, shoulders, prop) if fit_grip else {"prop": prop, "shoulders": shoulders, "shift": Vector2.ZERO}
	prop = fit["prop"]
	var axis: Vector2 = prop["axis"]
	var spacing := float(rig["grip_spacing"]) * maxf(float(prop["len"]), 0.45)
	var targets := {"r": prop["grip"], "l": prop["grip"] - axis * spacing}
	var out := {"prop": prop, "shoulders": fit["shoulders"], "grip_shift": fit["shift"], "hands": {}, "stretch": {},
		"arm_share": {}, "swivel": {}}
	for side: String in ["r", "l"]:
		var lengths := _arm_lengths(s, side)
		var want := NAN
		if _hand_wrap.has(side):
			want = axis.angle() - float(_hand_wrap[side])
		var arm := ArmSolver.solve(fit["shoulders"][side], targets[side], lengths[0], lengths[1], float(s["swivel_" + side]),
			want, _len["arm_upper_" + side], _len["arm_lower_" + side], 1.0, false, _baking)
		bones["arm_upper_" + side] = arm["upper"]
		bones["arm_lower_" + side] = arm["lower"]
		var angle := float(arm["forearm"]) + deg_to_rad(float(arm["wrist"]))
		# bat_turn: how far the bat would turn this fist from its angle (a grip fist slips a little toward its angle,
		# mesh_rig.gd GRIP_SLIP).
		out["hands"][side] = {"at": arm["hand"], "angle": angle,
			"bat_turn": 0.0 if is_nan(want) else angle_difference(angle, want)}
		out["stretch"][side] = arm["stretch"]
		out["arm_share"][side] = lengths[2]
		out["swivel"][side] = arm["swivel"]
	return out


## The held prop at time t without solving the body (smear and ghost samples); with constrained arms it includes the
## grip shift (the shoulders only, no arm or leg solve).
func prop_at(t: float) -> Dictionary:
	if not constrained:
		return _prop(state_at(clampf(t, 0.0, length), PROP_FIELDS))
	var s := state_at(clampf(t, 0.0, length), PROP_FIELDS + SHOULDER_FIELDS)
	var tilt := deg_to_rad(float(s["tilt"]))
	var lean := tilt + deg_to_rad(float(s["spine"]))
	var chest: Vector2 = s["pelvis"] + (_rest["chest"].origin - _rest["pelvis"].origin).rotated(lean)
	return _fit_grip(s, _shoulders(chest, lean, deg_to_rad(float(s["turn"]))), _prop(s))["prop"]


## Shoulder joints on a circle about the spine; the one turned away rises a little (the camera looks down).
func _shoulders(chest: Vector2, lean: float, turn: float) -> Dictionary:
	var half := float(rig["shoulder_half_width"])
	var centre: Vector2 = Vector2(_rest["arm_upper_r"].origin.x + _rest["arm_upper_l"].origin.x,
		_rest["arm_upper_r"].origin.y + _rest["arm_upper_l"].origin.y) * 0.5 - _rest["chest"].origin
	var shoulders := {}
	for side: String in ["r", "l"]:
		var sign := 1.0 if side == "r" else -1.0
		shoulders[side] = chest + (centre + Vector2(sign * half * cos(turn), -sign * half * sin(turn) * DEPTH_RISE)).rotated(lean)
	return shoulders


## PB-ANIM-005-R1 bake (tools/bake_arm_swivels.gd; needs a driver made from the motion without its swivel_bake): the
## wrist-aware swivel solved every 1 / ArmSolver.BAKE_HZ s with the search, smoothed, stored at ArmSolver.STORE_HZ
## (3 decimals) with the stance fist wraps.
func bake_swivels() -> Dictionary:
	_baking = true
	var curves := {"r": PackedFloat32Array(), "l": PackedFloat32Array()}
	for i in int(ceil(length * ArmSolver.BAKE_HZ)) + 1:
		var pose := solve(state_at(float(i) / ArmSolver.BAKE_HZ))
		for side in ["r", "l"]:
			curves[side].append(float(pose["swivel"][side]))
	_baking = false
	var out := {"hz": ArmSolver.STORE_HZ, "wrap": {}}
	for side in ["r", "l"]:
		var smooth := ArmSolver.smooth(curves[side], ArmSolver.BAKE_HZ, ArmSolver.BAKE_SIGMA)
		var stored := []
		for i in int(ceil(length * ArmSolver.STORE_HZ)) + 1:
			stored.append(snappedf(ArmSolver.sample(smooth, ArmSolver.BAKE_HZ, float(i) / ArmSolver.STORE_HZ), 0.001))
		out[side] = stored
		out["wrap"][side] = snappedf(float(_hand_wrap.get(side, 0.0)), 0.0001)
	return out


## Grip, angle (0 = tip up, clockwise +), axis, length share along the axis and width across it.
func _prop(s: Dictionary) -> Dictionary:
	var cello := deg_to_rad(s["cello"])
	var shortened := maxf(float(s["cello_len"]), float(rig.get("prop_min_len", 0.0)))
	var width := 1.0 + float(rig.get("prop_near_gain", 0.0)) * (1.0 - minf(shortened, 1.0))
	return {"grip": s["grip"], "angle": cello, "len": shortened, "width": width,
		"axis": Vector2(sin(cello), -cos(cello))}


## The full pose at time t: solved keys plus the secondary chains, rigid bones in bind order.
func pose_at(t: float) -> Dictionary:
	t = clampf(t, 0.0, length)
	if t + 0.000001 < _sim_time or _sim_time < 0.0:
		if continuous and _sim_time >= 0.0:
			# The game clock went back (a new pitch, a take, the idle loop): the chains carry on from where they
			# are and take one step at the new time, so they stay attached without re-simulating from 0.
			_sim_time = maxf(0.0, t - STEP)
		else:
			_reset_sim()
	while _sim_time + STEP <= t + 0.000001:
		_sim_time += STEP
		var s := state_at(_sim_time, _sim_fields())
		_step(_sim_bones(s), s)
	var pose := solve(state_at(t))
	for chain in _chains:
		var points: Array = _sim[chain["name"]]["p"]
		var bones: Array = chain["bones"]
		for i in bones.size():
			var a: Vector2 = points[i]
			var b: Vector2 = points[i + 1]
			pose["bones"][bones[i]] = Transform2D((b - a).angle(), a)
	pose["time"] = t
	return pose


## PB-GAMEPLAY-002-R1: a pose between two clip times, weight 0..1 from `from_t` to `to_t`, blended on the key fields
## (numbers and vectors interpolated, picked fields such as layers switching at half way) and solved once, so the
## body moves forward from one pose to the other instead of playing the clip backward or fast forward through the
## poses between them (a take relaxing to the stance, a swing returning to the stance). The secondary chains step
## `seconds` of real time with the blended pose, so hair and coat tails follow the move.
func pose_between(from_t: float, to_t: float, weight: float, seconds: float) -> Dictionary:
	var a := state_at(clampf(from_t, 0.0, length))
	var b := state_at(clampf(to_t, 0.0, length))
	var s := {}
	var w := clampf(weight, 0.0, 1.0)
	for field in b:
		var from: Variant = a.get(field, b[field])
		if field in _picked_fields or not (from is float or from is int or from is Vector2):
			s[field] = b[field] if w >= 0.5 else from
		else:
			s[field] = lerp(from, b[field], w)
	if _sim_time < 0.0:
		_reset_sim()
	for i in clampi(roundi(seconds / STEP), 0, 24):
		_step(_sim_bones(s), s)
	var pose := solve(s)
	for chain in _chains:
		var points: Array = _sim[chain["name"]]["p"]
		var bones: Array = chain["bones"]
		for i in bones.size():
			pose["bones"][bones[i]] = Transform2D((points[i + 1] - points[i]).angle(), points[i])
	pose["time"] = lerpf(from_t, to_t, w)
	return pose


func _reset_sim() -> void:
	_sim_time = 0.0
	var start := state_at(0.0)
	var bones: Dictionary = solve(start)["bones"]
	_sim_turn = {"turn": float(start["turn"]), "hips": float(start["hips"])}
	_sim.clear()
	for chain in _chains:
		var points := []
		for local in chain["local"]:
			points.append(bones[chain["anchor"]] * local)
		_sim[chain["name"]] = {"p": points.duplicate(), "q": points.duplicate()}


func _step(bones: Dictionary, s: Dictionary) -> void:
	var spin := {}
	for source in ["turn", "hips"]:
		spin[source] = deg_to_rad(float(s[source]) - float(_sim_turn[source]))
		_sim_turn[source] = float(s[source])
	for chain in _chains:
		var state: Dictionary = _sim[chain["name"]]
		var p: Array = state["p"]
		var q: Array = state["q"]
		var spec: Dictionary = chain["spec"]
		var anchor: Transform2D = bones[chain["anchor"]]
		var local: Array = chain["local"]
		var gravity := Vector2(0, float(spec.get("gravity", 0.0)) * STEP * STEP)
		var damping := float(spec.get("damping", 0.98))
		var stiffness: Array = spec["stiffness"]
		# Turn push: the chain is left behind by the rotation (screen x against the turn) and flares up a little.
		var swing: Array = spec.get("swing", [])
		var turned: float = spin.get(str(spec.get("swing_source", "turn")), 0.0)
		var push := Vector2(-turned, -absf(turned) * float(spec.get("lift", 0.0)))
		p[0] = anchor * local[0]
		q[0] = p[0]
		for i in range(1, p.size()):
			var now: Vector2 = p[i]
			var velocity: Vector2 = (now - q[i]) * damping
			q[i] = now
			var target: Vector2 = anchor * local[i]
			p[i] = now + velocity + gravity + (target - now) * float(stiffness[i - 1])
			if i - 1 < swing.size():
				p[i] += push * float(swing[i - 1])
		for i in range(1, p.size()):
			# Keep each link's length (anchor-scaled, so a twisted head shortens its hair a little).
			var rest_len: float = (anchor * local[i] - anchor * local[i - 1]).length()
			var d: Vector2 = p[i] - p[i - 1]
			p[i] = p[i - 1] + (d.normalized() if d.length() > 0.0001 else Vector2.DOWN) * rest_len


## Two-bone IK with optional stretch: [upper angle, lower angle, stretch, elbow/knee point].
## Key easing (from the PB-ANIM-002 prototype motion): hold, linear, in, out, back (overshoot), snap, else ease
## in-out.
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
			var s := 1.2 * power
			var v := u - 1.0
			return 1.0 + v * v * ((s + 1.0) * v + s)
		"snap":
			return 1.0 - pow(1.0 - u, power * 2.5)
		_:
			return pow(u, power) / (pow(u, power) + pow(1.0 - u, power))


static func ik(origin: Vector2, target: Vector2, l1: float, l2: float, bend: float, stretch_max: float) -> Array:
	var delta := target - origin
	var distance := delta.length()
	var stretch := 1.0
	if distance > (l1 + l2) * 0.995:
		stretch = minf(distance / ((l1 + l2) * 0.995), stretch_max)
	var a := l1 * stretch
	var b := l2 * stretch
	var reach := clampf(distance, absf(a - b) + 0.01, a + b - 0.001)
	var aim := delta.angle()
	var inner := acos(clampf((a * a + reach * reach - b * b) / (2.0 * a * reach), -1.0, 1.0))
	var first := aim - bend * inner
	var joint := origin + Vector2.from_angle(first) * a
	var second := (target - joint).angle() if (target - joint).length() > 0.01 else first
	return [first, second, stretch, joint]


## Affine stand-in for a turn about a vertical axis at screen x `centre`: the drawing slides toward the side that
## turns away and narrows.
static func twist(centre: float, angle: float, radius: float) -> Transform2D:
	var squeeze := cos(angle)
	return Transform2D(Vector2(squeeze, 0), Vector2(0, 1), Vector2(centre + radius * sin(angle) - centre * squeeze, 0))


static func _same(a: Variant, b: Variant) -> bool:
	if a is Vector2:
		return (a as Vector2).is_equal_approx(b)
	if a is float:
		return is_equal_approx(a, b)
	return a == b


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


static func _value(v: Variant) -> Variant:
	if v is Array and v.size() == 2 and (v[0] is float or v[0] is int):
		return Vector2(float(v[0]), float(v[1]))
	if v is int:
		return float(v)
	return v


static func _vec(v: Variant) -> Vector2:
	return Vector2(float(v[0]), float(v[1]))
