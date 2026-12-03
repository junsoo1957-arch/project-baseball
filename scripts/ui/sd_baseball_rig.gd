extends RefCounted
## Presentation-only pitcher joints in normalized screen coordinates.

const PITCHER_HEAD = preload("res://assets/characters/sd_pitcher_head.svg")
const INK := Color("#101a31")
const SKIN := Color("#e9a471")
const PANTS := Color("#fff1ce")
const SHADE := Color("#aab3ad")
const BOOT := Color("#253655")
const MINT := Color("#55d7b5")
const WINE := Color("#a8425b")
const CREAM := Color("#ffcc82")
# Progress, hips, lead-foot lift, wrist, glove. The release key is shared
# by the wind-up and finish. The stride lands before the wrist accelerates.
const AUTHOR_RELEASE := Vector2(.530, .280)
const WINDUP := [
	[0.0, .000, .000, .00, .491, .365, .470, .359],
	[.16, -.007, -.007, .24, .476, .348, .474, .347],
	[.40, -.017, -.018, 1.0, .481, .345, .480, .345],
	[.60, -.011, -.009, .65, .441, .329, .516, .334],
	[.76, .002, .000, .10, .435, .280, .532, .353],
	[.86, .020, .006, .00, .453, .250, .520, .370],
	[.94, .029, .009, .00, .490, .247, .500, .374],
	[1.0, .032, .012, .00, .530, .280, .490, .374]
]
const FOLLOW := [
	[0.0, .032, .012, .00, .530, .280, .490, .374],
	[.17, .040, .018, -.25, .572, .316, .490, .379],
	[.38, .046, .022, -.56, .564, .363, .494, .382],
	[.57, .033, .015, -.49, .530, .391, .494, .379],
	[.77, .015, .007, -.19, .507, .378, .484, .367],
	[1.0, .000, .000, .00, .491, .365, .470, .359]
]


static func _sample(keys: Array, time: float) -> PackedFloat32Array:
	var to := 1
	while to < keys.size() - 1 and time > float(keys[to][0]):
		to += 1
	var left: Array = keys[to - 1]
	var right: Array = keys[to]
	var start := float(left[0])
	var end := float(right[0])
	var u := clampf(inverse_lerp(start, end, time), 0.0, 1.0)
	var earlier: Array = keys[maxi(0, to - 2)]
	var later: Array = keys[mini(keys.size() - 1, to + 1)]
	var values := PackedFloat32Array()
	for i in range(1, left.size()):
		var a := float(left[i])
		var b := float(right[i])
		var m0 := (b - float(earlier[i])) * (end - start) / (end - float(earlier[0]))
		var m1 := (float(later[i]) - a) * (end - start) / (float(later[0]) - start)
		var result := a * (2*u*u*u - 3*u*u + 1) + m0 * (u*u*u - 2*u*u + u) 			+ b * (-2*u*u*u + 3*u*u) + m1 * (u*u*u - u*u)
		values.append(clampf(result, minf(a, b), maxf(a, b)))
	return values


static func joint(root: Vector2, tip: Vector2, first: float, second: float, side: float) -> Vector2:
	var axis := tip - root
	var distance := maxf(axis.length(), .00001)
	var direction := axis / distance
	var reach := clampf(distance, absf(first - second) + .00001, first + second)
	var along := (first * first - second * second + reach * reach) / (2.0 * reach)
	var rise := sqrt(maxf(0.0, first * first - along * along))
	# Beyond authored reach, the joint straightens along the same limb axis.
	return root + direction * along * distance / reach + direction.orthogonal() * rise * side


static func pitcher_pose(release: Vector2, windup: float, follow: float = -1.0) -> Dictionary:
	var p := _sample(WINDUP if follow < 0 else FOLLOW, windup if follow < 0 else follow)
	var hand := Vector2(p[3], p[4]) + release - AUTHOR_RELEASE
	var hip := Vector2(.494 + p[0], .373 + p[1])
	var torso_turn := clampf((p[0] + .015) * 1.2, -.017, .055)
	var shoulder := hip + Vector2(.003 + torso_turn * .63, -.044 + maxf(0.0, torso_turn) * .16)
	var lead_hip := hip + Vector2(.013, 0)
	var rear_hip := hip - Vector2(.014, 0)
	var planted := smoothstep(.51, .76, windup) if follow < 0 else 1.0 - smoothstep(.63, 1.0, follow)
	var front_foot := Vector2(.523 + .032 * planted, .432 - maxf(p[2], 0.0) * .050)
	var rear_foot := Vector2(.464 + maxf(0.0, -p[2]) * .072, .417 + minf(p[2], 0.0) * .046)
	var arm_root := shoulder - Vector2(.016 - torso_turn * .34, .001)
	return {"hip": hip, "shoulder": shoulder, "hand": hand, "glove": Vector2(p[5], p[6]),
		"front_foot": front_foot, "rear_foot": rear_foot, "arm_root": arm_root,
		"elbow": joint(arm_root, hand, .046, .046, -1.0),
		"front_knee": joint(lead_hip, front_foot, .038, .042, -1.0),
		"rear_knee": joint(rear_hip, rear_foot, .034, .039, 1.0)}
