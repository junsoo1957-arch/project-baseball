extends RefCounted
## PB-ANIM-005-R1: one row of joint measurements from a solved 2.5D pose, as the game shows it (direct_batter.gd and
## mesh_pitcher.gd poses, after the batter's aim at an off-centre ball). Used by direct_batting_capture.gd --trace
## and tests/arm_solver_test.gd. Angles in degrees, lengths in rig units.
##   elbow_*: bend between upper arm and forearm (0 straight)    stretch_*: arm length over its drawn length
##   wrist_*: the drawn fist against its forearm, from the fist's rest relation (a grip fist of the skin turns with
##            the bat, so this is the wrist bend the picture shows)
##   gap_*:   fist off its grip point on the handle (batter) / off its keyed position (pitcher)
##   end_*:   fist off the end of its forearm
##   knee_*:  bend of the knee    foot_*: ankle position    toe_r: back toe (the batter's planted foot)

const HEADER := ["who", "clip", "bat", "hips", "turn", "elbow_r", "elbow_l", "stretch_r", "stretch_l", "wrist_r",
	"wrist_l", "gap_r", "gap_l", "end_r", "end_l", "knee_r", "knee_l", "foot_r_x", "foot_r_y", "foot_l_x", "foot_l_y",
	"toe_r_x", "toe_r_y", "ball"]


static func row(who: String, pose: Dictionary, driver: Object, rig: Object) -> Array:
	var bones: Dictionary = pose["bones"]
	var out := {"who": who, "clip": float(pose.get("time", 0.0)), "hips": float(pose["hips"]), "turn": float(pose["turn"])}
	var prop: Dictionary = pose.get("prop", {})
	out["bat"] = rad_to_deg(float(prop.get("angle", 0.0)))
	for side in ["r", "l"]:
		var upper: Transform2D = bones["arm_upper_" + side]
		var lower: Transform2D = bones["arm_lower_" + side]
		out["elbow_" + side] = absf(rad_to_deg(angle_difference(upper.get_rotation(), lower.get_rotation())))
		out["stretch_" + side] = float(pose["stretch"][side])
		var hand: Dictionary = pose["hands"][side]
		var forearm := lower.get_rotation()
		var drawn := float(hand["angle"])
		var rest := 0.0
		if not prop.is_empty() and _grip_fist(rig, side):
			# Grip fist: drawn along the bat (mesh_rig.gd grip_angle(), with its slip); its rest relation to the forearm
			# is the stance wrap.
			drawn = rig.grip_angle({}, hand, prop) - PI
			rest = -float(driver._hand_wrap.get(side, 0.0))
		out["wrist_" + side] = rad_to_deg(angle_difference(forearm, drawn + rest))
		var end: Vector2 = lower.origin + lower.x * float(driver._len["arm_lower_" + side])
		out["end_" + side] = end.distance_to(hand["at"])
		out["gap_" + side] = 0.0
		if prop.is_empty() and driver.has_method("ball_in_hand"):
			# Pitcher: the hand off its keyed position (an arm out of reach or folded to the elbow limit).
			var keyed: Vector2 = driver.state_at(out["clip"], ["hand_" + side])["hand_" + side]
			out["gap_" + side] = keyed.distance_to(hand["at"])
		if not prop.is_empty():
			var axis: Vector2 = prop["axis"]
			var grip: Vector2 = prop["grip"]
			# Distance from the bat's handle line (the aimed bat turns about the top hand's grip).
			var off: Vector2 = (hand["at"] as Vector2) - grip
			out["gap_" + side] = absf(off.cross(axis)) if side == "l" else off.length()
		var thigh: Transform2D = bones["leg_upper_" + side]
		var shin: Transform2D = bones["leg_lower_" + side]
		out["knee_" + side] = absf(rad_to_deg(angle_difference(thigh.get_rotation(), shin.get_rotation())))
		var foot: Transform2D = bones["foot_" + side]
		out["foot_%s_x" % side] = foot.origin.x
		out["foot_%s_y" % side] = foot.origin.y
	var toe: Vector2 = bones["foot_r"] * (driver._rest["foot_r"].affine_inverse() * driver._tails["foot_r"])
	out["toe_r_x"] = toe.x
	out["toe_r_y"] = toe.y
	out["ball"] = str(pose.get("ball", {}).get("state", ""))
	var values := []
	for key in HEADER:
		values.append(out[key])
	return values


static func _grip_fist(rig: Object, side: String) -> bool:
	for name in rig._parts:
		if str(name) == "hand_" + side:
			return bool(rig._parts[name]["info"].get("grip", false))
	return false


static func line(values: Array) -> String:
	var cells := PackedStringArray()
	for v in values:
		cells.append(("%.3f" % v) if v is float else str(v))
	return ",".join(cells)
