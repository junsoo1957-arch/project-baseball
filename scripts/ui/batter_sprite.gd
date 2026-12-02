extends RefCounted

const SHEET := Vector2(512, 512)
const FOOT := Vector2(256, 448)
const BARREL := Vector2(441, 322)
const CONTACT_DELAY := .113
const HITSTOP := .045
const CONTACT_FRAME := 4
const FRAMES := [
	preload("res://assets/characters/pb017b/swing_01.png"),
	preload("res://assets/characters/pb017b/swing_02.png"),
	preload("res://assets/characters/pb017b/swing_03.png"),
	preload("res://assets/characters/pb017b/swing_04.png"),
	preload("res://assets/characters/pb017b/swing_05.png"),
	preload("res://assets/characters/pb017b/swing_06.png"),
	preload("res://assets/characters/pb017b/swing_07.png"),
	preload("res://assets/characters/pb017b/swing_08.png"),
	preload("res://assets/characters/pb017b/swing_09.png"),
]
# Opaque rear-shoe centers measured near the baseline. Normalize to frame 5.
const REAR_SHOE_X := [184.0, 195.0, 223.0, 191.0, 184.0, 184.0, 189.0, 184.0, 183.0]
const SOLE_Y := [448.0, 447.0, 447.0, 447.0, 448.0, 448.0, 448.0, 448.0, 448.0]
# Load the back foot, take the bat back, accelerate through the contact pose,
# then let the follow-through and recovery settle at a slower cadence.
const FRAME_ENDS := [.049, .083, CONTACT_DELAY, .162, .212, .279, .386, .528]


static func playback_time(elapsed: float, perfect: bool) -> float:
	if not perfect or elapsed < CONTACT_DELAY:
		return elapsed
	return maxf(CONTACT_DELAY, elapsed - HITSTOP)


static func frame_index(elapsed: float) -> int:
	if elapsed < 0.0:
		return 0
	for index in FRAME_ENDS.size():
		if elapsed < FRAME_ENDS[index]:
			return index + 1
	return 0


static func frame_shift(index: int) -> Vector2:
	# Frame 3 is authored with its rear foot considerably farther right.
	return Vector2((REAR_SHOE_X[CONTACT_FRAME] - REAR_SHOE_X[index]) * .72, FOOT.y - SOLE_Y[index])


static func sprite_rect(crossing: Vector2, contact: Vector2, scale: float, elapsed: float) -> Rect2:
	var pivot := crossing - (BARREL - FOOT) * scale
	var shift_limit := Vector2(54.0, 40.0) * scale
	var shift := (contact - crossing).clamp(-shift_limit, shift_limit)
	var lunge := 0.0
	if elapsed >= 0.0:
		lunge = smoothstep(0.0, CONTACT_DELAY, elapsed) * (1.0 - smoothstep(.162, FRAME_ENDS[-1], elapsed))
	return Rect2(pivot - FOOT * scale + frame_shift(frame_index(elapsed)) * scale + shift * lunge, SHEET * scale)


static func idle_transform(pivot: Vector2, seconds: float) -> Transform2D:
	# Small breathing lean with the heel visually planted. The bat is in the texture.
	var shear := sin(seconds * TAU / 2.25) * .012
	return Transform2D(Vector2.RIGHT, Vector2(shear, 1.0), Vector2(-shear * pivot.y, 0))