static func draw_pitcher(canvas: Control, p: Dictionary) -> void:
	var hip: Vector2 = p["hip"]
	var shoulder: Vector2 = p["shoulder"]
	var hand: Vector2 = p["hand"]
	var glove: Vector2 = p["glove"]
	_shadow(canvas, Vector2(.504, .429), .065)
	_leg(canvas, hip - Vector2(.014, 0), p["rear_knee"], p["rear_foot"], .013)
	_leg(canvas, hip + Vector2(.012, 0), p["front_knee"], p["front_foot"], .016)
	_body(canvas, hip, shoulder, .039, WINE, CREAM)
	_head(canvas, PITCHER_HEAD, shoulder + Vector2(-.048, -.103), Vector2(.097, .102))
	_arm(canvas, p["arm_root"], p["elbow"], hand, .016, WINE, SKIN)
	_arm(canvas, shoulder + Vector2(.016, .005), shoulder.lerp(glove, .59) + Vector2(.018, .009), glove, .013, WINE, Color("#b97647"))
	_disc(canvas, glove, .021, Color("#a46139"))
	_stroke(canvas, glove - Vector2(.009, .008), glove + Vector2(.008, .008), .003, CREAM)


static func _body(c: Control, hip: Vector2, shoulder: Vector2, width: float, shirt: Color, stripe: Color) -> void:
	_poly(c, [shoulder - Vector2(width * .64, .008), shoulder + Vector2(width * .63, -.004),
		hip + Vector2(width * .50, .019), hip + Vector2(-width * .55, .008)], shirt)
	_stroke(c, hip - Vector2(width * .50, 0), hip + Vector2(width * .46, .010), width * .21, INK)
	_stroke(c, shoulder + Vector2(-width * .25, .014), hip - Vector2(width * .29, .027), width * .12, stripe)


static func _arm(c: Control, shoulder: Vector2, elbow: Vector2, hand: Vector2, width: float, sleeve: Color, palm: Color) -> void:
	_stroke(c, shoulder, elbow, width, sleeve)
	_stroke(c, elbow, hand, width * .66, SKIN)
	_disc(c, hand, width * .52, palm)


static func _leg(c: Control, hip: Vector2, knee: Vector2, foot: Vector2, width: float) -> void:
	_stroke(c, hip, knee, width, SHADE)
	_stroke(c, knee, foot, width * .78, PANTS)
	_stroke(c, foot - Vector2(width * .30, 0), foot + Vector2(width * .59, .001), width * .76, BOOT)
	_stroke(c, foot + Vector2(-width * .15, -.004), foot + Vector2(width * .37, -.003), width * .13, MINT)


static func _head(c: Control, art: Texture2D, origin: Vector2, scale: Vector2) -> void:
	c.draw_texture_rect(art, Rect2(origin * c.size, scale * c.size), false)


static func _stroke(c: Control, a: Vector2, b: Vector2, width: float, fill: Color) -> void:
	var pixels := c.size.x * width
	var edge := maxf(1.0, pixels * .14)
	c.draw_line(a * c.size, b * c.size, INK, pixels + edge * 2.0, true)
	for p in [a, b]:
		c.draw_circle(p * c.size, pixels * .5 + edge, INK, true, -1, true)
	c.draw_line(a * c.size, b * c.size, fill, pixels, true)
	for p in [a, b]:
		c.draw_circle(p * c.size, pixels * .5, fill, true, -1, true)


static func _disc(c: Control, p: Vector2, radius: float, fill: Color) -> void:
	c.draw_circle(p * c.size, c.size.x * radius, INK, true, -1, true)
	c.draw_circle(p * c.size, c.size.x * radius * .81, fill, true, -1, true)


static func _poly(c: Control, points: Array, fill: Color) -> void:
	var pixels := PackedVector2Array()
	for point in points:
		pixels.append(point * c.size)
	c.draw_colored_polygon(pixels, fill)
	pixels.append(pixels[0])
	c.draw_polyline(pixels, INK, maxf(1.5, c.size.x * .005), true)


static func _shadow(c: Control, p: Vector2, radius: float) -> void:
	var points := PackedVector2Array()
	for i in 18:
		points.append((p + Vector2.from_angle(TAU * i / 18.0) * Vector2(radius, radius * .20)) * c.size)
	c.draw_colored_polygon(points, Color("#10243780"))
