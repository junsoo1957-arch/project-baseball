extends "res://scripts/ui/characters/mesh/pitch_driver.gd"
## PB-ANIM-005-POC variant D, pitcher (prototype only): the game's body, legs, keyed hands, lags and springs; the
## arms as a 3D skeleton (skeleton3d.gd). A hand's depth comes from its reach_* key (toward the camera), the
## elbow points out to the side of the body (and a little down and back for the throwing arm: the abducted arm of
## the layback), each bone shortens by its own depth, and the keyed wrist turn is clamped to the limit.

const S3 := preload("res://prototypes/anim_005/skeleton3d.gd")
## Pole: outward from the spine, down, toward the camera (the camera is in front of the pitcher).
const POLE := {"r": [1.0, 0.35, -0.25], "l": [1.0, 0.7, 0.0]}


func solve(s: Dictionary) -> Dictionary:
	var pose := super.solve(s)
	var bones: Dictionary = pose["bones"]
	var k := float(rig.get("depth_drop", 0.0))
	var turn := deg_to_rad(float(s["turn"]))
	var big := float(pose.get("scale", 1.0))
	var half := float(rig["shoulder_half_width"]) * big
	var chest_x: float = (bones["chest"] as Transform2D).origin.x
	var shares := {}
	for side: String in ["r", "l"]:
		var sign := -1.0 if side == "r" else 1.0
		var shoulder := S3.lift(pose["shoulders"][side], -sign * half * sin(turn), k)
		var l1: float = _len["arm_upper_" + side] * big
		var l2: float = _len["arm_lower_" + side] * big
		var n := S3.hand_depth(shoulder, s["hand_" + side], float(s["reach_" + side]), (l1 + l2) * 0.95, k, 1.0)
		var target := S3.lift(s["hand_" + side], n, k)
		target += S3.reach(shoulder, target, l1, l2, 0.0, true)[1]
		var p: Array = POLE[side]
		var arm := S3.ik(shoulder, target, l1, l2, S3.pole(shoulder, chest_x, p[0], p[1], p[2]))
		var placed := S3.bones(shoulder, arm["elbow"], arm["hand"], _len["arm_upper_" + side], _len["arm_lower_" + side],
			k, big)
		bones["arm_upper_" + side] = placed[0]
		bones["arm_lower_" + side] = placed[1]
		var forearm: float = (placed[1] as Transform2D).get_rotation()
		var wrist := clampf(float(s["wrist_" + side]), -S3.WRIST_LIMIT, S3.WRIST_LIMIT)
		pose["hands"][side] = {"at": placed[2], "angle": forearm + deg_to_rad(wrist), "scale": big}
		pose["stretch"][side] = 1.0
		shares[side] = clampf(((placed[0] as Transform2D).x.length() * _len["arm_upper_" + side]
			+ (placed[1] as Transform2D).x.length() * _len["arm_lower_" + side]) / ((l1 + l2)), 0.0, 1.0)
	pose["arm_share"] = shares
	return pose
