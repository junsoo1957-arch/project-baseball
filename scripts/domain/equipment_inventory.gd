extends RefCounted
## PB-019A: validated inventory only. No gameplay bonuses or purchases yet.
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
	if data is not Dictionary or data.size() != 2 or not whole(data.get("version"), 1, 1):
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
	return true

static func base_bonus(grade: String) -> int:
	var index := GRADES.find(grade)
	return BASE[index] if index >= 0 else 0
