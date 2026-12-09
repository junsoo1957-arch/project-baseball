extends SceneTree
## PB-ANIM-004 PoC (prototype only): the common 2.5D pitcher. Planted feet stay put, joints stay joined, the delivery
## fires hips -> shoulders -> hand in order, the springs are deterministic, the drawing slots swap without a frame
## lacking an opaque torso or head, both loadouts and the team masks build on one rig, the ball leaves the hand
## exactly where the hand holds it and reaches the Encore batter's sweet spot at her contact, and a signature variant
## reuses the common pitch.

const Driver := preload("res://prototypes/anim_004/pitch_driver.gd")
const MeshRig := preload("res://prototypes/anim_003/mesh_rig.gd")
const Stage := preload("res://prototypes/anim_004/pitch_stage.tscn")
const RIG := "res://prototypes/anim_004/rig_pitcher.json"
const MOTION := "res://prototypes/anim_004/pitch.json"
const SIGNATURE := "res://prototypes/anim_004/signatures/high_kick.json"
const SKINS := "res://prototypes/anim_004/skins/"
const STEP := 1.0 / 120.0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr(message)
		failures += 1


func _end(pose: Dictionary, bone: String, lengths: Dictionary) -> Vector2:
	var t: Transform2D = pose["bones"][bone]
	return t.origin + t.x.normalized() * lengths[bone] * t.x.length()


func run() -> void:
	var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RIG))
	var driver := Driver.new(rig, Driver.load_motion(MOTION))
	var lengths := {}
	var parents := {}
	for b in rig["bones"]:
		lengths[b[0]] = Vector2(b[3][0], b[3][1]).distance_to(Vector2(b[2][0], b[2][1]))
		parents[b[0]] = b[1]
	var order := ["lift", "hand_break", "plant", "release", "finish"]
	for i in order.size() - 1:
		check(driver.event(order[i]) < driver.event(order[i + 1]), "event order %s" % order[i])
	_check_motion(driver, lengths, parents, "common")
	_check_chain(driver)
	_check_determinism(driver)
	_check_skins(rig, driver)
	var signature := Driver.new(rig, Driver.load_motion(SIGNATURE))
	check(signature.event("release") > driver.event("release") + 0.1, "signature release shifted by its hold")
	check(signature.length > driver.length, "signature longer than the common pitch")
	_check_motion(signature, lengths, parents, "signature")
	await _check_stage(driver)
	print("ANIM-004 PoC failures: ", failures)
	quit(int(failures > 0))


## Feet, joints, ball states and pops over the whole clip.
func _check_motion(driver: Driver, lengths: Dictionary, parents: Dictionary, label: String) -> void:
	var pivot0: Vector2 = driver.pose_at(0.0)["bones"]["foot_r"].origin
	var plant := driver.event("plant")
	var stride: Vector2 = driver.pose_at(plant)["bones"]["foot_l"].origin
	var worst_pivot := 0.0
	var worst_stride := 0.0
	var worst_joint := 0.0
	var joint_at := ""
	var worst_turn := {"arm": 0.0, "leg": 0.0}
	var states := {}
	var last: Dictionary = {}
	var t := 0.0
	while t <= driver.length:
		var pose := driver.pose_at(t)
		var bones: Dictionary = pose["bones"]
		if t <= plant:
			worst_pivot = maxf(worst_pivot, bones["foot_r"].origin.distance_to(pivot0))
		if t >= plant and t <= driver.event("finish") + 0.5:
			worst_stride = maxf(worst_stride, bones["foot_l"].origin.distance_to(stride))
		for bone in parents:
			var parent: String = parents[bone]
			if parent == "" or bone.begins_with("hair") or bone in ["arm_upper_r", "arm_upper_l", "leg_upper_r",
					"leg_upper_l", "head"]:
				continue
			var gap: float = _end(pose, parent, lengths).distance_to(bones[bone].origin)
			if gap > worst_joint:
				worst_joint = gap
				joint_at = "%s %.3f" % [bone, t]
		if not last.is_empty():
			for bone in ["arm_upper_r", "arm_lower_r", "arm_upper_l", "arm_lower_l", "leg_upper_r", "leg_lower_r",
					"leg_upper_l", "leg_lower_l"]:
				var step := absf(rad_to_deg(angle_difference(last[bone].get_rotation(), bones[bone].get_rotation())))
				var kind := "arm" if bone.begins_with("arm") else "leg"
				worst_turn[kind] = maxf(worst_turn[kind], step)
		last = bones
		states[str(pose["ball"]["state"])] = true
		var held: String = pose["ball"]["state"]
		var expect := "glove" if t < driver.event("hand_break") else ("hand" if t < driver.event("release") else "free")
		check(held == expect, "%s ball state %s at %.3f" % [label, held, t])
		t += STEP
	check(worst_pivot < 0.5, "%s pivot ankle drifts %.2f before the plant" % [label, worst_pivot])
	check(worst_stride < 0.5, "%s stride ankle drifts %.2f after the plant" % [label, worst_stride])
	check(worst_joint < 0.5, "%s joint gap %.2f (%s)" % [label, worst_joint, joint_at])
	# Per 1/120 s: the throwing arm whips and the stride leg kicks out of the tuck (fast but continuous, about
	# 25 degrees a step over a few steps); a flipped elbow or knee would turn 60+ in one step.
	check(worst_turn["arm"] < 40.0, "%s arm turns %.1f deg in one step" % [label, worst_turn["arm"]])
	check(worst_turn["leg"] < 30.0, "%s leg turns %.1f deg in one step" % [label, worst_turn["leg"]])
	check(states.size() == 3, "%s ball states seen: %s" % [label, states.keys()])
	var at_release: Dictionary = driver.pose_at(driver.event("release"))
	check(driver.ball_in_hand(at_release).distance_to(driver.release_point()) < 0.001, "%s release point" % label)
	print("%s: pivot %.3f stride %.3f joint %.3f (%s) arm step %.1f leg step %.1f" % [label, worst_pivot, worst_stride,
		worst_joint, joint_at, worst_turn["arm"], worst_turn["leg"]])


