extends SceneTree
## PB-ANIM-004 (prototype only): the common 2.5D pitcher. Planted feet stay put, joints stay joined, the delivery
## fires hips -> shoulders -> hand in order, the springs are deterministic, the drawing slots swap without a frame
## lacking an opaque torso or head, the loadouts and the team masks build on their rig, the ball leaves the hand
## exactly where the hand holds it and reaches the Encore batter's sweet spot at her contact, and a signature variant
## reuses the common pitch.
## R1: the final art (final_a / final_b on rig_pitcher.json and pitch.json) is checked, and the PoC (pitcher_a /
## pitcher_b on rig_pitcher_poc.json and pitch_poc.json) still builds and plays. Final only: one shared atlas, face
## layer order skin < features < hair < brows < cap, the grip hand swaps to the open hand exactly at the release, the
## drawn ball sits where the flight starts and is the flight's size, the near arm takes over without a gap, and the
## faces and gloves swap between the loadouts.

const Driver := preload("res://prototypes/anim_004/pitch_driver.gd")
const MeshRig := preload("res://prototypes/anim_003/mesh_rig.gd")
const Stage := preload("res://prototypes/anim_004/pitch_stage.tscn")
const RIG := "res://prototypes/anim_004/rig_pitcher.json"
const MOTION := "res://prototypes/anim_004/pitch.json"
const RIG_POC := "res://prototypes/anim_004/rig_pitcher_poc.json"
const MOTION_POC := "res://prototypes/anim_004/pitch_poc.json"
const SIGNATURE := "res://prototypes/anim_004/signatures/high_kick.json"
const SKINS := "res://prototypes/anim_004/skins/"
const STEP := 1.0 / 120.0
const NEAR_TO := 0.7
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
	var poc_rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RIG_POC))
	var poc := Driver.new(poc_rig, Driver.load_motion(MOTION_POC))
	var poc_lengths := {}
	for b in poc_rig["bones"]:
		poc_lengths[b[0]] = Vector2(b[3][0], b[3][1]).distance_to(Vector2(b[2][0], b[2][1]))
	_check_motion(poc, poc_lengths, parents, "poc")
	_check_skins(poc_rig, poc, ["pitcher_a", "pitcher_b"])
	_check_skins(rig, driver, ["final_a", "final_b"])
	_check_final(rig, driver)
	var signature := Driver.new(rig, Driver.load_motion(SIGNATURE))
	check(signature.event("release") > driver.event("release") + 0.1, "signature release shifted by its hold")
	check(signature.length > driver.length, "signature longer than the common pitch")
	_check_motion(signature, lengths, parents, "signature")
	await _check_stage(driver)
	print("ANIM-004 failures: ", failures)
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
	var worst_turn := {"arm": 0.0, "leg": 0.0, "near": 0.0}
	var states := {}
	var last: Dictionary = {}
	var last_share: Dictionary = {}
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
				# R1: while the arm points at the camera the near drawing replaces the plain arm (share at or below
				# the skins' arm_near.to, 0.7); its whip across the body is checked against a flip only.
				if kind == "arm" and minf(float(pose["arm_share"][bone.right(1)]), float(last_share[bone.right(1)])) <= NEAR_TO:
					kind = "near"
				worst_turn[kind] = maxf(worst_turn[kind], step)
		last = bones
		last_share = pose["arm_share"]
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
	check(worst_turn["near"] < 60.0, "%s near arm turns %.1f deg in one step" % [label, worst_turn["near"]])
	check(states.size() == 3, "%s ball states seen: %s" % [label, states.keys()])
	var at_release: Dictionary = driver.pose_at(driver.event("release"))
	check(driver.ball_in_hand(at_release).distance_to(driver.release_point()) < 0.001, "%s release point" % label)
	print("%s: pivot %.3f stride %.3f joint %.3f (%s) arm step %.1f near arm step %.1f leg step %.1f" % [label,
		worst_pivot, worst_stride, worst_joint, joint_at, worst_turn["arm"], worst_turn["near"], worst_turn["leg"]])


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
func _check_skins(rig: Dictionary, driver: Driver, loadouts: Array) -> void:
	for loadout: String in loadouts:
		var final := loadout.begins_with("final")
		var mesh := MeshRig.new()
		mesh.skins_dir = SKINS
		root.add_child(mesh)
		mesh.setup(rig, loadout)
		var names := mesh.part_names()
		var needs := ["torso_front", "torso_front34", "torso_side", "head_front", "face_front", "cap_front", "hand_l",
			"hand_r", "arm_r_near", "leg_l", "hair_back"]
		if final:
			needs = ["torso_front", "torso_front34", "torso_side", "seat", "leg_r", "leg_l", "arm_r_upper", "arm_r_lower",
				"arm_r_near", "arm_l_upper", "arm_l_lower", "arm_l_near", "hand_r", "hand_r_open", "hand_l", "skin_front",
				"features_front", "hair_front", "brows_front", "cap_front", "cap_front34", "cap_side"]
		for need in needs:
			check(names.has(need), "%s lacks %s" % [loadout, need])
		var face_part := "skin_front" if final else "face_front"
		var face_set := ("final_face_a" if loadout == "final_a" else "final_face_b") if final else (
			"face_a" if loadout == "pitcher_a" else "face_b")
		check(str(mesh.skin["parts"][face_part]["_dir"]) == face_set, "%s face set" % loadout)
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
				elif name.begins_with("head_") or name.begins_with("skin_"):
					head = maxf(head, alpha)
				if (name.begins_with("torso_") or name.begins_with("head_") or name.begins_with("face_")
						or name.begins_with("cap_") or name.begins_with("skin_") or name.begins_with("features_")
						or name.begins_with("hair_front") or name.begins_with("hair_side")
						or name.begins_with("brows_")) and alpha > 0.001 and alpha < 0.999:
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


