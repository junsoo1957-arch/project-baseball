extends "res://scripts/ui/characters/mesh/swing_driver.gd"
## 2.5D pitcher driver (PB-ANIM-004; in the game since PB-INTEGRATION-007, prototypes/anim_004 extends it).
## Turns the key poses of pitch.json into bone poses for the front-view pitcher skeleton (rig_pitcher.json; the PoC's
## pitch_poc.json / rig_pitcher_poc.json run on it unchanged) and the shared mesh rig (mesh_rig.gd).
## Reused from the batter driver: key interpolation with per-key easing and per-field lag (the kinetic chain:
## hips, shoulders, then the throwing hand), two-bone IK with cartoon stretch, the head twist and the fixed-step
## spring chains (pose_at(t) is the same whatever order times are asked in).
## Pitcher fields (screen units, y down, ground 0, rubber at x 0; angles in degrees):
##   pelvis, tilt (side bend of the hips), spine (extra side bend of the chest), turn (where the chest faces about
##   the vertical axis: 0 camera, -90 screen left, + screen right), hips (where the pelvis faces), head, head_turn
##   foot_r (pivot ankle, on the rubber), foot_l (stride ankle), foot_*_angle; bend_r / bend_l (knee side, +-1)
##   hand_r (throwing hand), hand_l (glove), elbow_r / elbow_l (+-1), wrist_r / wrist_l (hand turn on the forearm)
##   reach_r / reach_l (0..1, how far the arm points at the camera: shorter on screen, near arm drawing)
##   near (0..0.15): the upper body is drawn that much larger as it lunges toward the camera (pelvis up stays)
##   fore_r / fore_l (0..1, R1): leg foreshortening, the leg drawn shorter instead of folding (leg_share)
##   layers: draw order of the arms, legs and hands per pose
## The ball: in the glove until the hand break, in the throwing hand until the release, then free (pose.ball).
## The release point is the ball in the hand at events.release exactly, so the flight starts where the hand is.
## PB-ANIM-005-R1: with "arms": "constrained" (arm_solver.gd) the arms keep their drawn length (a hand out of reach
## eases toward full reach, soft IK, instead of stretching or snapping straight), the elbow follows the baked swivel
## channel (swivel_bake) instead of a +-1 side switched at a key's midpoint, and wrist_r / wrist_l are where the hand
## wants to point against the forearm: the elbow swivels toward it and the rest is clamped to the wrist limit.
## "wrist_free": sides whose hand turn is applied as keyed, on the keyed swivel (the glove: its turn is part of
## the drawing, not a wrist bend).

const PITCH_PLANTED := ["foot_r", "foot_l", "foot_r_angle", "foot_l_angle"]
const PITCH_PICKED := ["layers", "elbow_r", "elbow_l", "bend_r", "bend_l", "pose"]
const PITCH_ARM_STRETCH := 1.25
const LEG_SHARE_MIN := 0.5

## The held ball's centre from the wrist in the forearm's frame (rig units at hand scale 1): from the skin's grip
## hand with the ball drawn in (mesh_rig.gd ball_offset()); unset, rig.ball_offset along the forearm.
var ball_offset := Vector2.INF
var _wrist_free: Array = []


func _init(rig_data: Dictionary, motion: Dictionary) -> void:
	_wrist_free = motion.get("wrist_free", [])
	super(rig_data, motion)


func _planted() -> Array:
	return PITCH_PLANTED


func _picked() -> Array:
	return PITCH_PICKED


func _prepare() -> void:
	pass


## The hair chain hangs from the head: the spring steps (240 Hz) need only the spine and head, not the limbs.
func _sim_fields() -> Array:
	return ["pelvis", "tilt", "spine", "turn", "hips", "head", "head_turn", "near"]


func _sim_bones(s: Dictionary) -> Dictionary:
	var tilt := deg_to_rad(float(s["tilt"]))
	var lean := tilt + deg_to_rad(float(s["spine"]))
	var big := 1.0 + float(s.get("near", 0.0))
	var pelvis: Vector2 = s["pelvis"]
	var chest: Vector2 = pelvis + (_rest["chest"].origin - _rest["pelvis"].origin).rotated(tilt)
	var neck: Vector2 = chest + (_rest["head"].origin - _rest["chest"].origin).rotated(lean) * big
	var head := Transform2D(_rest["head"].get_rotation() + lean + deg_to_rad(float(s["head"])), Vector2(big, big), 0.0, neck)
	return {"head": twist(neck.x, deg_to_rad(float(s["head_turn"])), float(rig.get("head_radius", 56.0)) * big) * head}


