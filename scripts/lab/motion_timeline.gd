extends RefCounted
## Poses are absolute seconds and local positions. Grounded feet repeat coordinates between keys.

const RELEASE := .96
const CONTACT := 1.49
const DURATION := 2.60

# time, hips, yaw, lean, lead shoe, rear shoe, glove, throwing wrist
# World-facing pitcher advances along +Z.
const PITCH := [
	[0.00, Vector3(0,.55,0), -.12, .00, Vector3(.22,0,.12),Vector3(-.22,0,-.12),Vector3(.11,.95,.25),Vector3(-.08,.96,.22)],
	[.31, Vector3(-.045,.58,-.07), -.32, -.04, Vector3(.17,.38,.20),Vector3(-.22,0,-.12),Vector3(.10,1.06,.25),Vector3(-.06,1.06,.22)],
	[.54, Vector3(-.09,.57,-.08), -.66, -.08, Vector3(.12,.51,.23),Vector3(-.22,0,-.12),Vector3(.19,1.13,.27),Vector3(-.37,.90,-.16)],
	[.74, Vector3(-.05,.51,.07), -.83, -.11, Vector3(.20,.07,.52),Vector3(-.22,0,-.12),Vector3(.32,1.09,.54),Vector3(-.57,1.28,-.23)],
	[.86, Vector3(0,.49,.20), -.42, -.04, Vector3(.23,0,.64),Vector3(-.22,0,-.12),Vector3(.24,1.01,.47),Vector3(-.61,1.53,-.09)],
	[RELEASE, Vector3(0,.51,.31), .15, .24, Vector3(.23,0,.64),Vector3(-.22,0,-.12),Vector3(.16,.94,.42),Vector3(-.33,1.61,.55)],
	[1.07, Vector3(.07,.46,.44), .52, .39, Vector3(.23,0,.64),Vector3(-.20,.13,.04),Vector3(.27,.75,.39),Vector3(.22,.93,.92)],
	[1.24, Vector3(.08,.48,.48), .48, .29, Vector3(.23,0,.64),Vector3(-.16,.18,.41),Vector3(.28,.71,.54),Vector3(.32,.62,.65)],
	[1.57, Vector3(.05,.54,.50), .08, .04, Vector3(.23,0,.64),Vector3(-.17,0,.40),Vector3(.23,.83,.70),Vector3(-.16,.76,.67)],
	[2.60, Vector3(0,.55,0), -.12, .00, Vector3(.22,0,.12),Vector3(-.22,0,-.12),Vector3(.11,.95,.25),Vector3(-.08,.96,.22)]
]

# Time, hips, yaw, lean, planted shoe, stride shoe, handle grip, bat direction.
# Batter looks toward –Z from the catcher's left box for the whole clip.
const BAT := [
	[0.00, Vector3(0,.56,0), 3.62, .02,Vector3(-.23,0,.10),Vector3(.23,0,-.13),Vector3(.22,1.13,.13),Vector3(-.53,.85,.14)],
	[.79, Vector3(-.028,.55,.035), 3.65, .02,Vector3(-.23,0,.10),Vector3(.23,0,-.13),Vector3(.20,1.12,.15),Vector3(-.61,.79,.15)],
	[1.03, Vector3(-.06,.51,.055), 3.91, -.10,Vector3(-.23,0,.10),Vector3(.26,.12,-.18),Vector3(.04,1.14,.27),Vector3(-.70,.65,.22)],
	[1.23, Vector3(-.04,.52,.043), 4.03, -.08,Vector3(-.23,0,.10),Vector3(.32,0,-.26),Vector3(-.06,1.13,.30),Vector3(-.86,.40,.32)],
	[1.36, Vector3(.02,.53,-.035), 3.84, .02,Vector3(-.23,0,.10),Vector3(.32,0,-.26),Vector3(-.03,1.07,.31),Vector3(-.70,.12,.70)],
	[1.42, Vector3(.075,.545,-.07), 3.56, .09,Vector3(-.23,0,.10),Vector3(.32,0,-.26),Vector3(.07,1.01,.20),Vector3(.24,.08,.97)],
	[CONTACT, Vector3(.105,.56,-.105), 3.12, .12,Vector3(-.23,0,.10),Vector3(.32,0,-.26),Vector3(.14,.98,.04),Vector3(.97,.115,-.20)],
	[1.58, Vector3(.106,.57,-.128), 2.65, .03,Vector3(-.23,0,.10),Vector3(.32,0,-.26),Vector3(.26,1.14,-.23),Vector3(.38,.50,-.77)],
	[1.74, Vector3(.085,.564,-.12), 2.40, -.08,Vector3(-.23,0,.10),Vector3(.32,0,-.26),Vector3(.17,1.24,-.24),Vector3(-.47,.60,-.61)],
	[2.60, Vector3(0,.56,0), 3.62, .02,Vector3(-.23,0,.10),Vector3(.23,0,-.13),Vector3(.22,1.13,.13),Vector3(-.53,.85,.14)]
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
