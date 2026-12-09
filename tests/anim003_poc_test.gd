extends SceneTree
## PB-ANIM-003 PoC (prototype only): planted feet, joints and hands stay together, the swing accelerates
## hips -> shoulders -> cello in order, the secondary motion is deterministic, and both skins share one rig.
## R1: fists stay on their forearms, the cello shortens gradually, the torso drawings cross-fade without gaps.
## R2: the final Encore skin (one atlas) builds on the same rig: head and torso slot sets, near arms, cello stages
## that never jump in size, grip fists that turn with the handle, a team colour mask; R1 and generic skins still load.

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

	_check_r2(rig, driver)

	# Two skins on one rig: same bones, same motion, every part built.
	var rigs := []
	for skin in ["encore", "encore_r2", "generic"]:
		var mesh := MeshRig.new()
		root.add_child(mesh)
		mesh.setup(rig, skin)
		mesh.apply(driver.pose_at(driver.event("contact")))
		check(mesh.has_prop(), "%s has its bat" % skin)
		check(mesh.vertex_count > 200, "%s meshes" % skin)
		rigs.append(mesh)
	for k in [1, 2]:
		check(rigs[0].bone_global("head").is_equal_approx(rigs[k].bone_global("head")), "same head bone")
		check(rigs[0].bone_global("foot_l").is_equal_approx(rigs[k].bone_global("foot_l")), "same foot bone")
	var expected := ["arm_l", "arm_r", "coat_side", "hair", "hand_l", "hand_r", "leg_l", "leg_r", "seat"]
	for mesh in rigs:
		var names: Array = mesh.part_names()
		for part in expected + (["torso_back"] if mesh.skin_id == "encore_r2" else ["coat_back"]):
			check(part in names, "%s part %s" % [mesh.skin_id, part])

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
		check(stage._panels.size() == {"compare": 3, "skins": 3, "poc": 1}[mode], "%s panels" % mode)
	check(stage._panels[0]["rig"].skin_id == "encore_r2", "poc mode shows the final skin")
	print("ANIM-003 PoC failures: ", failures)
	quit(int(failures > 0))


