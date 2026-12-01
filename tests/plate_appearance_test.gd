extends SceneTree

const EngineModel = preload("res://scripts/domain/plate_appearance_engine.gd")
const TRIALS := 100000
var _failures := 0


func _initialize() -> void:
	var config: Variant = _json("res://data/config/plate_appearance_config.json")
	var schema: Variant = _json("res://data/config/player_schema.json")
	var engine := EngineModel.new()
	if not engine.configure(config, schema):
		printerr(engine.last_error)
		quit(1)
		return

	var batter := {"contact": 50, "power": 50, "discipline": 50}
	var pitcher := {"velocity": 50, "control": 50, "stamina": 50}
	var low := batter.duplicate()
	var high := batter.duplicate()

	low["contact"] = 1
	high["contact"] = 100
	var low_contact := engine.probabilities(low, pitcher, 0, 0)
	var high_contact := engine.probabilities(high, pitcher, 0, 0)
	_check(_hits(high_contact) > _hits(low_contact) and high_contact["strikeout"] < low_contact["strikeout"],
		"Contact did not raise hits and lower strikeouts.")

	low = batter.duplicate()
	high = batter.duplicate()
	low["power"] = 1
	high["power"] = 100
	var low_power := engine.probabilities(low, pitcher, 0, 0)
	var high_power := engine.probabilities(high, pitcher, 0, 0)
	_check(_extra_base_hits(high_power) > _extra_base_hits(low_power)
		and high_power["home_run"] > low_power["home_run"], "Power did not raise extra-base hits.")
	low = pitcher.duplicate()
	high = pitcher.duplicate()
	low["control"] = 1
	high["control"] = 100
	var low_control := engine.probabilities(batter, low, 0, 0)
	var high_control := engine.probabilities(batter, high, 0, 0)
	_check(high_control["walk"] < low_control["walk"] and _hits(high_control) < _hits(low_control),
		"Pitcher control did not lower walks and hits.")

	var distribution := engine.probabilities(batter, pitcher, 0, 0)
	_check(distribution != engine.probabilities(batter, pitcher, 2, 3), "Outs and runners had no effect.")
	_check(distribution != engine.probabilities(batter, pitcher, 0, 0, 1.0), "Fatigue had no effect.")
	batter["grade"] = "A"
	_check(distribution == engine.probabilities(batter, pitcher, 0, 0), "Grade changed the distribution.")

	for batter_edge in [1, 100]:
		for pitcher_edge in [1, 100]:
			for outs in [0, 2]:
				for runners in [0, 3]:
					var extreme_batter := {"contact": batter_edge, "power": 101 - batter_edge,
						"discipline": batter_edge}
					var extreme_pitcher := {"velocity": pitcher_edge, "control": 101 - pitcher_edge,
						"stamina": pitcher_edge}
					_check(_normalized(engine.probabilities(extreme_batter, extreme_pitcher, outs, runners, 1.0)),
						"Extreme ability configuration produced an invalid distribution.")

	var rng := RandomNumberGenerator.new()
	var replay := RandomNumberGenerator.new()
	rng.seed = 6006
	replay.seed = 6006
	for index in 1000:
		_check(engine.sample(distribution, rng) == engine.sample(distribution, replay),
			"Same seed did not reproduce the outcome.")

	var counts: Dictionary = {}
	for outcome in EngineModel.OUTCOMES:
		counts[outcome] = 0
	rng.seed = 6006
	for index in TRIALS:
		var outcome := engine.sample(distribution, rng)
		if not counts.has(outcome):
			_check(false, "Sampling returned an unknown outcome.")
			break
		counts[outcome] += 1
	print("Plate appearance sample · %d trials · seed 6006" % TRIALS)
	for outcome in EngineModel.OUTCOMES:
		var expected: float = distribution[outcome]
		var observed: float = counts[outcome] / float(TRIALS)
		var tolerance := 6.0 * sqrt(expected * (1.0 - expected) / TRIALS) + 1.0 / TRIALS
		_check(absf(observed - expected) <= tolerance, "Distribution drift: " + outcome)
		print("%s: %d / %.3f%% (expected %.3f%%)" % [outcome, counts[outcome], observed * 100, expected * 100])

	for invalid in [0, 101, 50.25, "50", true, INF, NAN]:
		var invalid_batter := batter.duplicate()
		invalid_batter["contact"] = invalid
		_check(engine.probabilities(invalid_batter, pitcher, 0, 0).is_empty(), "Invalid ability accepted.")
	_check(engine.probabilities(batter, {}, 0, 0).is_empty()
		and engine.probabilities(batter, pitcher, 3, 0).is_empty()
		and engine.probabilities(batter, pitcher, 0, 4).is_empty()
		and engine.probabilities(batter, pitcher, 0, 0, NAN).is_empty(), "Bad context or pitcher accepted.")
	_check(engine.sample({"out": 1.0}, rng).is_empty(), "Malformed distribution was accepted.")

	var bad_config: Dictionary = config.duplicate(true)
	bad_config["base_probabilities"]["out"] = -0.1
	_check(not engine.configure(bad_config, schema), "Negative base probability was accepted.")
	bad_config["base_probabilities"]["out"] = 0.4
	_check(not engine.configure(bad_config, schema), "Invalid probability sum was accepted.")
	bad_config = config.duplicate(true)
	bad_config["weights"]["out"]["contact"] = INF
	_check(not engine.configure(bad_config, schema), "Nonfinite adjustment was accepted.")
	bad_config["weights"]["out"]["contact"] = 5.0
	_check(not engine.configure(bad_config, schema), "Excessive adjustment was accepted.")
	bad_config["weights"]["out"].erase("contact")
	bad_config["weights"]["out"]["unknown"] = 1.0
	_check(not engine.configure(bad_config, schema), "Unknown feature was accepted.")
	_check(not engine.configure(config, {"skill_min": 100, "skill_max": 1}), "Reversed skill bounds accepted.")
	_check(distribution == engine.probabilities(batter, pitcher, 0, 0), "Invalid settings replaced the active profile.")

	if _failures == 0:
		print("Probability normalization, ability effects, reproducibility and distribution passed.")
	quit(1 if _failures > 0 else 0)


func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _normalized(distribution: Dictionary) -> bool:
	if distribution.size() != EngineModel.OUTCOMES.size():
		return false
	var total := 0.0
	for outcome in EngineModel.OUTCOMES:
		var value: float = distribution[outcome]
		if not is_finite(value) or value < 0.0 or value > 1.0:
			return false
		total += value
	return absf(total - 1.0) < 0.000000001


func _hits(distribution: Dictionary) -> float:
	return distribution["single"] + _extra_base_hits(distribution)


func _extra_base_hits(distribution: Dictionary) -> float:
	return distribution["double"] + distribution["triple"] + distribution["home_run"]


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
