extends RefCounted

const CONFIG := "res://data/config/economy_config.json"
const IDLE_CONFIG := "res://data/config/idle_config.json"
const MAX_GOLD := 1000000000000
const HISTORY_LIMIT := 100

var initial_gold: int
var training_cost: int
var recruitment_card_limit: int
var unit_seconds: int
var gold_per_unit: int
var max_elapsed: int
var heartbeat_seconds: int
var _match: Dictionary = {}
var _recruit: Dictionary = {}


func configure(config: Variant, idle: Variant) -> bool:
	if config is not Dictionary or config.get("schema_version") != 1 \
			or idle is not Dictionary or idle.get("schema_version") != 1 \
			or idle.get("test_defaults") is not Dictionary:
		return false
	for key in ["initial_gold", "training_cost"]:
		if not whole(config.get(key), 1, MAX_GOLD):
			return false
	for spec in [["match_gold", ["WIN", "LOSS", "DRAW"]], ["recruit_cost", ["1", "5"]]]:
		var values: Variant = config.get(spec[0])
		if values is not Dictionary:
			return false
		var extra := int(spec[0] == "recruit_cost" and values.has("10"))
		if values.size() != spec[1].size() + extra or (extra == 1 and not whole(values["10"], 1, MAX_GOLD)):
			return false
		for key in spec[1]:
			if not whole(values.get(key), 1, MAX_GOLD):
				return false
	var card_limit: Variant = config.get("recruitment_card_limit", 2000)
	if not whole(card_limit, 10, 100000):
		return false
	var defaults: Dictionary = idle["test_defaults"]
	for key in ["unit_seconds", "gold_per_unit", "max_elapsed_seconds", "heartbeat_seconds"]:
		if not whole(defaults.get(key), 1, 86400):
			return false
	if defaults["unit_seconds"] > defaults["max_elapsed_seconds"] \
			or int(defaults["max_elapsed_seconds"]) % int(defaults["unit_seconds"]) != 0:
		return false
	initial_gold = int(config["initial_gold"])
	training_cost = int(config["training_cost"])
	_match = config["match_gold"].duplicate()
	_recruit = config["recruit_cost"].duplicate()
	if not _recruit.has("10"):
		_recruit["10"] = mini(MAX_GOLD, int(_recruit["1"]) * 10)
	recruitment_card_limit = int(card_limit)
	unit_seconds = int(defaults["unit_seconds"])
	gold_per_unit = int(defaults["gold_per_unit"])
	max_elapsed = int(defaults["max_elapsed_seconds"])
	heartbeat_seconds = int(defaults["heartbeat_seconds"])
	return true


func match_gold(result: String) -> int:
	return int(_match.get(result, 0))


func recruit_cost(count: int) -> int:
	return int(_recruit.get(str(count), 0))


func seed_extensions(extensions: Dictionary, now: int) -> void:
	extensions["currency"] = {"gold": 0, "earned": 0, "spent": 0, "recent": []}
	extensions["offline"] = {"anchor": now, "background": false, "pending": 0,
		"last_elapsed": 0, "claims": 0, "clock_reversed": false}
	post(extensions["currency"], initial_gold, "initial", "starter")


static func post(wallet: Dictionary, delta: int, kind: String, id: String) -> bool:
	var balance := int(wallet["gold"]) + delta
	var earned := int(wallet["earned"]) + maxi(delta, 0)
	var spent := int(wallet["spent"]) + maxi(-delta, 0)
	if balance < 0 or balance > MAX_GOLD or earned > MAX_GOLD or spent > MAX_GOLD:
		return false
	wallet["gold"] = balance
	wallet["earned"] = earned
	wallet["spent"] = spent
	wallet["recent"].push_front({"delta": delta, "kind": kind, "id": id})
	if wallet["recent"].size() > HISTORY_LIMIT:
		wallet["recent"].pop_back()
	return true


func observe(previous: Dictionary, now: int, background: bool, accrue: bool) -> Dictionary:
	var state := previous.duplicate()
	var anchor: int = state["anchor"]
	if now < anchor:
		state["background"] = background
		state["clock_reversed"] = true
		state["last_elapsed"] = 0
		return state
	state["clock_reversed"] = false
	if accrue:
		# A cold exit lacks a pause event. Discount one heartbeat period to
		# avoid counting the last uncheckpointed active interval as idle.
		var grace := 0 if state["background"] else heartbeat_seconds
		var elapsed := maxi(0, now - anchor - grace)
		state["last_elapsed"] = elapsed
		state["pending"] = mini(max_elapsed, int(state["pending"]) + mini(elapsed, max_elapsed))
	state["anchor"] = now
	state["background"] = background
	return state


func eligible_seconds(state: Dictionary) -> int:
	var seconds := mini(max_elapsed, int(state.get("pending", 0)))
	return seconds - seconds % unit_seconds


@warning_ignore("integer_division")
func reward(state: Dictionary) -> int:
	return (eligible_seconds(state) / unit_seconds) * gold_per_unit


static func valid_extensions(extensions: Dictionary) -> bool:
	var wallet: Variant = extensions.get("currency", {})
	var offline: Variant = extensions.get("offline", {})
	if wallet is not Dictionary or offline is not Dictionary:
		return false
	if wallet.is_empty() and offline.is_empty():
		return true
	for field in ["gold", "earned", "spent"]:
		if not whole(wallet.get(field), 0, MAX_GOLD):
			return false
	if wallet["earned"] - wallet["spent"] != wallet["gold"] or wallet.get("recent") is not Array \
			or wallet["recent"].size() > HISTORY_LIMIT:
		return false
	for row in wallet["recent"]:
		if row is not Dictionary or not whole(row.get("delta"), -MAX_GOLD, MAX_GOLD) \
				or row.get("kind") is not String or row.get("id") is not String:
			return false
	for field in ["anchor", "pending", "last_elapsed", "claims"]:
		if not whole(offline.get(field), 1 if field == "anchor" else 0, MAX_GOLD):
			return false
	return offline.get("background") is bool and offline.get("clock_reversed") is bool


static func whole(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and value >= minimum and value <= maximum and value == floor(value)
