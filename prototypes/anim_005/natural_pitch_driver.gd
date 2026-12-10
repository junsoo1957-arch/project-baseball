extends "res://scripts/ui/characters/mesh/pitch_driver.gd"
## PB-ANIM-005-POC variant A (and B with other keys): the Build 28 pitcher driver with constrained arms
## (natural_arm.gd). The keyed hands, body, legs and springs are the game's; the arms no longer stretch (a hand out
## of reach is drawn at the end of the arm), the elbow side comes from a continuous swivel channel (swivel_r / swivel_l,
## -1..1, baked over the clip) instead of a +-1 sign that switches at a key's midpoint, and the keyed wrist turn is the direction the
## hand wants: the elbow swivels toward it and the wrist is clamped to the limit (no hand folded back on its
## forearm).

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
	var big := float(pose.get("scale", 1.0))
	var near_share := float(rig.get("arm_near_share", 1.0))
	var swivel := {}
	for side: String in ["r", "l"]:
		var share := 1.0 - (1.0 - near_share) * clampf(float(s["reach_" + side]), 0.0, 1.0)
		var l1: float = _len["arm_upper_" + side] * share * big
		var l2: float = _len["arm_lower_" + side] * share * big
		var shoulder: Vector2 = pose["shoulders"][side]
		var target: Vector2 = s["hand_" + side]
		var reached := Arm.reach(shoulder, target, l1, l2, 0.0, true)
		target += reached[1]
		# The wrist key is where the hand wants to point against the forearm (at the keyed swivel): the elbow swivels toward
		# it and the rest is clamped.
		var arm := Arm.solve(shoulder, target, l1, l2, _swivel(s, side),
			deg_to_rad(float(s["wrist_" + side])), _len["arm_upper_" + side], _len["arm_lower_" + side], big, true, _baking)
		target = arm["hand"]
		bones["arm_upper_" + side] = arm["upper"]
		bones["arm_lower_" + side] = arm["lower"]
		pose["hands"][side] = {"at": target, "angle": float(arm["forearm"]) + deg_to_rad(float(arm["wrist"])), "scale": big}
		pose["stretch"][side] = arm["stretch"]
		swivel[side] = arm["swivel"]
	pose["swivel"] = swivel
	return pose