## R2 final skin checks on one rig instance.
func _check_r2(rig: Dictionary, driver: Driver) -> void:
	var mesh := MeshRig.new()
	root.add_child(mesh)
	mesh.setup(rig, "encore_r2")
	var skin: Dictionary = mesh.skin
	# One atlas and its team mask; every part region lies inside it and holds drawn pixels.
	var atlas := Image.load_from_file(ProjectSettings.globalize_path(MeshRig.SKINS + "encore_r2/" + skin["atlas"]))
	var mask := Image.load_from_file(ProjectSettings.globalize_path(MeshRig.SKINS + "encore_r2/" + skin["mask"]))
	check(atlas.get_size() == mask.get_size(), "atlas and mask sizes")
	var expected := ["arm_l", "arm_l_near", "arm_r", "arm_r_near", "cello", "cello_45", "cello_70", "coat_side", "hair",
		"hand_l", "hand_r", "head_side", "leg_l", "leg_r", "ribbon", "ribbon_side", "seat", "tail_centre", "tail_left",
		"torso_back", "torso_back34"]
	for name in expected:
		check(skin["parts"].has(name), "r2 part %s" % name)
		if not skin["parts"].has(name):
			continue
		var r: Array = skin["parts"][name]["region"]
		var rect := Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))
		check(Rect2i(Vector2i.ZERO, atlas.get_size()).encloses(rect), "%s region inside the atlas" % name)
		check(not atlas.get_region(rect).is_invisible(), "%s region drawn" % name)
	check(mesh.set_team(Color.RED, Color.WHITE), "r2 team mask")

	# Cello stages: weights sum to 1 and change gradually; whichever drawing shows, the grip-to-tip length on screen
	# follows the driver's length (no size pop at a switch).
	var prop: Dictionary = driver.prop_at(driver.event("contact")).duplicate()
	var full := (mesh._stage_transform(prop, 0, 1.0) * _tip(mesh, 0)).distance_to(prop["grip"])
	var last: Array = mesh.stage_weights(1.0)
	var worst_sum := 0.0
	var worst_step := 0.0
	var worst_size := 0.0
	var used := {}
	var length := 1.0
	while length >= float(rig["prop_min_len"]) - 0.0001:
		var w: Array = mesh.stage_weights(length)
		var total := 0.0
		for i in w.size():
			total += float(w[i])
			worst_step = maxf(worst_step, absf(float(w[i]) - float(last[i])))
			if float(w[i]) > 0.001:
				used[i] = true
				var reach: float = (mesh._stage_transform(prop, i, length) * _tip(mesh, i)).distance_to(prop["grip"])
				worst_size = maxf(worst_size, absf(reach / (full * length) - 1.0))
		worst_sum = maxf(worst_sum, absf(total - 1.0))
		last = w
		length -= 0.0025
	check(worst_sum < 0.001, "stage weights sum to 1 (%.4f)" % worst_sum)
	# smoothstep over the +-0.05 blend band: at most 1.5 / 0.1 * 0.0025 = 0.0375.
	check(worst_step < 0.04, "stage weight step %.3f per 0.0025" % worst_step)
	check(worst_size < 0.06, "stage drawn length off by %.1f %%" % (worst_size * 100.0))
	check(used.size() == 3, "all three cello stages used (%s)" % str(used.keys()))

	# Through the swing: the near arms take over at full reach and give the drawing back; every torso, head and arm
	# swap blends over at least two frames at 120 fps (a drawing fully covered by the incoming one may then switch
	# off) and every cello stage swap over at least one (its length moves fastest; the sizes match, checked above); one torso and one head drawing always shows opaque; the grip fists turn with the cello.
	var prev := {}
	var worst_fade := 0.0
	var fade_at := ""
	var worst_stage := 0.0
	var saw_near := false
	var grip_offset := {}
	var worst_grip := 0.0
	var bare := 0
	var t := 0.0
	while t <= driver.length:
		var pose := driver.pose_at(t)
		mesh.apply(pose)
		var raw := {}
		for set_name in mesh.set_alpha:
			for slot_name in mesh.set_alpha[set_name]:
				raw[set_name + ":" + slot_name] = float(mesh.set_alpha[set_name][slot_name])
		var near: Dictionary = mesh._near_weights(pose)
		for side in near:
			raw["near:" + side] = float(near[side])
		for i in mesh.stage_alpha.size():
			if prev.has("stage:%d" % i):
				worst_stage = maxf(worst_stage, absf(float(mesh.stage_alpha[i]) - float(prev["stage:%d" % i])))
			raw["stage:%d" % i] = float(mesh.stage_alpha[i])
		for key in raw:
			if key.begins_with("stage:"):
				continue
			if prev.has(key) and absf(raw[key] - float(prev[key])) > worst_fade:
				worst_fade = absf(raw[key] - float(prev[key]))
				fade_at = "%s at %.3f s" % [key, t]
		prev = raw
		saw_near = saw_near or float(near.get("r", 0.0)) > 0.99
		var shown := {}
		for name in ["torso_back", "torso_back34", "coat_side", "hair", "head_side"]:
			var node: CanvasItem = mesh._parts[name]["node"]
			shown[name] = node.modulate.a if node.visible else 0.0
		if maxf(shown["torso_back"], maxf(shown["torso_back34"], shown["coat_side"])) < 0.999 \
				or maxf(shown["hair"], shown["head_side"]) < 0.999:
			bare += 1
		for side in ["r", "l"]:
			var fist: Node2D = mesh._parts["hand_" + side]["node"]
			var offset := angle_difference((pose["prop"]["axis"] as Vector2).angle(), fist.transform.get_rotation())
			if not grip_offset.has(side):
				grip_offset[side] = offset
			worst_grip = maxf(worst_grip, absf(angle_difference(float(grip_offset[side]), offset)))
		t += STEP
	check(worst_fade < 0.7, "drawing swap step %.2f (%s)" % [worst_fade, fade_at])
	check(worst_stage < 0.95, "cello stage swap step %.2f" % worst_stage)
	print("R2 swap steps: drawings %.2f (%s), cello stages %.2f" % [worst_fade, fade_at, worst_stage])
	check(saw_near, "near arm drawn at full reach")
	check(bare == 0, "frames without an opaque torso or head: %d" % bare)
	check(worst_grip < 0.01, "grip fist turns off the handle by %.3f rad" % worst_grip)
	var rest := driver.pose_at(0.0)
	mesh.apply(rest)
	check(mesh._parts["arm_r"]["node"].visible and not mesh._parts["arm_r_near"]["node"].visible, "stance arm drawing")
	mesh.queue_free()


func _tip(mesh: MeshRig, index: int) -> Vector2:
	var p: Array = mesh._stages[index]["info"]["tip_px"]
	return Vector2(p[0], p[1])
