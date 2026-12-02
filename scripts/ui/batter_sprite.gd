extends RefCounted

const Motion = preload("res://scripts/ui/motion_track.gd")


static func playback_time(elapsed: float, hitstop_ms: int) -> float:
	return maxf(0.0, elapsed - hitstop_ms / 1000.0)


static func frame_index(track: Array, contact: int, playback: float, seconds_to_plate: float) -> int:
	if playback >= 0.0:
		var index := Motion.frame_at(track, contact, track.size(), playback)
		return index if index < track.size() else 0
	var load_duration := Motion.duration(track, 1, contact)
	if seconds_to_plate > load_duration or seconds_to_plate < 0.0:
		return 0
	return mini(contact - 1, Motion.frame_at(track, 1, contact, load_duration - seconds_to_plate))


static func sprite_rect(track: Array, index: int, contact: int, crossing: Vector2, target: Vector2,
		scale: float, playback: float) -> Rect2:
	var anchor: Vector2 = track[index]["origin"]
	var impact: Dictionary = track[contact]
	var swing_offset: Vector2 = impact["socket"] - impact["origin"]
	var pivot := crossing - swing_offset * scale
	var shift := Vector2.ZERO
	if playback >= 0.0:
		var reach := target - crossing
		var recovery := Motion.duration(track, contact, track.size())
		shift = reach * (1.0 - smoothstep(float(impact["duration_ms"]) / 1000.0, recovery, playback))
	var rear: Array = track[index].get("rear_shoe", [])
	var impact_rear: Array = impact.get("rear_shoe", [])
	if rear.size() == 2 and impact_rear.size() == 2:
		shift += Vector2((impact_rear[0] - rear[0]) * .72, anchor.y - float(rear[1])) * scale
	var texture: Texture2D = track[index]["image"]
	return Rect2(pivot - anchor * scale + shift, texture.get_size() * scale)


static func idle_transform(pivot: Vector2, seconds: float) -> Transform2D:
	var shear := sin(seconds * TAU / 2.25) * .012
	return Transform2D(Vector2.RIGHT, Vector2(shear, 1.0), Vector2(-shear * pivot.y, 0))
