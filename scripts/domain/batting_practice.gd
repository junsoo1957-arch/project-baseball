extends RefCounted

const CONFIG := "res://data/config/batting_config.json"
const APPEARANCE = preload("res://scripts/domain/plate_appearance_engine.gd")
const PITCH_TYPES := ["fastball", "curveball", "slider", "changeup"]
const DIFFICULTIES := ["relaxed", "standard", "challenge"]
const TIME_EPSILON := 0.000001
enum Phase { READY, PREPARING, FLIGHT, RESOLVED, COMPLETE, CANCELLED }

var phase := Phase.READY
var paused := false
var balls := 0
var strikes := 0
var pitch: Dictionary = {}
var last: Dictionary = {}
var _settings: Dictionary = {}
var _batter: Dictionary
var _pitcher: Dictionary
var _context: Dictionary = {}
var _rng: RandomNumberGenerator
var _contact_delta := 0.0
var _extra_delta := 0.0
var _difficulty: String
var _selection: String
var _outcome := ""
var _pitches := 0
var _timing: Dictionary = {}


func begin(config: Variant, request: Dictionary) -> bool:
	if phase != Phase.READY or _rng != null or not valid_config(config):
		return false
	var batter: Variant = request.get("batter_skills")
	var pitcher: Variant = request.get("pitcher_skills")
	var selection: Variant = request.get("pitch_type", "random")
	var difficulty: Variant = request.get("difficulty", "standard")
	var rng: Variant = request.get("rng")
	var direct_tactic: Variant = request.get("direct_tactic", {"contact_delta": 0.0, "extra_delta": 0.0})
	var seed_value: Variant = request.get("seed", 0)
	if not _valid_skills(batter, ["contact", "power", "discipline"]) \
			or not _valid_skills(pitcher, ["velocity", "control", "stamina"]) \
			or (selection != "random" and selection not in PITCH_TYPES) or difficulty not in DIFFICULTIES \
			or (rng != null and rng is not RandomNumberGenerator) \
			or (rng == null and request.has("seed") and seed_value is not int) \
			or request.get("match_state", {}) is not Dictionary \
			or request.get("tactic", "balanced") is not String \
			or request.get("card_id", "") is not String \
			or direct_tactic is not Dictionary \
			or not _number(direct_tactic.get("contact_delta"), -0.15, 0.15) \
			or not _number(direct_tactic.get("extra_delta"), -0.15, 0.15):
		return false
	_contact_delta = float(direct_tactic["contact_delta"])
	_extra_delta = float(direct_tactic["extra_delta"])
	_settings = config["test_defaults"].duplicate(true)
	_batter = batter.duplicate()
	_pitcher = pitcher.duplicate()
	_context = {"card_id": request.get("card_id", ""),
		"match_state": request.get("match_state", {}).duplicate(true),
		"tactic": request.get("tactic", "balanced")}
	_selection = selection
	_difficulty = difficulty
	_rng = rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		if request.has("seed"):
			_rng.seed = seed_value
		else:
			_rng.randomize()
	return true


func apply_signature_skills(skills: Dictionary) -> bool:
	if phase not in [Phase.PREPARING, Phase.FLIGHT] or paused or not _valid_skills(skills, ["contact", "power", "discipline"]):
		return false
	_batter = skills.duplicate()
	return true


func next_pitch() -> bool:
	if _rng == null or paused or phase not in [Phase.READY, Phase.RESOLVED]:
		return false
	var type: String = _selection if _selection != "random" else PITCH_TYPES[_rng.randi_range(0, PITCH_TYPES.size() - 1)]
	var profile: Dictionary = _settings["pitches"][type]
	var control := _skill(_pitcher, "control") - 0.5
	var model: Dictionary = _settings["speed_model"]
	var range_kmh: Array = model["kmh"]
	var band: Array = profile["kmh"]
	var speed := roundi(lerpf(band[0], band[1], _skill(_pitcher, "velocity")) +
		float(model["difficulty_delta_kmh"][_difficulty]))
	speed = clampi(speed, int(range_kmh[0]), int(range_kmh[1]))
	var accuracy: float = 1.0 - control * float(_settings["control_factor"])
	var spread := _vector(profile["spread"]) * accuracy
	pitch = {
		"type": type,
		"flight": flight_seconds(model, speed), "speed_kmh": speed,
		"break": _vector(profile["break"]),
		"target": _vector(profile["target"]) + spread * Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1))
	}
	last = {}
	phase = Phase.PREPARING
	return true


func preparation() -> float:
	return float(_settings["preparation"])


func zone_half() -> Vector2:
	return _vector(_settings["zone_half"])