func solve(s: Dictionary) -> Dictionary:
	var bones := {}
	var tilt := deg_to_rad(float(s["tilt"]))
	var lean := tilt + deg_to_rad(float(s["spine"]))
	var turn := deg_to_rad(float(s["turn"]))
	var hips := deg_to_rad(float(s["hips"]))
	var big := 1.0 + float(s.get("near", 0.0))
	var drop := float(rig.get("depth_drop", 0.0))
	var pelvis: Vector2 = s["pelvis"]
	bones["pelvis"] = Transform2D(_rest["pelvis"].get_rotation() + tilt, pelvis)
	var chest: Vector2 = pelvis + (_rest["chest"].origin - _rest["pelvis"].origin).rotated(tilt)
	bones["chest"] = Transform2D(_rest["chest"].get_rotation() + lean, Vector2(big, big), 0.0, chest)
	var neck: Vector2 = chest + (_rest["head"].origin - _rest["chest"].origin).rotated(lean) * big
	var head := Transform2D(_rest["head"].get_rotation() + lean + deg_to_rad(float(s["head"])), Vector2(big, big), 0.0, neck)
	var head_twist := {"centre": neck.x, "angle": deg_to_rad(float(s["head_turn"])),
		"radius": float(rig.get("head_radius", 56.0)) * big}
	bones["head"] = twist(neck.x, head_twist["angle"], head_twist["radius"]) * head
	# Shoulders on a circle about the spine: x from the turn, the nearer one a little lower on screen.
	var half := float(rig["shoulder_half_width"])
	var centre: Vector2 = (_rest["arm_upper_r"].origin + _rest["arm_upper_l"].origin) * 0.5 - _rest["chest"].origin
	var shoulders := {}
	for side: String in ["r", "l"]:
		var sign := -1.0 if side == "r" else 1.0
		var depth := -sign * half * sin(turn)
		shoulders[side] = chest + ((centre + Vector2(sign * half * cos(turn), depth * drop)) * big).rotated(lean)
	var near_share := float(rig.get("arm_near_share", 1.0))
	var arm_share := {}
	var stretch := {}
	var hands := {}
	var swivel := {}
	for side: String in ["r", "l"]:
		var upper := "arm_upper_" + side
		var lower := "arm_lower_" + side
		var share := 1.0 - (1.0 - near_share) * clampf(float(s["reach_" + side]), 0.0, 1.0)
		var l1: float = _len[upper] * share * big
		var l2: float = _len[lower] * share * big
		if constrained:
			var target: Vector2 = s["hand_" + side]
			target += ArmSolver.reach(shoulders[side], target, l1, l2, 0.0, true)[1]
			var free := side in _wrist_free
			var keyed := deg_to_rad(float(s["wrist_" + side]))
			var solved := ArmSolver.solve(shoulders[side], target, l1, l2, float(s["swivel_" + side]),
				NAN if free else keyed, _len[upper], _len[lower], big, true, _baking and not free)
			bones[upper] = solved["upper"]
			bones[lower] = solved["lower"]
			var hand_turn := keyed if free else deg_to_rad(float(solved["wrist"]))
			hands[side] = {"at": solved["hand"], "angle": float(solved["forearm"]) + hand_turn, "scale": big}
			arm_share[side] = share
			stretch[side] = solved["stretch"]
			swivel[side] = solved["swivel"]
			continue
		var arm := ik(shoulders[side], s["hand_" + side], l1, l2, float(s["elbow_" + side]), PITCH_ARM_STRETCH)
		bones[upper] = Transform2D(arm[0], Vector2(arm[2] * share * big, big), 0.0, shoulders[side])
		bones[lower] = Transform2D(arm[1], Vector2(arm[2] * share * big, big), 0.0, arm[3])
		var wrist: Vector2 = arm[3] + Vector2.from_angle(arm[1]) * l2 * arm[2]
		hands[side] = {"at": wrist, "angle": float(arm[1]) + deg_to_rad(float(s["wrist_" + side])), "scale": big}
		arm_share[side] = share
		stretch[side] = arm[2]
	# Legs: hips on their own circle, ankles where the keys put them (the pivot foot on the rubber).
	var hip_half := float(rig["hip_half_width"])
	for side: String in ["r", "l"]:
		var sign := -1.0 if side == "r" else 1.0
		var depth := -sign * hip_half * sin(hips)
		var hip: Vector2 = pelvis + Vector2(sign * hip_half * cos(hips), depth * drop).rotated(tilt)
		var ankle: Vector2 = s["foot_" + side]
		var short := leg_share(hip, ankle, side, float(s.get("fore_" + side, 0.0)))
		var l1 := float(_len["leg_upper_" + side]) * short
		var l2 := float(_len["leg_lower_" + side]) * short
		var leg := ik(hip, ankle, l1, l2, float(s["bend_" + side]), 1.03)
		bones["leg_upper_" + side] = Transform2D(leg[0], Vector2(leg[2] * short, 1.0), 0.0, hip)
		bones["leg_lower_" + side] = Transform2D(leg[1], Vector2(leg[2] * short, 1.0), 0.0, leg[3])
		bones["foot_" + side] = Transform2D(_rest["foot_" + side].get_rotation() + deg_to_rad(float(s["foot_%s_angle" % side])),
			leg[3] + Vector2.from_angle(leg[1]) * l2 * leg[2])
	return {"bones": bones, "turn": s["turn"], "hips": s["hips"], "layers": s["layers"], "pose": s["pose"],
		"shoulders": shoulders, "stretch": stretch, "hands": hands, "arm_share": arm_share, "head_turn": s["head_turn"],
		"head_twist": head_twist, "scale": big, "swivel": swivel}


