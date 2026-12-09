extends SceneTree
## PB-ANIM-003 PoC (prototype only): planted feet, joints and hands stay together, the swing accelerates
## hips -> shoulders -> cello in order, the secondary motion is deterministic, and both skins share one rig.
## R1: fists stay on their forearms, the cello shortens gradually, the torso drawings cross-fade without gaps.

const Driver := preload("res://prototypes/anim_003/swing_driver.gd")
const MeshRig := preload("res://prototypes/anim_003/mesh_rig.gd")
const Stage := preload("res://prototypes/anim_003/poc_stage.tscn")
const RIG := "res://prototypes/anim_003/rig_back.json"
const SWING := "res://prototypes/anim_003/swing.json"
const STEP := 1.0 / 120.0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr(message)
		failures += 1


func _end(pose: Dictionary, bone: String, rig: Dictionary, lengths: Dictionary) -> Vector2:
	var t: Transform2D = pose["bones"][bone]
	return t.origin + t.x.normalized() * lengths[bone] * t.x.length()


func run() -> void:
	var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RIG))
	var motion: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SWING))
	var driver := Driver.new(rig, motion)
	var lengths := {}
	for b in rig["bones"]:
		lengths[b[0]] = Vector2(b[3][0], b[3][1]).distance_to(Vector2(b[2][0], b[2][1]))

	# Events in swing order.
	var order := ["load", "coil", "plant", "launch", "contact", "finish"]
	for i in order.size() - 1:
		check(driver.event(order[i]) < driver.event(order[i + 1]), "event order %s" % order[i])

	# Planted back toe all clip; front ankle from the plant to the end of the hold.
	var toe0: Vector2 = _end(driver.pose_at(0.0), "foot_r", rig, lengths)
	var plant := driver.event("plant")
	var ankle: Vector2 = driver.pose_at(plant)["bones"]["foot_l"].origin
	var worst_toe := 0.0
	var worst_ankle := 0.0
	var worst_joint := 0.0
	var worst_hand := 0.0
	var worst_wrist := 0.0
	var shortest := 9.0
	var len_step := 0.0
	var last_len := -1.0
	var t := 0.0
	while t <= driver.length:
		var pose := driver.pose_at(t)
		worst_toe = maxf(worst_toe, _end(pose, "foot_r", rig, lengths).distance_to(toe0))
		if t >= plant and t <= 1.85:
			worst_ankle = maxf(worst_ankle, pose["bones"]["foot_l"].origin.distance_to(ankle))
		for pair in [["arm_upper_r", "arm_lower_r"], ["arm_upper_l", "arm_lower_l"], ["leg_upper_r", "leg_lower_r"],
				["leg_upper_l", "leg_lower_l"], ["leg_lower_r", "foot_r"], ["leg_lower_l", "foot_l"]]:
			worst_joint = maxf(worst_joint, _end(pose, pair[0], rig, lengths).distance_to(pose["bones"][pair[1]].origin))
		worst_hand = maxf(worst_hand, _end(pose, "arm_lower_r", rig, lengths).distance_to(pose["prop"]["grip"]))
		# R1: each fist sits on its grip point and on the end of its own forearm (no wrist gap).
		for side in ["r", "l"]:
			worst_wrist = maxf(worst_wrist, _end(pose, "arm_lower_" + side, rig, lengths).distance_to(pose["hands"][side]["at"]))
		var prop: Dictionary = driver.prop_at(t)
		shortest = minf(shortest, float(prop["len"]))
		if last_len >= 0.0:
			len_step = maxf(len_step, absf(float(prop["len"]) - last_len))
		last_len = float(prop["len"])
		t += STEP
	check(worst_toe < 1.0, "back toe slides %.2f units" % worst_toe)
	check(worst_ankle < 1.0, "front ankle slides %.2f units" % worst_ankle)
	check(worst_joint < 0.05, "joint gap %.3f units" % worst_joint)
	check(worst_hand < 1.0, "top hand off the grip %.2f units" % worst_hand)
	check(worst_wrist < 1.0, "fist off its forearm %.2f units" % worst_wrist)
	# R1: the cello never drops below its shortest drawn length and shortens gradually (PoC: 0.35, 0.288 per step).
	check(shortest >= float(rig["prop_min_len"]) - 0.001, "cello shortest %.3f" % shortest)
	check(len_step < 0.15, "cello length step %.3f per 1/120 s" % len_step)

	# Kinetic chain: hips peak first, then the shoulders, then the cello; the cello is fast.
	var peaks := {}
	for field in ["hips", "turn", "cello"]:
		var best := 0.0
		var at := 0.0
		t = 0.9
		while t <= 1.3:
			var speed := absf(float(driver.state_at(t + 0.004)[field]) - float(driver.state_at(t - 0.004)[field])) / 0.008
			if speed > best:
				best = speed
				at = t
			t += 0.002
		peaks[field] = [at, best]
	check(peaks["hips"][0] < peaks["turn"][0], "hips peak before shoulders %s" % str(peaks))
	check(peaks["turn"][0] < peaks["cello"][0], "shoulders peak before cello %s" % str(peaks))
	check(peaks["cello"][1] > 2000.0, "cello speed %.0f deg/s" % peaks["cello"][1])
	check(peaks["cello"][1] > peaks["turn"][1] * 2.0, "cello faster than the shoulders")

	# Determinism: seeking back re-simulates the chains to the same result; a fresh driver agrees.
	var a: Dictionary = driver.pose_at(1.3)["bones"]
	driver.pose_at(2.2)
	var b: Dictionary = driver.pose_at(1.3)["bones"]
	var c: Dictionary = Driver.new(rig, motion).pose_at(1.3)["bones"]
	for bone in a:
		check(a[bone].is_equal_approx(b[bone]) and a[bone].is_equal_approx(c[bone]), "deterministic %s" % bone)
	# The hair and coat tails really trail (R1): through the swing each chain tip leaves its rest shape on its
	# anchor bone, and the turn push makes that lag at least 1.5 times what the anchor motion alone gives.
	var calm := rig.duplicate(true)
	for chain in calm["springs"]:
		calm["springs"][chain].erase("swing")
	var still := Driver.new(calm, motion)
	for pair in [["hair_3", "head", 45.0], ["tail_l2", "pelvis", 15.0]]:
		var lag := [0.0, 0.0]
		var drivers := [Driver.new(rig, motion), still]
		for k in 2:
			var start: Dictionary = drivers[k].pose_at(0.0)["bones"]
			var rest_tip: Vector2 = start[pair[0]].origin - start[pair[1]].origin
			t = 1.0
			while t < 1.8:
				var now: Dictionary = drivers[k].pose_at(t)["bones"]
				lag[k] = maxf(lag[k], (now[pair[0]].origin - now[pair[1]].origin).distance_to(rest_tip))
				t += STEP
		check(lag[0] > pair[2], "%s trails %.1f units" % [pair[0], lag[0]])
		check(lag[0] > lag[1] * 1.5, "%s turn push %.1f vs %.1f" % [pair[0], lag[0], lag[1]])

	# R1 slot crossfade: the drawings' weights change gradually with the turn, and across a slot edge the outgoing
	# torso stays opaque under the incoming one (never see-through).
	var probe := MeshRig.new()
	root.add_child(probe)
	probe.setup(rig, "encore")
	var weights_before: Dictionary = probe.slot_weights(-60.0)
	var worst_slot_step := 0.0
	var turn := -60.0
	while turn <= 140.0:
		var w: Dictionary = probe.slot_weights(turn)
		for k in w:
			worst_slot_step = maxf(worst_slot_step, absf(float(w[k]) - float(weights_before.get(k, 0.0))))
		weights_before = w
		turn += 0.5
	check(worst_slot_step < 0.05, "slot weight step %.3f per 0.5 deg" % worst_slot_step)
	var edge: Dictionary = driver.pose_at(driver.event("contact")).duplicate()
	edge["turn"] = float(rig["slots"]["side"][0])
	probe.apply(edge)
	var opaque := 0.0
	var both := 0
	for part in ["coat_back", "coat_side"]:
		var node: CanvasItem = probe._parts[part]["node"]
		both += int(node.visible)
		opaque = maxf(opaque, node.modulate.a)
	check(both == 2 and opaque > 0.999, "slot edge: both torsos drawn, one opaque (%d, %.2f)" % [both, opaque])
	probe.queue_free()

	# Two skins on one rig: same bones, same motion, every part built.
	var rigs := []
	for skin in ["encore", "generic"]:
		var mesh := MeshRig.new()
		root.add_child(mesh)
		mesh.setup(rig, skin)
		mesh.apply(driver.pose_at(driver.event("contact")))
		check(mesh.has_prop(), "%s has its bat" % skin)
		check(mesh.vertex_count > 200, "%s meshes" % skin)
		rigs.append(mesh)
	check(rigs[0].bone_global("head").is_equal_approx(rigs[1].bone_global("head")), "same head bone")
	check(rigs[0].bone_global("foot_l").is_equal_approx(rigs[1].bone_global("foot_l")), "same foot bone")
	var expected := ["arm_l", "arm_r", "coat_back", "coat_side", "hair", "hand_l", "hand_r", "leg_l", "leg_r", "seat"]
	for mesh in rigs:
		var names: Array = mesh.part_names()
		for part in expected:
			check(part in names, "part %s" % part)

	# Stage: the motion clock holds at contact for the hit stop and every mode opens.
	var stage := Stage.instantiate()
	stage.fixed_time = 0.0
	root.add_child(stage)
	await process_frame
	var contact := driver.event("contact")
	check(is_equal_approx(stage.motion_time(contact + 0.05), contact), "hit stop holds")
	check(is_equal_approx(stage.motion_time(contact + 0.2), contact + 0.2 - stage.hit_stop()), "clock resumes")
	for mode in ["compare", "skins", "poc"]:
		stage._open(mode)
		await process_frame
		check(stage._panels.size() == {"compare": 3, "skins": 2, "poc": 1}[mode], "%s panels" % mode)
	print("ANIM-003 PoC failures: ", failures)
	quit(int(failures > 0))
