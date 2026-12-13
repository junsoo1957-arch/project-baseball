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
	return motion(origin, field_height, time, path)["ball"]


## A projected ground track plus air height. They share their origin with the
## decided contact, and their landing time controls both the bounce and drag.
static func motion(origin: Vector2, field_height: float, time: float, path: Dictionary) -> Dictionary:
	var t := maxf(0.0, time)
	var angle := deg_to_rad(float(path["angle"]))
	var bearing := deg_to_rad(float(path["direction"]))
	var speed := float(path["speed"])
	var gravity := float(path["gravity"])
	var initial_height := float(path["height"])
	var vertical := speed * sin(angle)
	var landing := (vertical + sqrt(vertical * vertical + 2.0 * gravity * initial_height)) / gravity
	var horizontal := speed * cos(angle)
	var after_landing := maxf(0.0, t - landing)
	var travel := horizontal * (minf(t, landing) + 0.56 * after_landing /
		(1.0 + float(path["roll_drag"]) * after_landing))
	var elevation := initial_height + vertical * t - 0.5 * gravity * t * t
	if after_landing > 0.0:
		elevation = _bounce(after_landing, gravity * landing - vertical, gravity, float(path["rebound"]))
	var direction := Vector2(sin(bearing), -cos(bearing) * .55)
	var ground := origin + field_height * (direction * travel + Vector2(0, initial_height))
	return {"ball": origin if t == 0.0 else ground - Vector2(0, field_height * maxf(0.0, elevation)),
		"shadow": ground, "height": maxf(0.0, elevation), "landed": after_landing > 0.0, "landing_age": after_landing}


static func _bounce(elapsed: float, touchdown_speed: float, gravity: float, rebound: float) -> float:
	var t := elapsed
	var velocity := touchdown_speed * rebound
	for _bounce_index in 2:
		var duration := 2.0 * velocity / gravity
		if t < duration:
			return velocity * t - 0.5 * gravity * t * t
		t -= duration
		velocity *= rebound
	return 0.0
