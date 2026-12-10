extends SceneTree
## PB-ANIM-005-POC joint metrics (prototype only). Samples a variant's motion at 240 Hz and measures what reads as
## a broken joint on screen:
##   elbow    signed bend (forearm against upper arm, degrees) and its pops: a change of more than POP_DEG in one
##            1/240 s step while bent (the elbow flipping to the other side of the arm instead of straightening)
##   wrist    the fist's turn against its forearm (deviation from the stance relation; the pitcher's wrist key),
##            and for a held bat the full deviation a fist turning with the bat would show (grip skins)
##   stretch  arm length against its drawn length (1 = no stretch); the gap between the forearm end and the fist
##   grip     distance between the fists against the grip spacing (two hands on one handle)
##   speed    fastest bone turn per step; the order and times of the peak angular speeds of hips, chest, lead
##            (throwing) arm and bat (hand): the kinetic chain
## Usage: godot --headless --path . --script res://prototypes/anim_005/joint_metrics.gd -- --variant=a0 \
##   --role=batter|pitcher [--csv=/abs/file.csv] [--json=/abs/file.json]

const Variants := preload("res://prototypes/anim_005/variants.gd")
const STEP := 1.0 / 240.0
const POP_DEG := 20.0
const BENT_DEG := 25.0
## Anatomical limits read on screen (degrees): beyond these a 2D wrist or elbow reads as broken.
const WRIST_LIMIT := 60.0
const ELBOW_LIMIT := 155.0


func _initialize() -> void:
	var args := {"variant": "a0", "role": "batter", "csv": "", "json": ""}
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=", true, 1)
		if pair.size() == 2:
			args[pair[0]] = pair[1]
	var made := Variants.make(args["variant"], args["role"])
	if made["driver"] == null:
		printerr("No driver for ", args)
		quit(1)
		return
	var result := measure(made["driver"], made["rig"], args["role"])
	var line := "JOINT_METRICS variant=%s role=%s" % [args["variant"], args["role"]]
	for key in result["summary"]:
		line += " %s=%s" % [key, str(result["summary"][key])]
	print(line)
	if args["csv"] != "":
		var file := FileAccess.open(args["csv"], FileAccess.WRITE)
		file.store_line(",".join(result["columns"]))
		for row in result["rows"]:
			file.store_line(",".join(PackedStringArray(row.map(func(v): return "%.3f" % v))))
	if args["json"] != "":
		FileAccess.open(args["json"], FileAccess.WRITE).store_string(JSON.stringify(result["summary"], "  "))
	quit()


static func bone_length(rig: Dictionary, name: String) -> float:
	for bone in rig["bones"]:
		if bone[0] == name:
			return Vector2(bone[2][0], bone[2][1]).distance_to(Vector2(bone[3][0], bone[3][1]))
	return 0.0


static func wrap_deg(radians: float) -> float:
	return wrapf(rad_to_deg(radians), -180.0, 180.0)


## Per-frame joint readings of one solved pose.
static func read(pose: Dictionary, rig: Dictionary, role: String, wrap0: Dictionary) -> Dictionary:
	var bones: Dictionary = pose["bones"]
	var out := {}
	for side: String in ["r", "l"]:
		var up: Transform2D = bones["arm_upper_" + side]
		var lo: Transform2D = bones["arm_lower_" + side]
		out["elbow_" + side] = wrap_deg(lo.get_rotation() - up.get_rotation())
		var wrist: Vector2 = lo * Vector2(bone_length(rig, "arm_lower_" + side), 0.0)
		var hand: Dictionary = pose.get("hands", {}).get(side, {})
		out["gap_" + side] = wrist.distance_to(hand.get("at", wrist))
		out["wrist_" + side] = wrap_deg(float(hand.get("angle", lo.get_rotation())) - lo.get_rotation())
		if pose.has("prop"):
			# A fist that turns with the bat (grip drawings): its whole deviation from the stance wrap.
			var axis := (pose["prop"]["axis"] as Vector2).angle()
			out["grip_wrist_" + side] = wrap_deg(axis - float(wrap0.get(side, 0.0)) - lo.get_rotation())
		out["stretch_" + side] = float(pose.get("stretch", {}).get(side, 1.0))
		out["knee_" + side] = wrap_deg((bones["leg_lower_" + side] as Transform2D).get_rotation()
			- (bones["leg_upper_" + side] as Transform2D).get_rotation())
	if pose.has("prop"):
		out["bat"] = rad_to_deg(float(pose["prop"]["angle"]))
		var spacing := float(rig.get("grip_spacing", 24.0)) * maxf(float(pose["prop"]["len"]), 0.45)
		out["grip_error"] = absf(pose["hands"]["r"]["at"].distance_to(pose["hands"]["l"]["at"]) - spacing)
	out["hips"] = float(pose["hips"])
	out["turn"] = float(pose["turn"])
	out["arm_lead"] = rad_to_deg((bones["arm_upper_l" if role == "batter" else "arm_upper_r"] as Transform2D).get_rotation())
	out["forearm_lead"] = rad_to_deg((bones["arm_lower_l" if role == "batter" else "arm_lower_r"] as Transform2D).get_rotation())
	return out