func strike_hint() -> bool:
	return _difficulty == "relaxed" and float(_batter["discipline"]) >= float(_settings["discipline_cue_min"])


func advance(elapsed: float) -> void:
	if paused or not is_finite(elapsed):
		return
	if phase == Phase.PREPARING and elapsed >= preparation():
		phase = Phase.FLIGHT
		_pitches += 1
	if phase == Phase.FLIGHT and elapsed > preparation() + float(pitch["flight"]) + windows()[2] + TIME_EPSILON:
		_resolve("called_strike" if in_zone(pitch["target"]) else "ball")


func swing(elapsed: float) -> bool:
	advance(elapsed)
	if paused or phase != Phase.FLIGHT or not is_finite(elapsed) or elapsed < preparation():
		return false
	var flight_time := elapsed - preparation()
	var timing := timing_at(flight_time)
	_timing[timing] = int(_timing.get(timing, 0)) + 1
	var point: Vector2 = sample(flight_time)["offset"]
	var reach := _vector(_settings["bat_reach"])
	var distance := maxf(absf(point.x) / reach.x, absf(point.y) / reach.y)
	var relative := absf(flight_time - float(pitch["flight"]))
	var window := windows()
	var weak: bool = relative > window[1] + TIME_EPSILON
	var contact_chance := float(_settings["contact_base"]) + _contact_delta \
		+ (_skill(_batter, "contact") - 0.5) * float(_settings["contact_skill_weight"]) \
		- distance * float(_settings["spatial_penalty"]) - (float(_settings["weak_contact_penalty"]) if weak else 0.0)
	if relative > window[2] + TIME_EPSILON or distance > 1.0 or _rng.randf() >= clampf(contact_chance, 0.0, 1.0):
		_resolve("swinging_strike", timing)
	elif weak or _rng.randf() < float(_settings["foul_base"]):
		_resolve("foul", timing)
	else:
		_resolve("ball_in_play", timing, _batted_ball(timing, distance))
	last["contact_at"] = point
	last["flight_time"] = flight_time
	return true


func windows() -> Array[float]:
	var window_scale: float = _settings["difficulty_window_scale"][_difficulty]
	var factor: float = window_scale * (1.0 + (_skill(_batter, "contact") - 0.5) * float(_settings["contact_window_bonus"]))
	var bounds: Array = _settings["timing_ms"]
	return [float(bounds[0]) / 1000.0, float(bounds[1]) / 1000.0 * factor, float(bounds[2]) / 1000.0 * factor]


func timing_at(flight_time: float) -> String:
	var error := flight_time - float(pitch["flight"])
	var bounds := windows()
	if absf(error) <= bounds[0] + TIME_EPSILON:
		return "perfect"
	if absf(error) <= bounds[1] + TIME_EPSILON:
		return "early" if error < 0 else "late"
	return "too_early" if error < 0 else "too_late"


func sample(flight_time: float) -> Dictionary:
	var depth := clampf(flight_time / float(pitch["flight"]), 0.0, 1.0)
	var offset: Vector2 = pitch["target"] * depth + pitch["break"] * depth * (1.0 - depth) * 3.0
	return {"depth": depth, "offset": offset}


static func flight_seconds(model: Dictionary, speed_kmh: int) -> float:
	var kmh: Array = model["kmh"]
	var seconds: Array = model["flight_seconds"]
	return lerpf(seconds[0], seconds[1], clampf(inverse_lerp(kmh[0], kmh[1], speed_kmh), 0.0, 1.0))


func in_zone(point: Vector2) -> bool:
	var half := zone_half()
	return absf(point.x) <= half.x and absf(point.y) <= half.y


func set_paused(value: bool) -> void:
	paused = value


func cancel() -> void:
	if phase != Phase.COMPLETE:
		phase = Phase.CANCELLED


# Read-only handoff. Match state and tactic are captured for the caller.
func result() -> Dictionary:
	return {"outcome": _outcome, "completed": phase == Phase.COMPLETE,
		"cancelled": phase == Phase.CANCELLED, "timing": _timing.duplicate(), "pitch_count": _pitches}


func context() -> Dictionary:
	return _context.duplicate(true)


func _resolve(kind: String, timing: String = "", outcome: String = "") -> void:
	match kind:
		"ball":
			balls += 1
			if balls == 4:
				outcome = "walk"
		"called_strike", "swinging_strike":
			strikes += 1
			if strikes == 3:
				outcome = "strikeout"
		"foul":
			strikes = mini(strikes + 1, 2)
	assert(outcome.is_empty() or outcome in APPEARANCE.OUTCOMES)
	last = {"kind": kind, "timing": timing, "outcome": outcome}
	_outcome = outcome
	phase = Phase.RESOLVED if outcome.is_empty() else Phase.COMPLETE