## The kinetic chain: the hips' turn speed peaks before the shoulders', the shoulders' before the hand's.
func _check_chain(driver: Driver) -> void:
	var peaks := {"hips": [0.0, 0.0], "turn": [0.0, 0.0], "hand": [0.0, 0.0]}
	var dt := 1.0 / 240.0
	var t := driver.event("plant") - 0.2
	var before := driver.state_at(t)
	var hand_before := driver.hand_at(t)
	while t < driver.event("release") + 0.05:
		t += dt
		var now := driver.state_at(t)
		var hand_now := driver.hand_at(t)
		var rates := {"hips": absf(float(now["hips"]) - float(before["hips"])) / dt,
			"turn": absf(float(now["turn"]) - float(before["turn"])) / dt,
			"hand": hand_now.distance_to(hand_before) / dt}
		for key in rates:
			if rates[key] > peaks[key][0]:
				peaks[key] = [rates[key], t]
		before = now
		hand_before = hand_now
	check(peaks["hips"][1] < peaks["turn"][1], "hips peak %.3f before shoulders %.3f" % [peaks["hips"][1], peaks["turn"][1]])
	check(peaks["turn"][1] <= peaks["hand"][1], "shoulders peak %.3f before hand %.3f" % [peaks["turn"][1], peaks["hand"][1]])
	# The arm still whips at the release (on screen part of its speed goes into the camera, so the screen peak may
	# come just after, as the arm sweeps across the body).
	var at_release := driver.hand_at(driver.event("release")).distance_to(driver.hand_at(driver.event("release") - dt)) / dt
	check(at_release > 0.35 * float(peaks["hand"][0]), "hand speed at the release %.0f of peak %.0f" % [at_release,
		peaks["hand"][0]])
	check(peaks["hand"][1] < driver.event("release") + 0.06, "hand peak %.3f right after the release" % peaks["hand"][1])
	print("chain peaks: hips %.3f (%.0f deg/s) shoulders %.3f (%.0f deg/s) hand %.3f (%.0f u/s)" % [peaks["hips"][1],
		peaks["hips"][0], peaks["turn"][1], peaks["turn"][0], peaks["hand"][1], peaks["hand"][0]])


## The spring chain gives the same pose whatever order times are asked in.
func _check_determinism(driver: Driver) -> void:
	var sequential := {}
	for i in 60:
		var t := i * 0.04
		sequential[i] = driver.pose_at(t)["bones"]["hair_2"]
	var worst := 0.0
	for i in [45, 3, 30, 59, 12]:
		var again: Transform2D = driver.pose_at(i * 0.04)["bones"]["hair_2"]
		worst = maxf(worst, again.origin.distance_to(sequential[i].origin))
	check(worst < 0.0001, "springs differ when sampled out of order: %.5f" % worst)