static func measure(driver: RefCounted, rig: Dictionary, role: String) -> Dictionary:
	var length := float(driver.length)
	var wrap0 := {}
	var first: Dictionary = driver.pose_at(0.0)
	if first.has("prop"):
		for side in ["r", "l"]:
			wrap0[side] = angle_difference((first["bones"]["arm_lower_" + side] as Transform2D).get_rotation(),
				(first["prop"]["axis"] as Vector2).angle())
	var frames := []
	var t := 0.0
	while t <= length + 0.00001:
		frames.append(read(driver.pose_at(t), rig, role, wrap0))
		t += STEP
	var columns: Array = ["t"] + frames[0].keys()
	var rows := []
	for i in frames.size():
		var row := [i * STEP]
		for key in frames[0].keys():
			row.append(float(frames[i][key]))
		rows.append(row)
	var s := {}
	for side in ["r", "l"]:
		var pops := 0
		var wrist_over := 0
		var grip_over := 0
		var max_wrist := 0.0
		var max_grip_wrist := 0.0
		var max_bend := 0.0
		var max_stretch := 0.0
		var max_gap := 0.0
		var max_step := 0.0
		for i in frames.size():
			var f: Dictionary = frames[i]
			max_wrist = maxf(max_wrist, absf(f["wrist_" + side]))
			wrist_over += int(absf(f["wrist_" + side]) > WRIST_LIMIT)
			if f.has("grip_wrist_" + side):
				max_grip_wrist = maxf(max_grip_wrist, absf(f["grip_wrist_" + side]))
				grip_over += int(absf(f["grip_wrist_" + side]) > WRIST_LIMIT)
			max_bend = maxf(max_bend, absf(f["elbow_" + side]))
			max_stretch = maxf(max_stretch, f["stretch_" + side])
			max_gap = maxf(max_gap, f["gap_" + side])
			if i > 0:
				var a: float = frames[i - 1]["elbow_" + side]
				var b: float = f["elbow_" + side]
				var step := absf(wrapf(b - a, -180.0, 180.0))
				max_step = maxf(max_step, step)
				if step > POP_DEG and maxf(absf(a), absf(b)) > BENT_DEG:
					pops += 1
		s["elbow_pops_" + side] = pops
		s["elbow_max_step_" + side] = snappedf(max_step, 0.1)
		s["elbow_max_bend_" + side] = snappedf(max_bend, 0.1)
		s["wrist_max_" + side] = snappedf(max_wrist, 0.1)
		s["wrist_over_ms_" + side] = roundi(wrist_over * STEP * 1000.0)
		if frames[0].has("grip_wrist_" + side):
			s["grip_wrist_max_" + side] = snappedf(max_grip_wrist, 0.1)
			s["grip_wrist_over_ms_" + side] = roundi(grip_over * STEP * 1000.0)
		s["stretch_max_" + side] = snappedf(max_stretch, 0.001)
		s["hand_gap_max_" + side] = snappedf(max_gap, 0.01)
	if frames[0].has("grip_error"):
		var worst := 0.0
		for f in frames:
			worst = maxf(worst, f["grip_error"])
		s["grip_error_max"] = snappedf(worst, 0.01)
	# Kinetic chain: peak angular speed (deg/s) of each link inside the drive (load/plant to finish).
	var events: Dictionary = driver.events
	var from := float(events.get("plant", events.get("coil", 0.0))) - 0.1
	var to := float(events.get("finish", length))
	var links := ["hips", "turn", "arm_lead", "forearm_lead"] + (["bat"] if frames[0].has("bat") else [])
	var order := []
	for link in links:
		var best := 0.0
		var best_t := 0.0
		for i in range(1, frames.size()):
			var time := i * STEP
			if time < from or time > to:
				continue
			var speed := absf(wrapf(frames[i][link] - frames[i - 1][link], -180.0, 180.0)) / STEP
			if speed > best:
				best = speed
				best_t = time
		s["peak_%s_dps" % link] = roundi(best)
		s["peak_%s_t" % link] = snappedf(best_t, 0.001)
		order.append([best_t, link])
	order.sort_custom(func(a, b): return a[0] < b[0])
	s["chain_order"] = ">".join(order.map(func(o): return o[1]))
	# The same order counted only up to the hit / release (the drive, without the follow-through).
	var event := float(events.get("contact", events.get("release", to)))
	var drive := []
	for link in links:
		var best := 0.0
		var best_t := 0.0
		for i in range(1, frames.size()):
			var time := i * STEP
			if time < from or time > event + 0.005:
				continue
			var speed := absf(wrapf(frames[i][link] - frames[i - 1][link], -180.0, 180.0)) / STEP
			if speed > best:
				best = speed
				best_t = time
		drive.append([best_t, link])
	drive.sort_custom(func(a, b): return a[0] < b[0])
	s["chain_to_event"] = ">".join(drive.map(func(o): return "%s@%.3f" % [o[1], o[0]]))
	return {"summary": s, "columns": columns, "rows": rows}
