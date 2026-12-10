extends RefCounted
## PB-ANIM-005-R1 (from the PB-ANIM-005-POC prototype, variant A): the constrained arm of the game's 2.5D drivers
## (swing_driver.gd, pitch_driver.gd), used by motions that set "arms": "constrained". The earlier arm (two-bone IK
## with a fixed screen-space elbow side, up to 1.4x stretch and a fist turned without limit) stays for motions
## without it (the PB-ANIM-003/004 prototypes). Here instead:
##   - no stretch beyond STRETCH: a grip out of reach slides the shoulder (protraction, rig.shoulder_reach) and then
##     the held object toward the body; the arm keeps its drawn length. A free hand (the pitcher) eases into full
##     reach (soft IK) instead of snapping straight.
##   - elbow swivel: a continuous channel (-1..1, keys swivel_r / swivel_l, else elbow_r / elbow_l carried as
##     swivels) instead of a +-1 side that switches at a key's midpoint. 1 / -1 is the full bend on one side of the
##     shoulder-hand line, 0 the elbow on the line (bent toward or away from the camera, drawn foreshortened).
##   - wrist-aware swivel: within SWIVEL_RANGE of the keyed swivel the elbow swivels so the forearm points where the
##     fist must point and the wrist stays inside WRIST_LIMIT; the rest of the turn is clamped. That search runs
##     offline (tools/bake_arm_swivels.gd) and is stored in the motion as swivel_bake, read back by time: no
##     search and no set-up work at run time.
##   - elbow bend limit (ELBOW_LIMIT): the forearm never folds flat onto the upper arm (the mesh pinches past it).

const STRETCH := 1.04
const WRIST_LIMIT := 50.0
## How far (in cos units, -1..1) the swivel may leave the keyed swivel to save the wrist, and the cost of leaving it.
const SWIVEL_RANGE := 0.9
const SWIVEL_COST := 0.35
const ELBOW_LIMIT := 145.0
## Share of the reach where soft IK starts (reach(soft)).
const SOFT_START := 0.8
## Past this wrist error (degrees, at the keyed swivel) the swivel stops trying and the fist eases back to its forearm: near
## 180 degrees the shortest turn changes side, and a fist chasing it would flip.
const HOPELESS := [110.0, 160.0]


## Shoulder slide then held-object shift so `target` is within reach of `shoulder`; returns [shoulder, shift].
## soft (a free hand, the pitcher): past SOFT_START of the reach the hand eases toward full reach instead of
## meeting it (soft IK): near full reach the elbow angle of a two-bone arm changes many times faster than the
## distance (it snapped 88 -> 5 degrees in 13 ms at the hand break), so the hand gives a little instead.
static func reach(shoulder: Vector2, target: Vector2, l1: float, l2: float, slide_max: float, soft := false) -> Array:
	var to_hand := target - shoulder
	var limit := (l1 + l2) * 0.995 * STRETCH
	var dir := to_hand.normalized()
	var d := to_hand.length()
	var slide := minf(maxf(d - limit, 0.0), slide_max)
	shoulder += dir * slide
	d -= slide
	var wanted := minf(d, limit)
	if soft:
		wanted = soft_reach(d, limit)
	return [shoulder, -dir * maxf(d - wanted, 0.0)]


## Soft IK distance: unchanged below SOFT_START of the limit, then an exponential approach to the limit.
static func soft_reach(d: float, limit: float) -> float:
	var start := limit * SOFT_START
	if d <= start:
		return d
	var band := limit - start
	return start + band * (1.0 - exp(-(d - start) / band))


