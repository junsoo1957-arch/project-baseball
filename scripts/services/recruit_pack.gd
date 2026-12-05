extends RefCounted
## Grade draw, then a uniform draw among the players in that grade.

const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const GRADES := ["C", "B", "A"]
const CONFIG := "res://data/config/recruit_config.json"

var _weights: Dictionary = {}
var _pools: Dictionary = {}
var _signature_pool := PackedStringArray()
const SIGNATURE_RATE := 0.01


func configure(config: Variant, catalog: Catalog) -> bool:
	if config is not Dictionary or config.get("schema_version") != 1 \
			or config.get("test_defaults") is not Dictionary:
		return false
	var defaults: Dictionary = config["test_defaults"]
	var weights: Variant = defaults.get("grade_probabilities")
	var sizes: Variant = defaults.get("pack_sizes")
	if weights is not Dictionary or weights.size() != GRADES.size() \
			or sizes is not Array or sizes.size() != 2 or sizes[0] != 1 or sizes[1] != 5:
		return false
	var pools := {"C": [], "B": [], "A": []}
	var total := 0.0
	for grade in GRADES:
		var value: Variant = weights.get(grade)
		if (value is not float and value is not int) or not is_finite(float(value)) \
				or value < 0.0 or value > 1.0:
			return false
		total += value
	if absf(total - 1.0) > 0.000000001:
		return false
	for id in catalog.player_ids():
		var grade: String = catalog.find_player(id)["grade"]
		if not pools.has(grade):
			return false
		pools[grade].append(id)
	for grade in GRADES:
		if pools[grade].is_empty():
			return false
		pools[grade].sort()
	_weights = weights.duplicate()
	_pools = pools
	_signature_pool = catalog.signature_ids()
	_signature_pool.sort()
	return true


func grade_probabilities() -> Dictionary:
	var odds := _weights.duplicate()
	if not _signature_pool.is_empty():
		for grade in GRADES:
			odds[grade] = float(odds[grade]) * (1.0 - SIGNATURE_RATE)
		odds["SIGNATURE"] = SIGNATURE_RATE
	return odds


func draw(count: int, rng: RandomNumberGenerator) -> PackedStringArray:
	var result := PackedStringArray()
	if count not in [1, 5, 10] or _weights.is_empty() or rng == null:
		return result
	for draw_index in count:
		if not _signature_pool.is_empty() and rng.randf() < SIGNATURE_RATE:
			result.append(_signature_pool[rng.randi_range(0, _signature_pool.size() - 1)])
			continue
		var target := rng.randf()
		var cumulative := 0.0
		var selected := ""
		for grade in GRADES:
			if _weights[grade] == 0:
				continue
			selected = grade
			cumulative += _weights[grade]
			if target < cumulative:
				break
		var pool: Array = _pools[selected]
		result.append(pool[rng.randi_range(0, pool.size() - 1)])
	return result