## Final art only (R1): one shared atlas, face layer order, the grip / open hand swap at the release, the drawn ball
## on the flight's start and size, the near arm taking over without a gap, the face and glove swap.
func _check_final(rig: Dictionary, driver: Driver) -> void:
	var release := driver.event("release")
	var atlases := {}
	for loadout in ["final_a", "final_b"]:
		var mesh := MeshRig.new()
		mesh.skins_dir = SKINS
		root.add_child(mesh)
		mesh.setup(rig, loadout)
		check(mesh._atlas != null and str(mesh.skin.get("atlas_dir", "")) == "final_atlas", "%s shared atlas" % loadout)
		atlases[str(mesh.skin.get("atlas_dir", ""))] = true
		# The driver holds the ball where this skin's grip hand draws it (as the stage sets it up).
		driver.ball_offset = mesh.ball_offset()
		var glove := str(mesh.skin["parts"]["hand_l"]["_dir"])
		check(glove == ("final_glove_a" if loadout == "final_a" else "final_glove_b"), "%s glove set %s" % [loadout, glove])
		# Face layers in order wherever the head turns (each slot's visible drawings).
		var order := ["skin_", "features_", "hair_", "brows_", "cap_"]
		var layer_fails := 0
		for t in [0.0, 0.62, 0.94, 1.02, 1.12, 1.56]:
			mesh.apply(driver.pose_at(t))
			var z := {}
			for name: String in mesh.part_names():
				var node: CanvasItem = mesh._parts[name]["node"]
				if not node.visible or name == "hair_back":
					continue
				for prefix in order:
					if name.begins_with(prefix):
						z[prefix] = maxi(int(z.get(prefix, -1000)), node.z_index)
			for i in order.size() - 1:
				if z.has(order[i]) and z.has(order[i + 1]) and z[order[i]] >= z[order[i + 1]]:
					layer_fails += 1
			check(z.size() == order.size(), "%s face layers shown at %.2f: %s" % [loadout, t, z.keys()])
		check(layer_fails == 0, "%s face layer order broken %d times" % [loadout, layer_fails])
		# Grip hand until the release, the open hand from it; exactly one throwing hand every frame; the plain or the
		# near arm always drawn opaque (no gap at the hand-over).
		var swap_fails := 0
		var arm_gaps := 0
		var ball_worst := 0.0
		var t2 := 0.0
		while t2 <= driver.length:
			var pose := driver.pose_at(t2)
			mesh.apply(pose)
			var grip: bool = mesh._parts["hand_r"]["node"].visible
			var open: bool = mesh._parts["hand_r_open"]["node"].visible
			if grip == open or open != (t2 >= release):
				swap_fails += 1
			var plain: CanvasItem = mesh._parts["arm_r_lower"]["node"]
			var near: CanvasItem = mesh._parts["arm_r_near"]["node"]
			var cover := maxf(plain.modulate.a if plain.visible else 0.0, near.modulate.a if near.visible else 0.0)
			if cover < 0.5:
				arm_gaps += 1
			if str(pose["ball"]["state"]) == "hand":
				ball_worst = maxf(ball_worst, mesh.drawn_ball_point().distance_to(pose["ball"]["at"]))
			t2 += STEP
		check(swap_fails == 0, "%s grip / open hand swap off at %d frames" % [loadout, swap_fails])
		check(arm_gaps == 0, "%s throwing forearm missing at %d frames" % [loadout, arm_gaps])
		check(ball_worst < 0.05, "%s drawn ball off the driver's held ball by %.3f units" % [loadout, ball_worst])
		mesh.apply(driver.pose_at(release - 0.00001))
		var drawn := mesh.drawn_ball_point()
		check(drawn.distance_to(driver.release_point()) < 0.05, "%s drawn ball %.3f units from the release point" % [loadout,
			drawn.distance_to(driver.release_point())])
		mesh.apply(driver.pose_at(release))
		check(mesh.drawn_ball_point() == Vector2.INF, "%s no drawn ball after the release" % loadout)
		var flight_r := float(mesh.skin["ball"]["radius_units"])
		check(absf(mesh.ball_radius() - flight_r) < 0.25, "%s drawn ball radius %.2f vs flight %.2f" % [loadout,
			mesh.ball_radius(), flight_r])
		print("%s: grip/open swap ok %d, arm gaps %d, held ball %.4f, release %.4f, radius %.2f/%.2f" % [loadout,
			swap_fails, arm_gaps, ball_worst, drawn.distance_to(driver.release_point()), mesh.ball_radius(), flight_r])
		mesh.queue_free()
	driver.ball_offset = Vector2.INF
	check(atlases.size() == 1, "loadouts share one atlas")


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
		# The final skin draws the ball in the grip hand (no ball sprite): where that drawing sits on screen.
		var in_hand: Vector2 = (panel["rig"] as MeshRig).drawn_ball_point() if panel["drawn_ball"] else (
			panel["ball"] as Sprite2D).position
		var held: Vector2 = panel["holder"].transform * in_hand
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
