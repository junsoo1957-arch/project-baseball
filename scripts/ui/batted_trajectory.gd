extends RefCounted

const CONFIG := "res://data/ui/batted_trajectories.json"
static var _profiles: Dictionary


static func choose(event: Dictionary) -> String:
	if event["kind"] == "foul":
		return "foul"
	match event["outcome"]:
		"home_run":
			return "home_run"
		"triple":
			return "fly"
		"double":
			return "line"
		"out":
			return "fly" if event["timing"] == "perfect" else "ground"
		_:
			return "line" if event["timing"] == "perfect" else "ground"


static func profile(id: String) -> Dictionary:
	if _profiles.is_empty():
		_profiles = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	return _profiles[id]


static func sample(origin: Vector2, field_height: float, time: float, path: Dictionary) -> Vector2:
	var angle := deg_to_rad(float(path["angle"]))
	var bearing := deg_to_rad(float(path["direction"]))
	var speed := float(path["speed"])
	var ground := Vector2(sin(bearing), -cos(bearing) * .62) * speed * cos(angle) * time
	var lift := maxf(0.0, speed * sin(angle) * time - .9 * time * time)
	return origin + field_height * (ground - Vector2(0, lift))
