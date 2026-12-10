extends SceneTree
## PB-ANIM-005-R1: the game's constrained arms (arm_solver.gd) and re-keyed motions.
##   - the stored swivel bakes are what tools/bake_arm_swivels.gd makes from the motions now (no stale bake)
##   - the game motions use constrained arms; the prototype motions keep the earlier arm
##   - over the whole clip: no arm stretched past ArmSolver.STRETCH, no elbow folded past ELBOW_LIMIT, no wrist past
##     WRIST_LIMIT (the glove's keyed turn excepted), no elbow step of more than 30 degrees in 1/120 s (3600 degrees/s: a pop)
##   - the batter's fists on the handle; the back toe planted; the front foot still from the plant to the hold
##   - judgement and release times unchanged (contact 1.165, release 1.02, signature release 1.18); the ball leaves
##     the hand at the release point
##   - an aimed bat (direct_batter.gd) re-solves the arms: the lower fist stays on the handle; a grip fist slips at
##     most GRIP_SLIP toward its forearm
##   - no search at run time: a driver made from a baked motion reads its swivel from the bake

const SwingDriver := preload("res://scripts/ui/characters/mesh/swing_driver.gd")
const PitchDriver := preload("res://scripts/ui/characters/mesh/pitch_driver.gd")
const ArmSolver := preload("res://scripts/ui/characters/mesh/arm_solver.gd")
const MeshRig := preload("res://scripts/ui/characters/mesh/mesh_rig.gd")
const Bake := preload("res://tools/bake_arm_swivels.gd")
const SWING := "res://assets/characters/mesh/batter/swing.json"
const PITCH := "res://assets/characters/mesh/pitcher/pitch.json"
const KICK := "res://assets/characters/mesh/pitcher/signatures/high_kick.json"
const BATTER_RIG := "res://assets/characters/mesh/batter/rig.json"
const PITCHER_RIG := "res://assets/characters/mesh/pitcher/rig.json"
const STEP := 1.0 / 120.0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr(message)
		_failures += 1


func _run() -> void:
	for entry in Bake.FILES:
		var stored: Dictionary = _json(entry[0]).get("swivel_bake", {})
		var differs := Bake.difference(stored, Bake.fresh_bake(entry[0], entry[1]))
		_check(differs <= Bake.TOLERANCE, "stale swivel_bake in %s (%.4f): run tools/bake_arm_swivels.gd" % [entry[0], differs])
	var batter := SwingDriver.new(_json(BATTER_RIG), _json(SWING))
	var pitcher := PitchDriver.new(_json(PITCHER_RIG), PitchDriver.load_motion(PITCH))
	var kick := PitchDriver.new(_json(PITCHER_RIG), PitchDriver.load_motion(KICK))
	_check(batter.constrained and pitcher.constrained and kick.constrained, "game motions use constrained arms")
	var proto := SwingDriver.new(_json("res://prototypes/anim_003/rig_back.json"), _json("res://prototypes/anim_003/swing.json"))
	_check(not proto.constrained, "prototype swing keeps the earlier arm")
	_check(is_equal_approx(batter.event("contact"), 1.165), "contact event (judgement) unchanged")
	_check(is_equal_approx(pitcher.event("release"), 1.02), "release event unchanged")
	_check(is_equal_approx(kick.event("release"), 1.18), "signature release unchanged")
	_check(not kick._bake.is_empty() and kick._bake["r"].size() == int(ceil(kick.length * ArmSolver.STORE_HZ)) + 1,
		"signature carries its own bake")
	_test_batter(batter)
	for driver in [pitcher, kick]:
		_test_pitcher(driver)
	_test_reaim(batter)
	_test_no_search(batter)
	print("ARM_SOLVER_TEST failures=%d" % _failures)
	quit(1 if _failures else 0)


func _test_batter(d: SwingDriver) -> void:
	var toe0 := Vector2.INF
	var foot := Vector2.INF
	var last := {}
	var worst := {"stretch": 0.0, "elbow": 0.0, "wrist": 0.0, "step": 0.0, "hand": 0.0, "toe": 0.0, "foot": 0.0}
	var t := 0.0
	while t <= d.length:
		var p := d.solve(d.state_at(t))
		var prop: Dictionary = p["prop"]
		var spacing := float(d.rig["grip_spacing"]) * maxf(float(prop["len"]), 0.45)
		var grips := {"r": prop["grip"], "l": prop["grip"] - (prop["axis"] as Vector2) * spacing}
		for side in ["r", "l"]:
			_arm(d, p, side, worst, last)
			worst["hand"] = maxf(worst["hand"], (p["hands"][side]["at"] as Vector2).distance_to(grips[side]))
		var toe: Vector2 = p["bones"]["foot_r"] * (d._rest["foot_r"].affine_inverse() * d._tails["foot_r"])
		toe0 = toe if toe0 == Vector2.INF else toe0
		worst["toe"] = maxf(worst["toe"], toe.distance_to(toe0))
		if t >= d.event("plant") and t <= 1.85:
			var at: Vector2 = p["bones"]["foot_l"].origin
			foot = at if foot == Vector2.INF else foot
			worst["foot"] = maxf(worst["foot"], at.distance_to(foot))
		t += STEP
	_limits("batter", worst)
	_check(worst["hand"] < 6.0, "batter fist off its grip on the handle (%.1f)" % worst["hand"])
	_check(worst["toe"] < 0.5, "back toe drags (%.2f)" % worst["toe"])
	_check(worst["foot"] < 0.5, "front foot slides after the plant (%.2f)" % worst["foot"])


