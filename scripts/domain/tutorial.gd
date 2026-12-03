extends RefCounted
const STEPS := ["team", "recruit", "train", "equip", "upgrade", "match", "idle"]
const LABELS := ["내 구단 확인", "선수 영입", "선수 훈련", "장비 장착", "장비 강화", "첫 경기 완료", "방치 보상 수령"]
const ROUTES := ["team", "recruit", "growth", "equipment", "equipment", "auto", "rewards"]
const GOLD := [100, 300, 100, 100, 100, 300, 100]
static func current(data: Dictionary) -> Dictionary:
	return data.duplicate(true) if not data.is_empty() else {"done": {}, "claimed": {}, "skipped": false}
static func valid(data: Variant) -> bool:
	if data is not Dictionary or data.size() != 3 or data.get("done") is not Dictionary or data.get("claimed") is not Dictionary or data.get("skipped") is not bool:
		return false
	for key in data["done"]:
		if key not in STEPS or data["done"][key] != true or data["done"][key] is not bool:
			return false
	for key in data["claimed"]:
		if not data["done"].has(key) or data["claimed"][key] != true or data["claimed"][key] is not bool:
			return false
	return true
static func advance(data: Dictionary, key: String) -> void:
	if key in STEPS:
		data["done"][key] = true
static func ready(data: Dictionary, key: String) -> bool:
	return key in STEPS and data["done"].has(key) and not data["claimed"].has(key)