func _batted_ball(timing: String, distance: float) -> String:
	var power := _skill(_batter, "power")
	var timing_quality := 1.0 if timing == "perfect" else float(_settings["good_timing_quality"])
	var quality := timing_quality * (1.0 - distance * float(_settings["off_center_quality_loss"]))
	var hit := float(_settings["hit_base"]) + power * float(_settings["hit_power_weight"]) \
		+ quality * float(_settings["timing_hit_bonus"])
	if _rng.randf() >= clampf(hit, 0.0, 1.0):
		return "out"
	var extra := float(_settings["extra_base"]) + _extra_delta + (power - 0.5) * float(_settings["power_weight"]) \
		+ quality * float(_settings["timing_extra_bonus"])
	if _rng.randf() >= clampf(extra, 0.0, 1.0):
		return "single"
	var roll := _rng.randf()
	var home_run := float(_settings["home_run_share"]) * (float(_settings["home_run_power_floor"]) + power) \
		* lerpf(float(_settings["home_run_quality_floor"]), 1.0, quality)
	if roll < minf(home_run, 1.0 - float(_settings["triple_share"])):
		return "home_run"
	return "triple" if roll > 1.0 - float(_settings["triple_share"]) else "double"


static func valid_config(config: Variant) -> bool:
	if config is not Dictionary or config.get("schema_version") != 1 or config.get("test_defaults") is not Dictionary:
		return false
	var cfg: Dictionary = config["test_defaults"]
	if not _number(cfg.get("preparation"), 0.1, 3.0) or not _number(cfg.get("discipline_cue_min"), 1, 100):
		return false
	for key in ["contact_window_bonus", "contact_skill_weight", "contact_base", "spatial_penalty",
			"weak_contact_penalty", "control_factor", "foul_base", "power_weight",
			"hit_base", "hit_power_weight", "timing_hit_bonus", "good_timing_quality",
			"off_center_quality_loss", "extra_base", "timing_extra_bonus", "home_run_share",
			"home_run_power_floor", "home_run_quality_floor", "triple_share"]:
		if not _number(cfg.get(key), 0.0, 1.0):
			return false
	var timing: Variant = cfg.get("timing_ms")
	if timing is not Array or timing.size() != 3:
		return false
	for value in timing:
		if not _number(value, 10, 300):
			return false
	if timing[0] >= timing[1] or timing[1] >= timing[2]:
		return false
	if not _pair(cfg.get("zone_half"), 0.1, 2.0) or not _pair(cfg.get("bat_reach"), 0.1, 2.0):
		return false
	if cfg.get("difficulty_window_scale") is not Dictionary or cfg.get("pitches") is not Dictionary:
		return false
	var model: Variant = cfg.get("speed_model")
	if model is not Dictionary or not _pair(model.get("kmh"), 80, 200) \
			or not _pair(model.get("flight_seconds"), .30, 1.0) or model.get("difficulty_delta_kmh") is not Dictionary:
		return false
	if model["kmh"][0] >= model["kmh"][1] or model["flight_seconds"][0] <= model["flight_seconds"][1]:
		return false
	for key in DIFFICULTIES:
		if not _number(model["difficulty_delta_kmh"].get(key), -20, 20):
			return false
		var value: Variant = cfg["difficulty_window_scale"].get(key)
		if not _number(value, 0.5, 1.5):
			return false
		var min_factor: float = float(value) * (1.0 - 0.5 * float(cfg["contact_window_bonus"]))
		if float(timing[1]) * min_factor <= float(timing[0]):
			return false
	for key in PITCH_TYPES:
		var value: Variant = cfg["pitches"].get(key)
		if value is not Dictionary or not _pair(value.get("kmh"), model["kmh"][0], model["kmh"][1]) \
				or value["kmh"][0] > value["kmh"][1] or not _pair(value.get("break"), -2.0, 2.0) \
				or not _pair(value.get("target"), -1.5, 1.5) or not _pair(value.get("spread"), 0.0, 2.0):
			return false
	return true


static func _valid_skills(skills: Variant, keys: Array) -> bool:
	if skills is not Dictionary:
		return false
	for key in keys:
		if not _number(skills.get(key), 1, 100):
			return false
	return true


static func _number(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= minimum and value <= maximum


static func _pair(value: Variant, minimum: float, maximum: float) -> bool:
	return value is Array and value.size() == 2 and _number(value[0], minimum, maximum) and _number(value[1], minimum, maximum)


static func _vector(value: Array) -> Vector2:
	return Vector2(float(value[0]), float(value[1]))


static func _skill(skills: Dictionary, key: String) -> float:
	return (float(skills[key]) - 1.0) / 99.0
