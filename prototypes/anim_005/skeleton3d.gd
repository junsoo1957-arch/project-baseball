extends RefCounted
## PB-ANIM-005-POC variant D (prototype only): the arms as a 3D joint skeleton projected onto the 2D rig.
## Space: x screen right, y screen down (at depth 0), n nearness (toward the camera +). The game's 2.5D drivers
## already place shoulders and hips on circles whose far side rises (batter, DEPTH_RISE) or near side drops
## (pitcher, depth_drop) on screen; that is the oblique projection screen = (x, y + k * n) used here both ways.
## What the 3D arm changes against the 2D one (natural_arm.gd):
##   - the elbow is where a 3D two-bone chain puts it toward a pole fixed to the body (down and outward: the
##     "elbows down" of a swing, the elbow out to the side of a throw), not a keyed side or swivel on screen,
##   - each bone is foreshortened by its own depth (the upper arm and the forearm separately), so an arm pointing
##     at the camera shortens where it really bends instead of by one keyed share,
##   - a hand's depth comes from the keys' reach_* (how far the arm points along the camera axis): the same keys
##     drive B and D.

const STRETCH := 1.0
const ELBOW_LIMIT := 145.0
const WRIST_LIMIT := 50.0


static func lift(screen: Vector2, n: float, k: float) -> Vector3:
	return Vector3(screen.x, screen.y - k * n, n)


static func project(p: Vector3, k: float) -> Vector2:
	return Vector2(p.x, p.y + k * p.z)


## Nearness of a hand at screen point `hand` for an arm from `shoulder` (3D) that points `reach` (0..1) of the way
## along the camera axis (`toward` +1 at the camera, -1 away): the depth that makes the arm that much straighter.
static func hand_depth(shoulder: Vector3, hand: Vector2, reach: float, length: float, k: float, toward: float) -> float:
	var flat := hand.distance_to(project(shoulder, k))
	var extra := sqrt(maxf(length * length - flat * flat, 0.0)) * clampf(reach, 0.0, 1.0)
	return shoulder.z + toward * extra


## Shoulder slide then held-object shift (3D) so `target` is within reach: [shoulder, shift].
static func reach(shoulder: Vector3, target: Vector3, l1: float, l2: float, slide_max: float, soft := false) -> Array:
	var to_hand := target - shoulder
	var limit := (l1 + l2) * 0.995 * STRETCH
	var dir := to_hand.normalized()
	var d := to_hand.length()
	var slide := minf(maxf(d - limit, 0.0), slide_max)
	shoulder += dir * slide
	d -= slide
	var wanted := minf(d, limit)
	if soft:
		var start := limit * 0.8
		if d > start:
			wanted = start + (limit - start) * (1.0 - exp(-(d - start) / (limit - start)))
	return [shoulder, -dir * maxf(d - wanted, 0.0)]


## Two-bone chain in 3D: elbow toward `pole` (a direction), bend limited to ELBOW_LIMIT. {elbow, hand, bend}.
static func ik(shoulder: Vector3, hand: Vector3, l1: float, l2: float, pole: Vector3) -> Dictionary:
	var d := hand - shoulder
	var dist := d.length()
	var dir := d / dist if dist > 0.001 else Vector3.DOWN
	var closest := sqrt(maxf(l1 * l1 + l2 * l2 + 2.0 * l1 * l2 * cos(deg_to_rad(ELBOW_LIMIT)), 0.0))
	dist = clampf(dist, closest, (l1 + l2) * 0.999)
	hand = shoulder + dir * dist
	var along := (l1 * l1 + dist * dist - l2 * l2) / (2.0 * dist)
	var height := sqrt(maxf(l1 * l1 - along * along, 0.0))
	var side := pole - dir * pole.dot(dir)
	if side.length() < 0.0001:
		side = Vector3.DOWN - dir * dir.y
	var elbow := shoulder + dir * along + side.normalized() * height
	var bend := rad_to_deg((elbow - shoulder).angle_to(hand - elbow))
	return {"elbow": elbow, "hand": hand, "bend": bend}


## Projected bone transforms of a solved arm (scale.x = on-screen length share of the drawn bone).
static func bones(shoulder: Vector3, elbow: Vector3, hand: Vector3, len_upper: float, len_lower: float, k: float,
		scale_y := 1.0) -> Array:
	var s := project(shoulder, k)
	var e := project(elbow, k)
	var h := project(hand, k)
	var upper := Transform2D((e - s).angle(), Vector2(maxf(s.distance_to(e), 0.01) / len_upper, scale_y), 0.0, s)
	var lower := Transform2D((h - e).angle(), Vector2(maxf(e.distance_to(h), 0.01) / len_lower, scale_y), 0.0, e)
	return [upper, lower, h]


## Outward direction of a shoulder from the spine (horizontal) mixed with the pole's fixed parts.
static func pole(shoulder: Vector3, chest_x: float, out_weight: float, down: float, near: float) -> Vector3:
	var out := Vector3(shoulder.x - chest_x, 0.0, shoulder.z)
	out = out.normalized() if out.length() > 0.001 else Vector3.ZERO
	return out * out_weight + Vector3(0.0, down, near)
