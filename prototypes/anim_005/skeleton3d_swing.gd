extends "res://scripts/ui/characters/mesh/swing_driver.gd"
## PB-ANIM-005-POC variant D, batter (prototype only): the game's body, legs, bat keys, lags and springs; the arms
## as a 3D skeleton (skeleton3d.gd) holding a bat whose depth comes from its keyed foreshortening (cello_len: the
## tip points away from the camera as it shortens). Both fists stay on the handle in 3D (the lower one a true
## grip spacing down the bat), elbows point down and out from the body, and each bone shortens by its own depth.

const S3 := preload("res://prototypes/anim_005/skeleton3d.gd")
## Pole: outward from the spine, down, toward the camera (the camera is behind the batter).
const POLE := {"r": [0.5, 1.0, 0.25], "l": [0.5, 1.0, -0.1]}


func solve(s: Dictionary) -> Dictionary:
	var pose := super.solve(s)
	var bones: Dictionary = pose["bones"]
	var k := DEPTH_RISE
	var turn := deg_to_rad(float(s["turn"]))
	var half := float(rig["shoulder_half_width"])
	var chest_x: float = (bones["chest"] as Transform2D).origin.x
	var shoulders3 := {}
	for side: String in ["r", "l"]:
		var sign := 1.0 if side == "r" else -1.0
		shoulders3[side] = S3.lift(pose["shoulders"][side], -sign * half * sin(turn), k)
	var prop: Dictionary = pose["prop"]
	var axis2: Vector2 = prop["axis"]
	var shown := clampf(float(s["cello_len"]), 0.0, 1.0)
	var axis3 := Vector3(axis2.x * shown, axis2.y * shown, -sqrt(maxf(1.0 - shown * shown, 0.0))).normalized()
	var l1r: float = _len["arm_upper_r"]
	var l2r: float = _len["arm_lower_r"]
	var grip_n := S3.hand_depth(shoulders3["r"], prop["grip"], float(s["reach_r"]), (l1r + l2r) * 0.95, k, -1.0)
	var grip3 := S3.lift(prop["grip"], grip_n, k)
	var spacing := float(rig["grip_spacing"])
	# Fists in reach: shoulders slide, then the bat comes toward the body (a few rounds, one handle).
	var shift := Vector3.ZERO
	for round in 4:
		var worst := Vector3.ZERO
		for side: String in ["r", "l"]:
			var target: Vector3 = grip3 + shift - (axis3 * spacing if side == "l" else Vector3.ZERO)
			var got := S3.reach(shoulders3[side], target, _len["arm_upper_" + side], _len["arm_lower_" + side],
				float(rig.get("shoulder_reach", 0.0)))
			shoulders3[side] = got[0]
			if (got[1] as Vector3).length() > worst.length():
				worst = got[1]
		if worst.length() < 0.01:
			break
		shift += worst
	grip3 += shift
	var hands := {}
	var shares := {}
	var wrists := {}
	for side: String in ["r", "l"]:
		var l1: float = _len["arm_upper_" + side]
		var l2: float = _len["arm_lower_" + side]
		var target: Vector3 = grip3 - (axis3 * spacing if side == "l" else Vector3.ZERO)
		var p: Array = POLE[side]
		var arm := S3.ik(shoulders3[side], target, l1, l2, S3.pole(shoulders3[side], chest_x, p[0], p[1], p[2]))
		var placed := S3.bones(shoulders3[side], arm["elbow"], arm["hand"], l1, l2, k)
		bones["arm_upper_" + side] = placed[0]
		bones["arm_lower_" + side] = placed[1]
		var forearm: float = (placed[1] as Transform2D).get_rotation()
		var want: float = axis2.angle() - float(_hand_wrap.get(side, 0.0))
		var wrist := clampf(rad_to_deg(angle_difference(forearm, want)), -S3.WRIST_LIMIT, S3.WRIST_LIMIT)
		hands[side] = {"at": placed[2], "angle": forearm + deg_to_rad(wrist)}
		shares[side] = (S3.project(arm["elbow"], k).distance_to(S3.project(shoulders3[side], k))
			+ placed[2].distance_to(S3.project(arm["elbow"], k))) / (l1 + l2)
		# The anatomical wrist: the forearm against the bat in 3D (deviation from a right angle).
		wrists[side] = absf(rad_to_deg((arm["hand"] - arm["elbow"]).angle_to(axis3)) - 90.0)
	prop = prop.duplicate()
	prop["grip"] = S3.project(grip3, k)
	pose["prop"] = prop
	pose["hands"] = hands
	pose["arm_share"] = shares
	pose["stretch"] = {"r": 1.0, "l": 1.0}
	pose["shoulders"] = {"r": S3.project(shoulders3["r"], k), "l": S3.project(shoulders3["l"], k)}
	pose["wrist3"] = wrists
	return pose
