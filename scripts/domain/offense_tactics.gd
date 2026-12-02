extends RefCounted
## Adjusts a complete, already calculated plate appearance distribution.

const EngineModel = preload("res://scripts/domain/plate_appearance_engine.gd")
const CONFIG := "res://data/config/tactics_config.json"
const DEFAULT := "balanced"
const PROFILES := ["balanced", "contact", "power"]
const DESCRIPTIONS := {
	"balanced": "Keeps the original probabilities.",
	"contact": "More singles and fewer strikeouts. Fewer extra-base hits.",
	"power": "More extra-base hits and home runs. More strikeouts and fewer singles.",
}

var _multipliers: Dictionary = {}


func configure(config: Variant) -> bool:
	if config is not Dictionary or config.get("schema_version") != 1 \
			or config.get("test_defaults") is not Dictionary:
		return false
	var profiles: Variant = config["test_defaults"].get("multipliers")
	if profiles is not Dictionary or profiles.size() != PROFILES.size():
		return false
	for id in PROFILES:
		var weights: Variant = profiles.get(id)
		if weights is not Dictionary:
			return false
		for outcome in weights:
			var value: Variant = weights[outcome]
			if outcome not in EngineModel.OUTCOMES or (value is not int and value is not float) \
					or not is_finite(float(value)) or value < 0.5 or value > 1.5 \
					or (id == DEFAULT and value != 1.0):
				return false
	_multipliers = profiles.duplicate(true)
	return true


func supports(id: String) -> bool:
	return _multipliers.has(id)


func apply(distribution: Dictionary, id: String) -> Dictionary:
	if distribution.is_empty() or not supports(id):
		return {}
	if id == DEFAULT:
		return distribution
	var adjusted: Dictionary = {}
	var total := 0.0
	var weights: Dictionary = _multipliers[id]
	for outcome in EngineModel.OUTCOMES:
		if not distribution.has(outcome):
			return {}
		var value: Variant = distribution[outcome]
		if (value is not int and value is not float) or not is_finite(float(value)) or value < 0 or value > 1:
			return {}
		var weight: float = value * weights.get(outcome, 1.0)
		adjusted[outcome] = weight
		total += weight
	if total <= 0.0:
		return {}
	for outcome in EngineModel.OUTCOMES:
		adjusted[outcome] /= total
	return adjusted
