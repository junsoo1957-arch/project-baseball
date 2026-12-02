extends RefCounted

const CONFIG := "res://data/ui/motion_tracks.json"
static var _config: Dictionary
static var _tracks: Dictionary


static func get_track(role: String) -> Array:
	if _config.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
		if data is not Dictionary or data.get("schema_version") != 1:
			return []
		_config = data
	if not _tracks.has(role):
		_tracks[role] = validate_track(_config.get(role, []), "contact" if role == "batter" else "release")
	return _tracks[role]


static func validate_track(raw: Variant, event: String) -> Array:
	if raw is not Array or raw.is_empty():
		return []
	var frames: Array = []
	var events := 0
	for candidate in raw:
		if candidate is not Dictionary:
			return []
		var path: Variant = candidate.get("texture")
		var duration: Variant = candidate.get("duration_ms")
		if path is not String or not path.begins_with("res://assets/") or not ResourceLoader.exists(path, "Texture2D") 				or (duration is not float and duration is not int) or not is_finite(duration) or duration < 1 or duration > 2000:
			return []
		var image := load(path) as Texture2D
		if image == null:
			return []
		var anchor := _point(candidate.get("ground_anchor"), image.get_size())
		if not anchor.is_finite():
			return []
		for field in ["rear_shoe", "left_foot", "right_foot", "bat_contact", "pitch_hand"]:
			if candidate.has(field) and not _point(candidate[field], image.get_size()).is_finite():
				return []
		var frame: Dictionary = candidate.duplicate()
		frame["image"] = image
		frame["origin"] = anchor
		if candidate.get("event") == event:
			var socket := _point(candidate.get("bat_contact" if event == "contact" else "pitch_hand"), image.get_size())
			if not socket.is_finite():
				return []
			frame["socket"] = socket
			events += 1
		frames.append(frame)
	return frames if events == 1 else []


static func event_index(frames: Array, event: String) -> int:
	for index in frames.size():
		if frames[index].get("event") == event:
			return index
	return -1


static func frame_at(frames: Array, start: int, end: int, elapsed: float) -> int:
	for index in range(start, end):
		elapsed -= float(frames[index]["duration_ms"]) / 1000.0
		if elapsed < 0.0:
			return index
	return end


static func duration(frames: Array, start: int, end: int) -> float:
	var total := 0.0
	for index in range(start, end):
		total += float(frames[index]["duration_ms"]) / 1000.0
	return total


static func _point(raw: Variant, bounds: Vector2) -> Vector2:
	if raw is not Array or raw.size() != 2:
		return Vector2.INF
	for value in raw:
		if (value is not int and value is not float) or not is_finite(value):
			return Vector2.INF
	var point := Vector2(raw[0], raw[1])
	return point if Rect2(Vector2.ZERO, bounds).has_point(point) else Vector2.INF
