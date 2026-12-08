extends RefCounted
## Poses are absolute seconds and local positions. Grounded feet repeat coordinates between keys.

const RELEASE := .96
const CONTACT := 1.49
const DURATION := 2.60

# time, hips, shoulder yaw, lean, lead shoe, rear shoe, glove, throwing wrist, hip yaw
# World-facing pitcher advances along +Z. Negative yaw closes the glove side toward the plate.
# PB-ANIM-001: set -> rocker -> balanced leg lift -> drift and hand break -> long stride with the hips opening
# ahead of the shoulders -> arm cocked -> release in front of the body -> deceleration -> rear leg comes through
# -> fielding position -> steps back to the set, which is held from SET_RETURN.
const SET_RETURN := 1.92
const HAND_BREAK := .46
const PITCH := [
	[0.00, Vector3(0,.55,0), -.12, .00, Vector3(.22,0,.12),Vector3(-.22,0,-.12),Vector3(.11,.95,.25),Vector3(-.08,.96,.22), -.12],
	[.16, Vector3(.02,.55,-.035), -.30, -.02, Vector3(.20,.10,.06),Vector3(-.22,0,-.12),Vector3(.07,1.00,.21),Vector3(-.05,1.00,.19), -.36],
	[.38, Vector3(-.03,.60,-.06), -1.08, -.10, Vector3(.07,.52,.10),Vector3(-.22,0,-.12),Vector3(.03,1.06,.16),Vector3(-.07,1.05,.12), -1.02],
	[HAND_BREAK, Vector3(-.03,.60,-.03), -1.10, -.10, Vector3(.08,.50,.15),Vector3(-.22,0,-.12),Vector3(.08,1.06,.20),Vector3(-.13,1.00,.06), -1.02],
	[.60, Vector3(-.01,.55,.10), -1.02, -.08, Vector3(.15,.28,.40),Vector3(-.22,0,-.12),Vector3(.24,1.06,.40),Vector3(-.40,.86,-.20), -.80],
	[.74, Vector3(.02,.47,.30), -.84, -.03, Vector3(.24,0,.76),Vector3(-.22,0,-.12),Vector3(.30,1.10,.64),Vector3(-.58,1.14,-.30), -.20],
	[.85, Vector3(.03,.47,.38), -.34, .10, Vector3(.24,0,.76),Vector3(-.21,.01,-.10),Vector3(.30,.98,.56),Vector3(-.52,1.30,-.20), .22],
	[RELEASE, Vector3(.04,.48,.45), .30, .36, Vector3(.24,0,.76),Vector3(-.20,.03,-.07),Vector3(.22,.88,.42),Vector3(-.28,1.40,.82), .48],
	[1.06, Vector3(.08,.44,.53), .62, .50, Vector3(.24,0,.76),Vector3(-.18,.16,.10),Vector3(.26,.80,.36),Vector3(.22,.82,.88), .62],
	[1.22, Vector3(.07,.46,.57), .56, .34, Vector3(.24,0,.76),Vector3(-.14,.12,.46),Vector3(.30,.74,.48),Vector3(.30,.62,.64), .50],
	[1.42, Vector3(.04,.51,.58), .10, .14, Vector3(.24,0,.76),Vector3(-.21,0,.52),Vector3(.20,.92,.80),Vector3(-.14,.90,.76), .06],
	[1.62, Vector3(.02,.53,.42), -.02, .06, Vector3(.24,0,.76),Vector3(-.22,.10,.18),Vector3(.16,.94,.58),Vector3(-.10,.94,.54), -.04],
	[1.78, Vector3(0,.55,.12), -.08, .02, Vector3(.22,.10,.34),Vector3(-.22,0,-.12),Vector3(.12,.95,.34),Vector3(-.08,.96,.30), -.10],
	[SET_RETURN, Vector3(0,.55,0), -.12, .00, Vector3(.22,0,.12),Vector3(-.22,0,-.12),Vector3(.11,.95,.25),Vector3(-.08,.96,.22), -.12],
	[2.60, Vector3(0,.55,0), -.12, .00, Vector3(.22,0,.12),Vector3(-.22,0,-.12),Vector3(.11,.95,.25),Vector3(-.08,.96,.22), -.12]
]

