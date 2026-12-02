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
# Progress, hip dx/dy, lifted knee, hand x/y, glove x/y.
const WINDUP := [
	[0.0, 0.0, 0.0, 0.0, .491, .365, .470, .359],
	[.20, -.008, -.005, .30, .476, .347, .473, .346],
	[.42, -.015, -.013, 1.0, .480, .347, .478, .345],
	[.61, -.011, -.009, .75, .431, .341, .517, .337],
	[.76, .002, -.005, .39, .438, .284, .526, .354],
	[.90, .019, .002, .12, .477, .255, .505, .370],
	[1.0, .032, .012, 0.0, .530, .280, .490, .374]
]
const FOLLOW := [
	[0.0, .032, .012, 0.0, .530, .280, .490, .374],
	[.23, .043, .021, -.35, .570, .323, .486, .380],
	[.46, .037, .020, -.50, .552, .374, .497, .380],
	[.73, .020, .012, -.22, .510, .385, .484, .366],
	[1.0, 0.0, 0.0, 0.0, .491, .365, .470, .359]
]


static func _sample(keys: Array, time: float) -> PackedFloat32Array:
	var to := 1
	while to < keys.size() - 1 and time > float(keys[to][0]):
		to += 1
	var left: Array = keys[to - 1]
	var right: Array = keys[to]
	var blend := smoothstep(float(left[0]), float(right[0]), time)
	var values := PackedFloat32Array()
	for index in range(1, left.size()):
		values.append(lerpf(float(left[index]), float(right[index]), blend))
	return values


static func pitcher_pose(release: Vector2, windup: float, follow: float = -1.0) -> Dictionary:
	var p := _sample(WINDUP if follow < 0 else FOLLOW, windup if follow < 0 else follow)
	# Release key is authored against the same anchor that starts the pitch.
	var hand := Vector2(p[3], p[4]) + release - Vector2(0.530, 0.280)
	var hip := Vector2(.494 + p[0], .373 + p[1])
	var shoulder := hip + Vector2(.006 + p[0] * .35, -.039)
	var front_foot := Vector2(.524 + p[0] * .84, .432 - maxf(p[2], 0.0) * .045)
	var rear_foot := Vector2(.464 - p[0] * .25, .416 + minf(p[2], 0.0) * .029)
	return {"hip": hip, "shoulder": shoulder, "hand": hand, "glove": Vector2(p[5], p[6]),
		"front_foot": front_foot, "rear_foot": rear_foot,
		"front_knee": hip.lerp(front_foot, .48) + Vector2(.015, -maxf(p[2], 0.0) * .029),
		"rear_knee": hip.lerp(rear_foot, .47) + Vector2(-.009, -.008)}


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
	var hand_offset := hand - shoulder
	var elbow := shoulder.lerp(hand, .52) + Vector2(-.014, .008 if hand_offset.y < 0 else -.008)
	_arm(canvas, shoulder - Vector2(.017, .001), elbow, hand, .016, WINE, SKIN)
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
