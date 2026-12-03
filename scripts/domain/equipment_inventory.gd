extends RefCounted
## Validated inventory, assignments and upgrade state.
const GRADES := ["common", "uncommon", "rare", "epic", "legendary", "mythic"]
const BASE := [1, 2, 3, 5, 7, 10]
const SLOTS := {"bat": {"role": "batter", "skill": "power"},
	"batting_gloves": {"role": "batter", "skill": "contact"},
	"helmet": {"role": "batter", "skill": "discipline"},
	"pitcher_glove": {"role": "pitcher", "skill": "control"},
	"pitcher_shoes": {"role": "pitcher", "skill": "stamina"},
	"pitcher_sleeve": {"role": "pitcher", "skill": "velocity"}}
const MAX_ITEMS := 500
const MAX_UPGRADE := 15

static func starter() -> Dictionary:
	var items: Array = []
	for slot in SLOTS:
		items.append({"id": "starter-" + slot, "slot": slot, "grade": "common", "upgrade": 0, "locked": false})
	return {"version": 1, "items": items}

static func whole(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= low and value <= high and value == floor(value)

static func valid(data: Variant) -> bool:
	if data is not Dictionary or data.size() < 2 or data.size() > 6 or not whole(data.get("version"), 1, 1):
		return false
	var items: Variant = data.get("items")
	if items is not Array or items.size() > MAX_ITEMS:
		return false
	var ids := {}
	for item in items:
		if item is not Dictionary or item.size() != 5:
			return false
		var id: Variant = item.get("id")
		if id is not String or id.is_empty() or id != id.strip_edges() or id.length() > 128 or ids.has(id):
			return false
		if not SLOTS.has(item.get("slot")) or item.get("grade") not in GRADES or not whole(item.get("upgrade"), 0, MAX_UPGRADE) or item.get("locked") is not bool:
			return false
		ids[id] = true
	for key in data:
		if key not in ["version", "items", "equipped", "pity", "upgrade_operations", "materials"]:
			return false
	if not whole(data.get("materials", 0), 0, 1000000000):
		return false
	var pity: Variant = data.get("pity", {})
	var operations: Variant = data.get("upgrade_operations", {})
	if pity is not Dictionary or operations is not Dictionary or operations.size() > 10000:
		return false
	for id in pity:
		if not ids.has(id) or not whole(pity[id], 0, 14):
			return false
		for item in items:
			if item["id"] == id and (int(item["upgrade"]) == MAX_UPGRADE or int(pity[id]) >= pity_limit(int(item["upgrade"]) + 1)):
				return false
	for operation in operations:
		var row: Variant = operations[operation]
		if operation is not String or operation.is_empty() or operation.length() > 128 or row is not Dictionary:
			return false
		if row.size() != 4 or row.get("item_id") is not String or row["item_id"].is_empty() or not whole(row.get("target"), 1, MAX_UPGRADE) or row.get("success") is not bool or not whole(row.get("gold"), 1, 100000):
			return false
	var equipped: Variant = data.get("equipped", {})
	if equipped is not Dictionary:
		return false
	var slots := {}
	for item in items:
		slots[item["id"]] = item["slot"]
	var occupied := {}
	for id in equipped:
		var owner: Variant = equipped[id]
		if not slots.has(id) or owner is not String or owner.is_empty():
			return false
		var key := JSON.stringify([owner, slots[id]])
		if occupied.has(key):
			return false
		occupied[key] = true
	return true

static func base_bonus(grade: String) -> int:
	var index := GRADES.find(grade)
	return BASE[index] if index >= 0 else 0

static func assignments_valid(data: Dictionary, club, catalog) -> bool:
	if not valid(data) or club == null or catalog == null:
		return false
	var equipped: Dictionary = data.get("equipped", {})
	for item in data["items"]:
		if not equipped.has(item["id"]):
			continue
		var card = club.find_card(equipped[item["id"]])
		if card == null or catalog.find_player(card.player_id).get("role") != SLOTS[item["slot"]]["role"]:
			return false
	return true

static func bonuses(data: Dictionary, card_id: String, role: String) -> Dictionary:
	var result := {}
	var equipped: Dictionary = data.get("equipped", {})
	for item in data.get("items", []):
		if equipped.get(item["id"], "") != card_id or card_id.is_empty():
			continue
		var slot: Dictionary = SLOTS[item["slot"]]
		if slot["role"] == role:
			result[slot["skill"]] = base_bonus(item["grade"]) + upgrade_bonus(int(item["upgrade"]))
	return result


static func material_cost(target: int) -> int:
	return 0 if target <= 3 else target - 3

static func salvage_value(item: Dictionary) -> int:
	var values := [5, 10, 25, 60, 150, 400]
	return int(values[GRADES.find(item["grade"])]) + int(item["upgrade"]) * 2

static func upgrade_bonus(level: int) -> int:
	@warning_ignore("integer_division")
	return clampi(level, 0, MAX_UPGRADE) * 2 / 5

static func chance(target: int) -> int:
	if target <= 3:
		return 100
	if target <= 6:
		return 90
	if target <= 9:
		return 70
	if target <= 12:
		return 50
	return 30 if target <= 14 else 15

static func pity_limit(target: int) -> int:
	if target <= 3:
		return 1
	if target <= 6:
		return 3
	if target <= 9:
		return 5
	if target <= 12:
		return 7
	return 10 if target <= 14 else 15

static func upgrade_cost(grade: String, target: int) -> int:
	return 30 + 10 * target + 20 * GRADES.find(grade)

static func upgrade_result(target: int, failures: int, roll: int) -> bool:
	return failures + 1 >= pity_limit(target) or roll < chance(target)