## On-screen share of a leg's length (R1 leg foreshortening): fore 0 keeps the full leg (the knee folds to reach
## the ankle); fore 1 shortens the leg to the hip-to-ankle distance (a leg swinging away from or toward the camera
## reads shorter instead of folding into a sliver). Never below LEG_SHARE_MIN.
func leg_share(hip: Vector2, ankle: Vector2, side: String, fore: float) -> float:
	if fore <= 0.0:
		return 1.0
	var full := float(_len["leg_upper_" + side]) + float(_len["leg_lower_" + side])
	var fit := clampf(hip.distance_to(ankle) / (full * 0.97), LEG_SHARE_MIN, 1.0)
	return lerpf(1.0, fit, clampf(fore, 0.0, 1.0))


## The ball centre held in a solved pose: where the grip hand draws it (or ahead of the wrist along the hand).
func ball_in_hand(solved: Dictionary) -> Vector2:
	var hand: Dictionary = solved["hands"]["r"]
	var offset := ball_offset if ball_offset != Vector2.INF else Vector2(float(rig.get("ball_offset", 12.0)), 0.0)
	return hand["at"] + offset.rotated(float(hand["angle"])) * float(hand["scale"])


## Where the ball leaves the hand (the ball in the hand at events.release).
func release_point() -> Vector2:
	return ball_in_hand(solve(state_at(event("release"))))


## Throwing hand (ball point) at time t without the springs: the arm smear samples.
func hand_at(t: float) -> Vector2:
	return ball_in_hand(solve(state_at(clampf(t, 0.0, length))))


func pose_at(t: float) -> Dictionary:
	var pose := super.pose_at(t)
	var held := "glove" if t < event("hand_break") else ("hand" if t < event("release") else "free")
	pose["ball"] = {"state": held, "at": ball_in_hand(pose) if held == "hand" else pose["hands"]["l"]["at"]}
	return pose


## A pitch motion file; a signature variant names its base ("base": path) and changes only what differs:
##   "shift": [[from, by], ...]  every key and event at or after `from` seconds moves by `by` (a held balance, a
##                               quicker drive), applied in order before the edits below
##   "keys": {pose name: {field: value}}  fields changed on the base key of that name (the first one)
##   "insert": [key, ...]         extra keys (sorted in by t); "events", "lag", "phases", "length": replaced
## so a signature pitcher keeps the common rig, the release sync and the ball flight of the common pitch.
## The base's swivel_bake is for the base's timeline: a variant carries its own (tools/bake_arm_swivels.gd).
static func load_motion(path: String) -> Dictionary:
	var motion: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not motion.has("base"):
		return motion
	var base := load_motion(str(motion["base"]))
	var keys: Array = base["keys"].duplicate(true)
	var events: Dictionary = base.get("events", {}).duplicate()
	var length := float(base["length"])
	var phases: Array = base.get("phases", []).duplicate(true)
	for pair in motion.get("shift", []):
		var from := float(pair[0])
		var by := float(pair[1])
		for key in keys:
			if float(key["t"]) >= from - 0.0001:
				key["t"] = float(key["t"]) + by
		for name in events:
			if float(events[name]) >= from - 0.0001:
				events[name] = float(events[name]) + by
		for phase in phases:
			if float(phase[0]) >= from - 0.0001:
				phase[0] = float(phase[0]) + by
		length += by
	var edits: Dictionary = motion.get("keys", {})
	for key in keys:
		var name := str(key.get("pose", ""))
		if edits.has(name):
			for field in edits[name]:
				key[field] = edits[name][field]
			edits = edits.duplicate()
			edits.erase(name)
	keys.append_array(motion.get("insert", []))
	keys.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["t"]) < float(b["t"]))
	var out := base.duplicate()
	out.erase("base")
	out.erase("swivel_bake")
	if motion.has("swivel_bake"):
		out["swivel_bake"] = motion["swivel_bake"]
	out["keys"] = keys
	out["events"] = motion.get("events", events)
	out["lag"] = motion.get("lag", base.get("lag", {}))
	out["phases"] = motion.get("phases", phases)
	out["length"] = float(motion.get("length", length))
	out["name"] = motion.get("name", "")
	return out
