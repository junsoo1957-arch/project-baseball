extends RefCounted

const SHEET := Vector2(512, 512)
const FOOT := Vector2(256, 448)
const BARREL := Vector2(441, 322)
const CONTACT_DELAY := .120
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
# The idle frame is held until input. Frames 2–4 receive at least one
# standard 30 FPS frame each. Contact and recovery use the supplied durations.
const FRAME_ENDS := [.038, .078, CONTACT_DELAY, .170, .235, .315, .415, .555]


static func frame_index(elapsed: float) -> int:
	if elapsed < 0.0:
		return 0
	for index in FRAME_ENDS.size():
		if elapsed < FRAME_ENDS[index]:
			return index + 1
	return 0


static func sprite_rect(crossing: Vector2, contact: Vector2, scale: float, elapsed: float) -> Rect2:
	var stance := crossing - (BARREL - FOOT) * scale
	# Preserve the sheet's ground pivot and limit lunge for an extreme pitch.
	var shift_limit := Vector2(54.0, 40.0) * scale
	var shift := (contact - crossing).clamp(-shift_limit, shift_limit)
	var lunge := 0.0
	if elapsed >= 0.0:
		lunge = smoothstep(0.0, CONTACT_DELAY, elapsed) * (1.0 - smoothstep(.170, .46, elapsed))
	return Rect2(stance - FOOT * scale + shift * lunge, SHEET * scale)
