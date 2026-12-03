extends RefCounted
## Stable intrinsic ability, shared by all copies of a player; no save migration.
const TABLE := {"batter": [{"name": "안타 제조기", "skill": "contact"}, {"name": "거포", "skill": "power"}, {"name": "선구안의 달인", "skill": "discipline"}], "pitcher": [{"name": "강속구", "skill": "velocity"}, {"name": "정밀 제구", "skill": "control"}, {"name": "철완", "skill": "stamina"}]}
const BONUSES := {"C": 1, "B": 2, "A": 3}

static func describe(player: Dictionary) -> Dictionary:
	var id: String = player.get("player_id", "")
	var role: String = player.get("role", "")
	var grade: String = player.get("grade", "")
	if id.is_empty() or not TABLE.has(role) or not BONUSES.has(grade):
		return {}
	var index := 0
	for byte in id.to_utf8_buffer():
		index = (index * 31 + int(byte)) % 3
	var choices: Array = TABLE[role]
	var ability: Dictionary = choices[index].duplicate()
	ability["bonus"] = BONUSES[grade]
	return ability