## The arm: [upper Transform2D, lower Transform2D, elbow, wrist angle used (degrees), forearm angle (rad), swivel].
## `scale_x` is the drawing scale the rig expects on the bones' x (length share), `want` the absolute angle the fist
## should take (NAN: follow the forearm).
static func solve(shoulder: Vector2, hand: Vector2, l1: float, l2: float, swivel: float, want: float,
		len_upper: float, len_lower: float, scale_y := 1.0, want_relative := false, search := true) -> Dictionary:
	var d := hand - shoulder
	var dir := d.normalized() if d.length() > 0.001 else Vector2.DOWN
	# Elbow bend limit: the shortest shoulder-to-hand distance the folded arm allows.
	var closest := sqrt(maxf(l1 * l1 + l2 * l2 + 2.0 * l1 * l2 * cos(deg_to_rad(ELBOW_LIMIT)), 0.0))
	if d.length() < closest:
		hand = shoulder + dir * closest
		d = hand - shoulder
	var dist := minf(d.length(), (l1 + l2) * STRETCH - 0.001)
	var stretch := maxf(1.0, dist / ((l1 + l2) * 0.999))
	var a := l1 * stretch
	var b := l2 * stretch
	var r := clampf(d.length(), absf(a - b) + 0.01, a + b - 0.001)
	var along := (a * a + r * r - b * b) / (2.0 * r)
	var height := sqrt(maxf(a * a - along * along, 0.0))
	var normal := dir.orthogonal()
	var c_key := clampf(swivel, -1.0, 1.0)
	var c := c_key
	var fore_key := (hand - (shoulder + dir * along + normal * height * c_key)).angle()
	var error := 0.0
	var weight := 0.0
	if not is_nan(want):
		if want_relative:
			want = fore_key + want
		# Error at the keyed swivel, then measured continuously from it (the forearm turns < 180 degrees over the swivel).
		error = rad_to_deg(angle_difference(fore_key, want))
		weight = 1.0 - smoothstep(HOPELESS[0], HOPELESS[1], absf(error))
	if weight > 0.0 and search:
		var lo := maxf(-1.0, c_key - SWIVEL_RANGE)
		var hi := minf(1.0, c_key + SWIVEL_RANGE)
		for i in 40:
			var m1 := lo + (hi - lo) / 3.0
			var m2 := hi - (hi - lo) / 3.0
			if _cost(m1, c_key, shoulder, dir, normal, along, height, hand, fore_key, error, weight) \
					< _cost(m2, c_key, shoulder, dir, normal, along, height, hand, fore_key, error, weight):
				hi = m2
			else:
				lo = m1
		c = (lo + hi) * 0.5
	var elbow := shoulder + dir * along + normal * height * c
	var forearm := (hand - elbow).angle()
	var wrist := 0.0
	if not is_nan(want):
		var left := error - rad_to_deg(angle_difference(fore_key, forearm))
		wrist = clampf(left, -WRIST_LIMIT, WRIST_LIMIT) * weight
	var upper := Transform2D((elbow - shoulder).angle(), Vector2(shoulder.distance_to(elbow) / len_upper, scale_y), 0.0, shoulder)
	var lower := Transform2D(forearm, Vector2(elbow.distance_to(hand) / len_lower, scale_y), 0.0, elbow)
	return {"upper": upper, "lower": lower, "elbow": elbow, "wrist": wrist, "forearm": forearm, "swivel": c,
		"stretch": stretch, "hand": hand, "wrist_error": error}


static func _cost(c: float, c_key: float, shoulder: Vector2, dir: Vector2, normal: Vector2, along: float,
		height: float, hand: Vector2, fore_key: float, error: float, weight: float) -> float:
	var elbow := shoulder + dir * along + normal * height * c
	var wrist := absf(error - rad_to_deg(angle_difference(fore_key, (hand - elbow).angle())))
	var over := maxf(wrist - WRIST_LIMIT * 0.8, 0.0) / 30.0
	return weight * over * over + SWIVEL_COST * (c - c_key) * (c - c_key)


## Baked swivel curve: the wrist-aware swivel solved at BAKE_HZ over the clip, smoothed with a Gaussian of
## BAKE_SIGMA seconds (a per-frame search jumped when the wrist error crossed the hopeless band in two or three
## frames of the fastest swing: 95-103 degree elbow steps, measured) and stored at STORE_HZ.
const BAKE_HZ := 240.0
const BAKE_SIGMA := 0.025
const STORE_HZ := 120.0


static func smooth(values: PackedFloat32Array, hz: float, sigma: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(values.size())
	var radius := int(ceil(sigma * hz * 3.0))
	for i in values.size():
		var total := 0.0
		var weights := 0.0
		for k in range(-radius, radius + 1):
			var j := clampi(i + k, 0, values.size() - 1)
			var w := exp(-0.5 * pow(float(k) / (sigma * hz), 2.0))
			total += values[j] * w
			weights += w
		out[i] = total / weights
	return out


static func sample(values: PackedFloat32Array, hz: float, t: float) -> float:
	var x := clampf(t * hz, 0.0, float(values.size() - 1))
	var i := mini(int(x), values.size() - 2)
	return lerpf(values[i], values[i + 1], x - i)


## Read back a stored curve (swivel_bake.r / .l at swivel_bake.hz) at clip time t.
static func read_bake(bake: Dictionary, side: String, t: float) -> float:
	var values: Array = bake[side]
	var x := clampf(t * float(bake["hz"]), 0.0, float(values.size() - 1))
	var i := mini(int(x), values.size() - 2)
	return lerpf(float(values[i]), float(values[i + 1]), x - i)


## A motion whose keys name an elbow side (elbow_r / elbow_l, +-1) but no swivel gets that side as its swivel, so
## the channel interpolates through 0 between keys of opposite sides; the first key always has one.
static func add_swivels(motion: Dictionary) -> Dictionary:
	motion = motion.duplicate(true)
	var last := {"swivel_r": -1.0, "swivel_l": -1.0}
	for key: Dictionary in motion["keys"]:
		for side in ["r", "l"]:
			var field: String = "swivel_" + side
			if key.has(field):
				last[field] = float(key[field])
			elif key.has("elbow_" + side):
				last[field] = float(key["elbow_" + side])
				key[field] = last[field]
	var first: Dictionary = motion["keys"][0]
	for field in last:
		if not first.has(field):
			first[field] = -1.0
	return motion