func _test_pitcher(d: PitchDriver) -> void:
	var last := {}
	var worst := {"stretch": 0.0, "elbow": 0.0, "wrist": 0.0, "step": 0.0, "foot": 0.0}
	var plant := Vector2.INF
	var t := 0.0
	while t <= d.length:
		var p := d.solve(d.state_at(t))
		_arm(d, p, "r", worst, last)
		_arm(d, p, "l", worst, last, true)
		if t >= d.event("plant") and t <= d.event("finish"):
			var at: Vector2 = p["bones"]["foot_l"].origin
			plant = at if plant == Vector2.INF else plant
			worst["foot"] = maxf(worst["foot"], at.distance_to(plant))
		t += STEP
	_limits("pitcher", worst)
	_check(worst["foot"] < 0.5, "pitcher stride foot slides after the plant (%.2f)" % worst["foot"])
	var release := d.release_point()
	_check(release.distance_to(d.ball_in_hand(d.solve(d.state_at(d.event("release"))))) < 0.001,
		"release point is the ball in the hand at the release")
	_check(release.distance_to(d.hand_at(d.event("release") - 0.01)) < 30.0, "ball does not jump at the release")


## One arm's stretch, elbow bend, wrist and step since the last sample; free: the keyed glove turn is not a wrist.
func _arm(d: Object, p: Dictionary, side: String, worst: Dictionary, last: Dictionary, free := false) -> void:
	var upper: Transform2D = p["bones"]["arm_upper_" + side]
	var lower: Transform2D = p["bones"]["arm_lower_" + side]
	var elbow := absf(rad_to_deg(angle_difference(upper.get_rotation(), lower.get_rotation())))
	worst["stretch"] = maxf(worst["stretch"], float(p["stretch"][side]))
	worst["elbow"] = maxf(worst["elbow"], elbow)
	if not free:
		worst["wrist"] = maxf(worst["wrist"], absf(rad_to_deg(angle_difference(lower.get_rotation(), p["hands"][side]["angle"]))))
	if last.has(side):
		worst["step"] = maxf(worst["step"], absf(elbow - float(last[side])))
	last[side] = elbow


func _limits(who: String, worst: Dictionary) -> void:
	_check(worst["stretch"] <= ArmSolver.STRETCH + 0.005, "%s arm stretched (%.3f)" % [who, worst["stretch"]])
	_check(worst["elbow"] <= ArmSolver.ELBOW_LIMIT + 0.01, "%s elbow folded past the limit (%.1f)" % [who, worst["elbow"]])
	_check(worst["wrist"] <= ArmSolver.WRIST_LIMIT + 0.01, "%s wrist past the limit (%.1f)" % [who, worst["wrist"]])
	_check(worst["step"] <= 30.0, "%s elbow pops (%.1f degrees in 1/120 s)" % [who, worst["step"]])


## The bat aimed 25 degrees about the grip (an off-centre ball): both fists stay on the handle line.
func _test_reaim(d: SwingDriver) -> void:
	for t in [d.event("launch"), d.event("contact"), 1.25]:
		var pose := d.solve(d.state_at(t))
		var prop: Dictionary = (pose["prop"] as Dictionary).duplicate()
		prop["angle"] = float(prop["angle"]) + deg_to_rad(25.0)
		prop["axis"] = Vector2(sin(prop["angle"]), -cos(prop["angle"]))
		d.reaim(pose, prop)
		var grip: Vector2 = prop["grip"]
		var off: Vector2 = (pose["hands"]["l"]["at"] as Vector2) - grip
		_check(absf(off.cross(prop["axis"])) < 2.0, "lower fist off the aimed handle at %.3f (%.1f)" % [t, absf(off.cross(prop["axis"]))])
		_check((pose["hands"]["r"]["at"] as Vector2).distance_to(grip) < 6.0, "top fist off the aimed grip at %.3f" % t)
		for side in ["r", "l"]:
			var hand: Dictionary = pose["hands"][side]
			var bat := (prop["axis"] as Vector2).angle() + PI
			var slip := absf(rad_to_deg(angle_difference(bat, MeshRig.grip_angle({}, hand, prop))))
			_check(slip <= MeshRig.GRIP_SLIP + 0.01, "grip fist slips %.1f degrees off the handle" % slip)


## A driver from the baked motion reads the swivel from the bake by time (no search, no set-up solve).
func _test_no_search(d: SwingDriver) -> void:
	for t in [0.3, d.event("plant"), d.event("contact"), 1.5]:
		var s := d.state_at(t)
		_check(is_equal_approx(float(s["swivel_r"]), ArmSolver.read_bake(d._bake, "r", t)), "swivel read from the bake")
	_check(d._hand_wrap.has("r") and is_equal_approx(float(d._hand_wrap["r"]), float(d._bake["wrap"]["r"])),
		"stance wraps read from the bake")


static func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
