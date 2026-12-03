extends RefCounted
## Deterministic rewards; caller commits together with match or season receipt.
const Equipment = preload("res://scripts/domain/equipment_inventory.gd")
const Reward = preload("res://scripts/domain/season_reward.gd")

static func _roll(key: String, channel: String) -> int:
	return (key + ":" + channel).sha256_text().left(8).hex_to_int() % 100

static func match_drop(extensions: Dictionary, match_id: String, result: String) -> Dictionary:
	var chance := 30 if result == "WIN" else (20 if result == "DRAW" else 15)
	var key := "match:" + match_id
	if _roll(key, "drop") >= chance:
		return {}
	var roll := _roll(key, "grade")
	return _grant(extensions, key, 2 if roll < 5 else (1 if roll < 30 else 0))

static func season_drop(extensions: Dictionary, receipt: Dictionary) -> Dictionary:
	var key := "season:" + str(receipt["season_id"])
	var tier := Reward.tier(receipt["season_id"])
	var rank := int(receipt["rank"])
	var grade := 1
	if rank == 1:
		grade = 2
		if tier == 3:
			grade = 4
		elif tier == 2 and _roll(key, "grade") < 20:
			grade = 4
		elif tier >= 1 and _roll(key, "grade") < 50:
			grade = 3
	return _grant(extensions, key, grade)

static func _grant(extensions: Dictionary, key: String, grade: int) -> Dictionary:
	var inventory: Dictionary = extensions.get("equipment", Equipment.starter())
	var slots: Array = Equipment.SLOTS.keys()
	slots.sort()
	var id := "drop-" + key.sha256_text()
	var item := {"id": id, "slot": slots[_roll(key, "slot") % slots.size()], "grade": Equipment.GRADES[grade], "upgrade": 0, "locked": false}
	for existing in inventory["items"]:
		if existing["id"] == id:
			return {}
	if inventory["items"].size() >= Equipment.MAX_ITEMS:
		var amount := Equipment.salvage_value(item)
		var before := int(inventory.get("materials", 0))
		inventory["materials"] = mini(1000000000, before + amount)
		extensions["equipment"] = inventory
		return {"materials": int(inventory["materials"]) - before}
	inventory["items"].append(item)
	extensions["equipment"] = inventory
	return item.duplicate(true)
