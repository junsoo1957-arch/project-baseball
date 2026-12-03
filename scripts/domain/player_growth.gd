extends RefCounted
## Growth calculations never modify the catalog or a live card.

const Traits = preload("res://scripts/domain/player_traits.gd")
const Equipment = preload("res://scripts/domain/equipment_inventory.gd")
const CONFIG := "res://data/config/growth_config.json"
const SKILLS := {"batter": ["contact", "power", "discipline"],
	"pitcher": ["velocity", "control", "stamina"]}
const MAX_EXACT_XP := 9007199254740991

var max_level := 1
var match_xp := 0
var training_xp := 0
var _first_cost := 0
var _cost_step := 0
var _max_bonus := 0
var _skill_max := 0
var _intervals: Dictionary = {}


func configure(config: Variant, schema: Variant) -> bool:
	if config is not Dictionary or config.get("schema_version") != 1 \
			or config.get("test_defaults") is not Dictionary or schema is not Dictionary:
		return false
	var data: Dictionary = config["test_defaults"]
	for key in ["max_level", "first_level_cost", "cost_increment", "match_xp", "training_xp", "max_skill_bonus"]:
		if not _whole_between(data.get(key), 1, 10000):
			return false
	if data["max_level"] > 100 or data["max_skill_bonus"] > 10 or not _whole_between(schema.get("skill_max"), 1, 1000000):
		return false
	var intervals: Variant = data.get("levels_per_skill_point")
	if intervals is not Dictionary:
		return false
	for role in SKILLS:
		if intervals.get(role) is not Dictionary:
			return false
		for skill in SKILLS[role]:
			if not _whole_between(intervals[role].get(skill), 1, 100):
				return false

	max_level = int(data["max_level"])
	_first_cost = int(data["first_level_cost"])
	_cost_step = int(data["cost_increment"])
	match_xp = int(data["match_xp"])
	training_xp = int(data["training_xp"])
	_max_bonus = int(data["max_skill_bonus"])
	_skill_max = int(schema["skill_max"])
	_intervals = intervals.duplicate(true)
	return true


func grant(level: int, experience: int, amount: int) -> Dictionary:
	var total := experience + mini(maxi(amount, 0), MAX_EXACT_XP - experience)
	var next_level := level
	while next_level < max_level and total >= threshold(next_level + 1):
		next_level += 1
	return {"level": next_level, "experience": total, "xp": total - experience, "old_level": level}


func threshold(level: int) -> int:
	var steps := maxi(level - 1, 0)
	@warning_ignore("integer_division")
	return steps * _first_cost + steps * (steps - 1) * _cost_step / 2


func progress(level: int, experience: int) -> Dictionary:
	if level >= max_level:
		return {"remaining": 0, "fraction": 1.0}
	var start := threshold(level)
	var end := threshold(level + 1)
	return {"remaining": maxi(0, end - experience),
		"fraction": clampf(float(experience - start) / maxi(1, end - start), 0.0, 1.0)}


var _equipment: Dictionary = {}
var _equipment_club := ""

func set_equipment(data: Dictionary, club_id: String) -> void:
	_equipment = data.duplicate(true)
	_equipment_club = club_id

func effective_skills(player: Dictionary, level: int, card_id: String = "", club_id: String = "") -> Dictionary:
	var result: Dictionary = player["skills"].duplicate()
	var role: String = player["role"]
	if not _intervals.has(role):
		return result
	var steps := clampi(level, 1, max_level) - 1
	for skill in SKILLS[role]:
		@warning_ignore("integer_division")
		var bonus := mini(steps / int(_intervals[role][skill]), _max_bonus)
		result[skill] = mini(_skill_max, int(result[skill]) + bonus)
	var ability := Traits.describe(player)
	if not ability.is_empty():
		var trait_skill: String = ability["skill"]
		result[trait_skill] = mini(_skill_max, int(result[trait_skill]) + int(ability["bonus"]))
	if not card_id.is_empty() and not club_id.is_empty() and club_id == _equipment_club:
		var bonuses := Equipment.bonuses(_equipment, card_id, role)
		for skill in bonuses:
			result[skill] = mini(_skill_max, int(result[skill]) + int(bonuses[skill]))
	return result


func _whole_between(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and value >= minimum and value <= maximum and value == floor(value)
