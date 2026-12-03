extends RefCounted
const TASKS := {
	"daily_match": ["daily", "match", 3, 150, 0, "경기 3회 완료"],
	"daily_train": ["daily", "train", 1, 100, 0, "선수 훈련 1회"],
	"daily_upgrade": ["daily", "upgrade", 1, 0, 5, "장비 강화 1회"],
	"daily_idle": ["daily", "idle", 1, 100, 0, "방치 보상 수령"],
	"weekly_match": ["weekly", "match", 30, 1000, 0, "경기 30회 완료"],
	"weekly_recruit": ["weekly", "recruit", 5, 500, 0, "선수 5명 영입"],
	"weekly_upgrade": ["weekly", "upgrade", 10, 0, 30, "장비 강화 10회"],
	"first_title": ["life", "title", 1, 500, 0, "첫 시즌 우승"],
	"max_item": ["life", "max_item", 1, 1000, 20, "+15강 달성"],
	"max_facility": ["life", "max_facility", 1, 1000, 0, "시설 20레벨 달성"]}

static func day(now: int) -> int:
	return floori(float(now + 32400) / 86400.0)
static func week(d: int) -> int:
	return floori(float(d + 3) / 7.0)
static func current(previous: Dictionary, now: int) -> Dictionary:
	var d := maxi(day(now), int(previous.get("day", 0)))
	var w := week(d)
	var out := {"day": d, "week": w, "progress": {}, "claimed": {}}
	for id in TASKS:
		var scope: String = TASKS[id][0]
		if scope == "life" or (scope == "daily" and previous.get("day") == d) or (scope == "weekly" and previous.get("week") == w):
			if previous.get("progress", {}).has(id):
				out["progress"][id] = int(previous["progress"][id])
			if previous.get("claimed", {}).has(id):
				out["claimed"][id] = true
	return out
static func advance(state: Dictionary, event: String, count: int = 1) -> void:
	for id in TASKS:
		var spec: Array = TASKS[id]
		if spec[1] == event:
			state["progress"][id] = mini(int(spec[2]), int(state["progress"].get(id, 0)) + maxi(0, count))
static func ready(state: Dictionary, id: String) -> bool:
	return TASKS.has(id) and not state["claimed"].has(id) and int(state["progress"].get(id, 0)) >= int(TASKS[id][2])
static func whole(v: Variant, low: int, high: int) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and v == floor(v) and v >= low and v <= high
static func valid(state: Variant) -> bool:
	if state is not Dictionary or state.size() != 4 or not whole(state.get("day"), 0, 100000000) or not whole(state.get("week"), 0, 100000000):
		return false
	if int(state["week"]) != week(int(state["day"])) or state.get("progress") is not Dictionary or state.get("claimed") is not Dictionary:
		return false
	for id in state["progress"]:
		if not TASKS.has(id) or not whole(state["progress"][id], 0, int(TASKS[id][2])):
			return false
	for id in state["claimed"]:
		if not TASKS.has(id) or state["claimed"][id] != true or int(state["progress"].get(id, 0)) != int(TASKS[id][2]):
			return false
	return true
