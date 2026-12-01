extends RefCounted
## Produces a distribution and draws a result without changing a match.

const OUTCOMES: Array[String] = ["strikeout", "walk", "out", "single", "double", "triple", "home_run"]
const BATTER_SKILLS: Array[String] = ["contact", "power", "discipline"]
const PITCHER_SKILLS: Array[String] = ["velocity", "control", "stamina"]
const FEATURES: Array[String] = ["contact", "power", "discipline", "velocity", "control", "outs", "runners", "fatigue"]
const SUM_TOLERANCE := 0.000001
const MAX_WEIGHT := 4.0

var last_error := ""
var _minimum := 0.0
var _maximum := 0.0
var _base: Dictionary = {}
var _weights: Dictionary = {}


func configure(settings: Variant, player_schema: Variant) -> bool:
	last_error = ""
	if settings is not Dictionary or not _finite_number(settings.get("schema_version")) \
			or settings["schema_version"] != 1:
		return _fail("Invalid probability configuration version.")
	if player_schema is not Dictionary:
		return _fail("Invalid player skill bounds.")
	var minimum: Variant = player_schema.get("skill_min")
	var maximum: Variant = player_schema.get("skill_max")
	if not _finite_number(minimum) or not _finite_number(maximum) or minimum < 0 \
			or maximum <= minimum or maximum > 1000000 \
			or minimum != floor(minimum) or maximum != floor(maximum):
		return _fail("Invalid player skill bounds.")

	var base: Variant = settings.get("base_probabilities")
	var weights: Variant = settings.get("weights")
	if not _valid_distribution(base):
		return _fail("Base probabilities must contain all outcomes and sum to 1.")
	if weights is not Dictionary or weights.size() != OUTCOMES.size():
		return _fail("Invalid outcome weights.")
	for outcome in OUTCOMES:
		var row: Variant = weights.get(outcome)
		if row is not Dictionary:
			return _fail("Missing weights for %s." % outcome)
		for feature in row:
			var weight: Variant = row[feature]
			if feature not in FEATURES or not _finite_number(weight) or absf(weight) > MAX_WEIGHT:
				return _fail("Invalid weight for %s / %s." % [outcome, feature])

	_minimum = float(minimum)
	_maximum = float(maximum)
	_base = base.duplicate(true)
	_weights = weights.duplicate(true)
	return true


func probabilities(batter: Dictionary, pitcher: Dictionary, outs: int, runners: int,
		pitcher_fatigue: float = 0.0) -> Dictionary:
	last_error = ""
	if _base.is_empty():
		_fail("Probability engine is not configured.")
		return {}
	if outs < 0 or outs > 2 or runners < 0 or runners > 3 \
			or not is_finite(pitcher_fatigue) or pitcher_fatigue < 0 or pitcher_fatigue > 1:
		_fail("Invalid plate appearance context.")
		return {}

	var features: Dictionary = {}
	if not _add_skills(batter, BATTER_SKILLS, features) or not _add_skills(pitcher, PITCHER_SKILLS, features):
		return {}
	var stamina: float = (features["stamina"] + 1.0) / 2.0
	features["fatigue"] = pitcher_fatigue * (1.0 - stamina)
	features["outs"] = outs / 2.0
	features["runners"] = runners / 3.0

	var result: Dictionary = {}
	var total := 0.0
	for outcome in OUTCOMES:
		var adjustment := 0.0
		for feature in _weights[outcome]:
			adjustment += float(_weights[outcome][feature]) * float(features[feature])
		var weight := float(_base[outcome]) * exp(adjustment)
		result[outcome] = weight
		total += weight
	for outcome in OUTCOMES:
		result[outcome] /= total
	return result


func sample(distribution: Dictionary, rng: RandomNumberGenerator) -> String:
	if rng == null or not _valid_distribution(distribution):
		return ""
	var draw := rng.randf()
	var cumulative := 0.0
	var last_positive := ""
	for outcome in OUTCOMES:
		var probability: float = distribution[outcome]
		if probability == 0.0:
			continue
		last_positive = outcome
		cumulative += probability
		if draw < cumulative:
			return outcome
	return last_positive


func _add_skills(skills: Dictionary, required: Array[String], features: Dictionary) -> bool:
	for name in required:
		var value: Variant = skills.get(name)
		if not _finite_number(value) or value != floor(value) or value < _minimum or value > _maximum:
			return _fail("Invalid ability: %s." % name)
		features[name] = 2.0 * (value - _minimum) / (_maximum - _minimum) - 1.0
	return true


func _valid_distribution(distribution: Variant) -> bool:
	if distribution is not Dictionary or distribution.size() != OUTCOMES.size():
		return false
	var total := 0.0
	for outcome in OUTCOMES:
		var value: Variant = distribution.get(outcome)
		if not _finite_number(value) or value < 0.0 or value > 1.0:
			return false
		total += value
	return absf(total - 1.0) <= SUM_TOLERANCE


func _finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


func _fail(message: String) -> bool:
	last_error = message
	return false