# Time, hips, yaw, lean, planted shoe, stride shoe, handle grip, bat direction.
# Batter looks toward –Z from the catcher's left box for the whole clip.
const BAT := [
	[0.00, Vector3(0,.56,0), 3.62, .02,Vector3(-.23,0,.10),Vector3(.23,0,-.13),Vector3(.28,1.13,.42),Vector3(-.53,.85,.14)],
	[.79, Vector3(-.028,.55,.035), 3.65, .02,Vector3(-.23,0,.10),Vector3(.23,0,-.13),Vector3(.27,1.12,.43),Vector3(-.61,.79,.15)],
	[1.03, Vector3(-.06,.51,.055), 3.91, -.10,Vector3(-.23,0,.10),Vector3(.26,.12,-.18),Vector3(.15,1.14,.49),Vector3(-.70,.65,.22)],
	[1.23, Vector3(-.04,.52,.043), 4.03, -.08,Vector3(-.23,0,.10),Vector3(.32,0,-.26),Vector3(.10,1.13,.51),Vector3(-.86,.40,.32)],
	[1.36, Vector3(.02,.53,-.035), 3.84, .02,Vector3(-.23,0,.10),Vector3(.32,0,-.26),Vector3(.17,1.07,.47),Vector3(-.70,.12,.70)],
	[1.42, Vector3(.075,.545,-.07), 3.56, .09,Vector3(-.23,0,.10),Vector3(.32,0,-.26),Vector3(.32,1.01,.37),Vector3(.24,.08,.97)],
	[CONTACT, Vector3(.105,.56,-.105), 3.12, .12,Vector3(-.23,0,.10),Vector3(.32,0,-.26),Vector3(.46,.98,.07),Vector3(.97,.115,-.20)],
	[1.58, Vector3(.106,.57,-.128), 2.65, .03,Vector3(-.23,0,.10),Vector3(.32,0,-.26),Vector3(.42,1.14,-.28),Vector3(.38,.50,-.77)],
	[1.74, Vector3(.085,.564,-.12), 2.40, -.08,Vector3(-.23,0,.10),Vector3(.32,0,-.26),Vector3(.26,1.24,-.37),Vector3(-.47,.60,-.61)],
	[2.60, Vector3(0,.56,0), 3.62, .02,Vector3(-.23,0,.10),Vector3(.23,0,-.13),Vector3(.28,1.13,.42),Vector3(-.53,.85,.14)]
]


static func pose_at(keys: Array, time: float) -> Array:
	if time <= float(keys.front()[0]):
		return keys.front().slice(1)
	if time >= float(keys.back()[0]):
		return keys.back().slice(1)
	var index := 0
	while index < keys.size() - 2 and time > float(keys[index + 1][0]):
		index += 1
	var left: Array = keys[index]
	var right: Array = keys[index + 1]
	var before: Array = keys[maxi(0, index - 1)]
	var after: Array = keys[mini(keys.size() - 1, index + 2)]
	var duration := float(right[0]) - float(left[0])
	var u := clampf((time - float(left[0])) / duration, 0.0, 1.0)
	var pose: Array = []
	for field in range(1, left.size()):
		if left[field] is Vector3:
			var a: Vector3 = left[field]
			var b: Vector3 = right[field]
			var v: Vector3 = a.cubic_interpolate_in_time(b, before[field], after[field],
				u, duration, float(before[0]) - float(left[0]), float(after[0]) - float(left[0]))
			pose.append(v.clamp(a.min(b), a.max(b)))
		else:
			pose.append(lerpf(left[field], right[field], smoothstep(0, 1, u)))
	return pose
