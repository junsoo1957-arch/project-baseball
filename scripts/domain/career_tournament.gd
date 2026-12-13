extends RefCounted
## Schedule and assessment only. Dialogue never writes to the match or growth model.

const CONFIG := "res://data/config/career_tournament_review.json"
const MATCH_DAYS := [1, 3, 6]
const TRAINING_NEXT := {0: 1, 2: 3, 4: 5, 5: 6}
const NEXT_TRAINING := {1: 2, 3: 4}
const SCENES := ["joker", "phantom", "encore", "closing"]
const TAGS := ["strong", "competitive", "uncertain", "insufficient", "no_appearance"]


static func settings() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(CONFIG))


static func new_schedule() -> Dictionary:
	return {"day": 0, "matches": {}, "training_days": {}, "choices": {}, "previous_games": 0}


static func pending(tournament: Dictionary, stage: String) -> String:
	var day := int(tournament["day"])
	var scene := ""
	if stage == "match_ready":
		scene = {1: "joker", 3: "phantom"}.get(day, "")
	elif stage == "training" and day == 4:
		scene = "encore"
	elif stage == "complete" and day == 6:
		scene = "closing"
	return "" if tournament["choices"].has(scene) else scene


static func tag(chances: int, denominator: int, success: int, pitching: bool, final: bool, review: Dictionary) -> String:
	if chances == 0:
		return "no_appearance"
	var rule: Dictionary = review["evaluation"]["pitcher" if pitching else "batter"]
	if denominator < int(rule["tournament_sample" if final else "per_game_sample"]):
		return "insufficient"
	var rate := float(success) / denominator
	if rate >= float(rule["strong_rate"]):
		return "strong"
	return "competitive" if rate >= float(rule["competitive_rate"]) else "uncertain"


static func assess(matches: Dictionary, pitching: bool, final: bool) -> Dictionary:
	var summary := {"recorded_games": matches.size(), "chances": 0, "denominator": 0, "success": 0}
	for result in matches.values():
		var record: Dictionary = result["record"]
		summary["chances"] += int(record["batters_faced" if pitching else "plate_appearances"])
		if pitching or not result["legacy"]:
			summary["denominator"] += int(record["batters_faced" if pitching else "at_bats"])
			summary["success"] += int(record["strikeouts" if pitching else "hits"])
	summary["tag"] = tag(summary["chances"], summary["denominator"], summary["success"], pitching, final, settings())
	return summary
