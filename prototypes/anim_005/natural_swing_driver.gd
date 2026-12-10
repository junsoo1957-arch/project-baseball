extends "res://scripts/ui/characters/mesh/swing_driver.gd"
## PB-ANIM-005-POC variant A (and B with other keys): the Build 28 batter driver with constrained arms
## (natural_arm.gd). Body, legs, bat path, lags and springs are the game's; only the arms and fists change:
## no rubber stretch (the bat comes toward the body instead), elbows on a continuous swivel channel instead of a
## switched screen-space side (no flips), wrists kept inside a limit by swivelling the elbow (solved over the
## clip once, then smoothed). Keys may add swivel_r / swivel_l (-1..1). pose.grip_shift is how far the bat moved toward the body to stay in reach (the game would absorb it in
## its contact lean).

const Arm := preload("res://prototypes/anim_005/natural_arm.gd")
const Swivel := preload("res://prototypes/anim_005/swivel_keys.gd")


func _init(rig_data: Dictionary, motion: Dictionary) -> void:
	super(rig_data, with_swivels(motion))
	_bake()


var _baked: Dictionary = {}
var _baking := false


## The wrist-aware swivel solved over the whole clip, then smoothed (natural_arm.gd smooth()).
func _bake() -> void:
	_baking = true
	var curves := {"r": PackedFloat32Array(), "l": PackedFloat32Array()}
	var n := int(ceil(length * Arm.BAKE_HZ)) + 1
	for i in n:
		var pose := solve(state_at(float(i) / Arm.BAKE_HZ))
		for side in ["r", "l"]:
			curves[side].append(float(pose["swivel"][side]))
	for side in curves:
		_baked[side] = Arm.smooth(curves[side], Arm.BAKE_HZ, Arm.BAKE_SIGMA)
	_baking = false


func _swivel(s: Dictionary, side: String) -> float:
	if _baking or not _baked.has(side):
		return float(s["swivel_" + side])
	return Arm.sample(_baked[side], Arm.BAKE_HZ, float(s.get("_t", -1.0)))


## Key fields plus the clip time (_t), which the baked swivel curve is read at.
func state_at(t: float, fields: Array = []) -> Dictionary:
	var out := super.state_at(t, fields)
	out["_t"] = t
	return out


## Keys without swivel channels take their elbow sides (+-1) as swivels, interpolated instead of switched.
static func with_swivels(motion: Dictionary) -> Dictionary:
	return Swivel.add(motion)


func solve(s: Dictionary) -> Dictionary:
	var pose := super.solve(s)
	var bones: Dictionary = pose["bones"]
	var lean := deg_to_rad(float(s["tilt"]) + float(s["spine"]))
	var turn := deg_to_rad(float(s["turn"]))
	var chest: Vector2 = (bones["chest"] as Transform2D).origin
	var half := float(rig["shoulder_half_width"])
	var centre: Vector2 = Vector2(_rest["arm_upper_r"].origin.x + _rest["arm_upper_l"].origin.x,
		_rest["arm_upper_r"].origin.y + _rest["arm_upper_l"].origin.y) * 0.5 - _rest["chest"].origin
	var base_shoulders := {}
	for side: String in ["r", "l"]:
		var sign := 1.0 if side == "r" else -1.0
		base_shoulders[side] = chest + (centre + Vector2(sign * half * cos(turn), -sign * half * sin(turn) * DEPTH_RISE)).rotated(lean)
	var prop: Dictionary = pose["prop"]
	var axis: Vector2 = prop["axis"]
	var near_share := float(rig.get("arm_near_share", 1.0))
	var lengths := {}
	for side: String in ["r", "l"]:
		var share := 1.0 - (1.0 - near_share) * clampf(float(s["reach_" + side]), 0.0, 1.0)
		lengths[side] = [_len["arm_upper_" + side] * share, _len["arm_lower_" + side] * share, share]
	# Bring the bat toward the body until both fists are in reach (a few rounds: the hands share one handle).
	var shift := Vector2.ZERO
	var shoulders := base_shoulders.duplicate()
	var spacing := float(rig["grip_spacing"]) * maxf(float(prop["len"]), 0.45)
	for round in 4:
		var worst := Vector2.ZERO
		for side: String in ["r", "l"]:
			var target: Vector2 = prop["grip"] + shift - (axis * spacing if side == "l" else Vector2.ZERO)
			var reached := Arm.reach(base_shoulders[side], target, lengths[side][0], lengths[side][1],
				float(rig.get("shoulder_reach", 0.0)))
			shoulders[side] = reached[0]
			if (reached[1] as Vector2).length() > worst.length():
				worst = reached[1]
		if worst.length() < 0.01:
			break
		shift += worst
	prop = prop.duplicate()
	prop["grip"] = prop["grip"] + shift
	var targets := {"r": prop["grip"], "l": prop["grip"] - axis * spacing}
	var hands := {}
	var stretch := {}
	var swivel := {}
	for side: String in ["r", "l"]:
		var want := NAN
		if _hand_wrap.has(side):
			want = axis.angle() - float(_hand_wrap[side])
		var arm := Arm.solve(shoulders[side], targets[side], lengths[side][0], lengths[side][1],
			_swivel(s, side), want, _len["arm_upper_" + side], _len["arm_lower_" + side], 1.0, false, _baking)
		bones["arm_upper_" + side] = arm["upper"]
		bones["arm_lower_" + side] = arm["lower"]
		hands[side] = {"at": arm["hand"], "angle": float(arm["forearm"]) + deg_to_rad(float(arm["wrist"]))}
		stretch[side] = arm["stretch"]
		swivel[side] = arm["swivel"]
	pose["prop"] = prop
	pose["hands"] = hands
	pose["stretch"] = stretch
	pose["shoulders"] = shoulders
	pose["grip_shift"] = shift
	pose["swivel"] = swivel
	return pose