## Both loadouts build on the rig; every frame has an opaque torso and head; swap sets never fade; team masks; the
## near arm draws at the release.
func _check_skins(rig: Dictionary, driver: Driver) -> void:
	for loadout in ["pitcher_a", "pitcher_b"]:
		var mesh := MeshRig.new()
		mesh.skins_dir = SKINS
		root.add_child(mesh)
		mesh.setup(rig, loadout)
		var names := mesh.part_names()
		for need in ["torso_front", "torso_front34", "torso_side", "head_front", "face_front", "cap_front", "hand_l",
				"hand_r", "arm_r_near", "leg_l", "hair_back"]:
			check(names.has(need), "%s lacks %s" % [loadout, need])
		check(str(mesh.skin["parts"]["face_front"]["_dir"]) == ("face_a" if loadout == "pitcher_a" else "face_b"),
			"%s face set" % loadout)
		check(mesh.set_team(Color("#b3202e"), Color("#f4f4f8")), "%s team masks" % loadout)
		var bare := 0
		var half := 0
		var t := 0.0
		while t <= driver.length:
			var pose := driver.pose_at(t)
			mesh.apply(pose)
			var torso := 0.0
			var head := 0.0
			for name in names:
				var node: CanvasItem = mesh._parts[name]["node"]
				var alpha := node.modulate.a if node.visible else 0.0
				if name.begins_with("torso_"):
					torso = maxf(torso, alpha)
				elif name.begins_with("head_"):
					head = maxf(head, alpha)
				if (name.begins_with("torso_") or name.begins_with("head_") or name.begins_with("face_")
						or name.begins_with("cap_")) and alpha > 0.001 and alpha < 0.999:
					half += 1
			if torso < 0.999 or head < 0.999:
				bare += 1
			t += STEP
		check(bare == 0, "%s frames without an opaque torso or head: %d" % [loadout, bare])
		check(half == 0, "%s half-transparent slot drawings: %d" % [loadout, half])
		mesh.apply(driver.pose_at(driver.event("release")))
		check(mesh._parts["arm_r_near"]["node"].visible, "%s near throwing arm at the release" % loadout)
		mesh.apply(driver.pose_at(0.0))
		check(not mesh._parts["arm_r_near"]["node"].visible, "%s plain arm at the set" % loadout)
		mesh.queue_free()


## In the stage: the drawn ball meets the hand at the release (screen pixels), the flight starts there, and in the game
## view it reaches the Encore batter's sweet spot at her contact.
func _check_stage(driver: Driver) -> void:
	for mode in ["pitcher", "game"]:
		var stage: Control = Stage.instantiate()
		stage.mode = mode
		stage.buttons = false
		stage.fixed_time = driver.event("release") - 0.00001
		stage.set_anchors_preset(Control.PRESET_TOP_LEFT)
		stage.size = Vector2(720, 1280)
		root.add_child(stage)
		await process_frame
		stage._clock = stage.fixed_time
		stage._update()
		var panel: Dictionary = stage._panels[0]
		var held: Vector2 = panel["holder"].transform * (panel["ball"] as Sprite2D).position
		var flown: Vector2 = stage.ball_at(panel, driver.event("release"))["at"]
		check(held.distance_to(flown) < 0.5, "%s hand-off jump %.3f px" % [mode, held.distance_to(flown)])
		var first: Vector2 = stage.ball_at(panel, driver.event("release") + 1.0 / 60.0)["at"]
		check(first.distance_to(flown) < 40.0, "%s first flight frame moves %.1f px" % [mode, first.distance_to(flown)])
		var end: Vector2 = stage.ball_at(panel, driver.event("release") + stage.FLIGHT)["at"]
		check(end.distance_to(panel["crossing"]) < 0.5, "%s flight ends at the crossing" % mode)
		print("%s: hand-off %.4f px, first frame %.1f px" % [mode, held.distance_to(flown), first.distance_to(flown)])
		if mode == "game":
			var contact: float = stage.batter_driver.event("contact")
			check(absf(stage.batter_time(driver.event("release") + stage.FLIGHT) - contact) < 0.0001, "batter contact sync")
			var batter: MeshRig = panel["batter"]
			var sweet: Vector2 = batter.prop_point(stage.batter_driver.solve(stage.batter_driver.state_at(contact))["prop"],
				"sweet_px")
			var sweet_px: Vector2 = panel["batter_holder"].transform * sweet
			check(sweet_px.distance_to(panel["crossing"]) < 0.5, "sweet spot at the crossing (%.2f px)" % sweet_px.distance_to(
				panel["crossing"]))
		stage.queue_free()
		await process_frame
