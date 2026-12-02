extends RefCounted
## Presentation-only screen-space joints. A single prop spans the two grip points.

const BATTER_HEAD = preload("res://assets/characters/sd_batter_head.svg")
const PITCHER_HEAD = preload("res://assets/characters/sd_pitcher_head.svg")
const INK := Color("#101a31")
const SKIN := Color("#e9a471")
const PANTS := Color("#fff1ce")
const SHADE := Color("#aab3ad")
const BOOT := Color("#253655")
const NAVY := Color("#24577b")
const MINT := Color("#55d7b5")
const WINE := Color("#a8425b")
const CREAM := Color("#ffcc82")
const READY := [
	[0.0, 0.31, 0.81, 0.49, -2.17],
	[0.40, 0.292, 0.824, 0.54, -2.44],
	[0.78, 0.29, 0.826, 0.66, -2.54],
	[1.0, 0.319, 0.813, 0.89, -2.25]
]
# Progress, hip x/y, front stride, arm sweep, follow-through lift.
const SWING := [
	[0.0, 0.346, 0.805, 1.0, 0.0, 0.0],
	[0.16, 0.365, 0.796, 1.0, 0.35, 0.22],
	[0.35, 0.374, 0.788, 0.94, 0.72, 0.70],
	[0.55, 0.358, 0.792, 0.87, 1.0, 1.0],
	[0.76, 0.331, 0.804, 0.65, 0.84, 0.70],
	[1.0, 0.31, 0.81, 0.49, 0.0, 0.0]
]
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


static func batter_pose(preload_amount: float, swing: float, target: Vector2, contact: bool) -> Dictionary:
	var p := _sample(READY, preload_amount)
	var hip := Vector2(p[0], p[1])
	var stride := p[2]
	var grip := hip + Vector2(.056, -.169)
	var direction := Vector2.from_angle(p[3])
	var reach := .190
	if swing > -1.0:
		var launch := smoothstep(-1.0, 0.0, swing)
		var f := _sample(SWING, maxf(0.0, swing))
		var loaded_hip := hip
		var loaded_grip := grip
		var loaded_direction := direction
		hip = Vector2(f[0], f[1])
		stride = lerpf(stride, f[2], launch)
		var contact_direction := Vector2.from_angle(-.31)
		var hit_grip := target - contact_direction * reach * .83 if contact else Vector2(.397, .709)
		var finish_grip := hip + Vector2(.012, -.239 - f[4] * .038)
		var finish_direction := Vector2.from_angle(-.31 - f[3] * 2.91)
		grip = hit_grip.lerp(finish_grip, f[3])
		direction = contact_direction.slerp(finish_direction, f[3])
		var recover := smoothstep(.61, 1.0, swing)
		grip = grip.lerp(hip + Vector2(.056, -.169), recover)
		direction = direction.slerp(Vector2.from_angle(-2.17), recover)
		hip = loaded_hip.lerp(hip, launch)
		grip = loaded_grip.lerp(grip, launch)
		direction = loaded_direction.slerp(direction, launch)
	var shoulder := hip + Vector2(.018 + (stride - .5) * .044, -.155)
	var front := Vector2(.353 + .076 * stride, .965)
	var rear := Vector2(.194 + .058 * stride, .966)
	return {"hip": hip, "shoulder": shoulder, "front": front, "rear": rear,
		"grip": grip, "second_grip": grip + direction * .025,
		"knob": grip - direction * .038, "barrel": grip + direction * reach,
		"sweet_spot": grip + direction * reach * .83}


static func draw_batter(canvas: Control, p: Dictionary) -> void:
	var hip: Vector2 = p["hip"]
	var shoulder: Vector2 = p["shoulder"]
	var grip: Vector2 = p["grip"]
	var other: Vector2 = p["second_grip"]
	var front: Vector2 = p["front"]
	var rear: Vector2 = p["rear"]
	_shadow(canvas, Vector2(.315, .967), .135)
	_leg(canvas, hip - Vector2(.045, 0), hip.lerp(rear, .52) - Vector2(.027, -.008), rear, .034)
	_leg(canvas, hip + Vector2(.045, 0), hip.lerp(front, .54) + Vector2(.028, .003), front, .041)
	_arm(canvas, shoulder - Vector2(.052, .01), shoulder.lerp(other, .4) - Vector2(.054, .024), other, .032, NAVY, BOOT)
	_body(canvas, hip, shoulder, .108, NAVY, MINT)
	_head(canvas, BATTER_HEAD, shoulder + Vector2(-.098, -.202), Vector2(.23, .23))
	_arm(canvas, shoulder + Vector2(.06, 0), shoulder.lerp(grip, .54) + Vector2(.037, .037), grip, .047, NAVY, BOOT)
	# The renderer issues exactly one bat draw. Hands are painted over its grip.
	_bat(canvas, p)
	_disc(canvas, grip, .024, BOOT)
	_disc(canvas, other, .022, BOOT)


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


static func _bat(c: Control, p: Dictionary) -> void:
	var knob: Vector2 = p["knob"]
	var tip: Vector2 = p["barrel"]
	var spine := tip - knob
	var normal := spine.normalized().orthogonal()
	_poly(c, [knob - normal * .009, knob + normal * .009, tip + normal * .017, tip - normal * .017], Color("#edaa55"))
	var accent := normal * .009
	c.draw_line((knob + spine * .28 + accent) * c.size, (tip + accent) * c.size,
		Color("#ffe3a1"), maxf(1.0, c.size.x * .004), true)
	_disc(c, knob, .010, Color("#69463a"))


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
