extends RefCounted
## Career-only calendar, competition policy and authoritative match settlement.

const Growth = preload("res://scripts/domain/career_growth.gd")
const CONFIG := "res://data/config/career_pro_review.json"
const KINDS := ["evaluation", "first_team"]
const ROSTERS := ["development", "reserve", "regular"]
const PLANS := ["strength", "balance", "recover"]
const RESPONSES := ["team", "prove", "unsure"]
const REASONS := ["sample", "results", "condition", "competition", "registered", "starter", "retained", "warning", "reassigned"]
const RECENT_LIMIT := 12
## PB-UI-009: newest training days kept for the growth result graph (optional "log" key, display only).
const LOG_LIMIT := 20
const MENTOR := "PB-STORY-010:bigbear"
const LEAGUE_CLUBS := {
	"league-silver": "실버 리지 아울스", "league-crimson": "크림슨 드래곤즈", "league-iron": "아이언 불스",
	"league-thunder": "썬더 울브스", "league-frost": "프로스트 베어스"
}


static func settings() -> Dictionary:
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	return config if config is Dictionary else {}


static func new_state(profile: Dictionary) -> Dictionary:
	var rules := settings()
	rules.erase("dialogue")
	if not valid_rules(rules):
		return {}
	var start: int = int(profile["draft"]["day"])
	return {"rules": rules, "start_day": start, "day": start, "cycle": 0, "prep": 0, "roster": initial_roster(profile, rules),
		"skills": profile["skills"].duplicate(), "condition": profile["condition"], "training_xp": 0, "plan": "",
		"poor_reviews": 0, "book": {"evaluation": new_book(), "first_team": new_book()},
		"recent": [], "review": {}, "training": {}, "teamwork": {}, "encounter": {}, "debut": {}}


static func initial_roster(profile: Dictionary, rules: Dictionary) -> String:
	var role := "pitcher" if profile["athlete"]["position"] == "SP" else "batter"
	var gate: Dictionary = rules["fast_track"][role]
	var record: Dictionary = profile["draft"]["assessment"]
	var qualified: bool = record["denominator"] >= gate["sample"] \
		and record["success"] * 100 >= record["denominator"] * gate["percent"] \
		and profile["condition"] >= rules["minimum_condition"]
	return "reserve" if qualified else "development"


static func new_book() -> Dictionary:
	var summary := Growth.new_progress()
	summary["appearances"] = 0
	return summary


static func valid_rules(rule: Variant) -> bool:
	if rule is not Dictionary:
		return false
	for key in ["rules_version", "prep_days", "review_window", "demotion_reviews"]:
		if not _integer(rule.get(key), 1, 10):
			return false
	for key in ["minimum_condition", "reserve_skill_gap", "starter_skill_gap"]:
		if not _integer(rule.get(key), 0, 100):
			return false
	if rule["review_window"] > RECENT_LIMIT or rule["starter_skill_gap"] > rule["reserve_skill_gap"]:
		return false
	for role in ["batter", "pitcher"]:
		var limits: Variant = rule.get(role)
		if limits is not Dictionary or not _integer(limits.get("sample"), 1, 30000):
			return false
		for key in ["reserve", "starter", "retain"]:
			if not _integer(limits.get(key), 0, 100):
				return false
		if limits["retain"] > limits["reserve"] or limits["reserve"] > limits["starter"]:
			return false
	var fast_track: Variant = rule.get("fast_track")
	if fast_track is not Dictionary:
		return false
	for role in ["batter", "pitcher"]:
		var gate: Variant = fast_track.get(role)
		if gate is not Dictionary or not _integer(gate.get("sample"), 1, 30000) or not _integer(gate.get("percent"), 1, 100):
			return false
	var training: Variant = rule.get("training")
	if training is not Dictionary:
		return false
	for action in ["focused", "balanced_training", "rest"]:
		var row: Variant = training.get(action)
		if row is not Dictionary or not _integer(row.get("xp"), 0, 1000) \
				or not _integer(row.get("condition"), -100, 100) or not _integer(row.get("skill"), 0, 100):
			return false
	return training["rest"]["skill"] == 0 and training["rest"]["condition"] >= 0


static func kind(pro: Dictionary) -> String:
	return "first_team" if pro["roster"] == "regular" else "evaluation"


static func ready(pro: Dictionary) -> bool:
	return not pro["plan"].is_empty() and pro["prep"] == pro["rules"]["prep_days"]


static func fixture_id(athlete_id: String, competition: String, cycle: int) -> String:
	return "%s:pro:%s:%d" % [athlete_id, competition, cycle + 1]


static func opponent(club_id: String, cycle: int) -> String:
	var clubs := LEAGUE_CLUBS.keys()
	clubs.erase(club_id)
	return clubs[cycle % clubs.size()]


static func prepare(pro: Dictionary, action: String) -> bool:
	if pro["plan"].is_empty() or ready(pro):
		return false
	var skills: Dictionary = pro["skills"]
	if action not in ["rest", "balanced_training"] and not skills.has(action):
		return false
	var key := action if action in ["rest", "balanced_training"] else "focused"
	var rule: Dictionary = pro["rules"]["training"][key]
	var affected: Array = skills.keys() if action == "balanced_training" else [action]
	var deltas := {}
	if action != "rest":
		for skill in affected:
			var gained := mini(int(rule["skill"]), 100 - int(skills[skill]))
			skills[skill] += gained
			deltas[skill] = gained
	var previous := int(pro["condition"])
	pro["condition"] = clampi(previous + int(rule["condition"]), 0, 100)
	pro["training_xp"] = mini(Growth.MAX_TOTAL, int(pro["training_xp"]) + int(rule["xp"]))
	pro["training"] = {"day": pro["day"], "action": action, "skills": deltas, "condition_before": previous,
		"condition_after": pro["condition"], "xp": rule["xp"]}
	var log: Array = pro.get("log", [])
	log.append({"day": pro["day"], "action": action, "mean": skill_mean(skills), "condition": pro["condition"],
		"xp": rule["xp"]})
	while log.size() > LOG_LIMIT:
		log.pop_front()
	pro["log"] = log
	pro["prep"] += 1
	pro["day"] += 1
	return true


static func skill_mean(skills: Dictionary) -> int:
	var sum := 0
	for value in skills.values():
		sum += int(value)
	return roundi(float(sum) / skills.size())


static func review(pro: Dictionary, competition: String, position: String, contender: Dictionary) -> Dictionary:
	var pitching := position == "SP"
	var sample := 0
	var hits := 0
	var games := 0
	for index in range(pro["recent"].size() - 1, -1, -1):
		var row: Dictionary = pro["recent"][index]
		if row["competition"] != competition or row["roster"] != pro["roster"]:
			break
		var box: Dictionary = row["record"]
		sample += int(box["batters_faced" if pitching else "plate_appearances"])
		hits += int(box["strikeouts" if pitching else "hits"]) + (0 if pitching else int(box["walks"]))
		games += 1
		if games >= int(pro["rules"]["review_window"]):
			break
	var before: String = pro["roster"]
	var after := before
	var rule: Dictionary = pro["rules"]
	var role: Dictionary = rule["pitcher" if pitching else "batter"]
	var skill := skill_mean(pro["skills"])
	var delta := skill - int(contender.get("level", skill))
	var reason := "sample"
	if sample >= role["sample"]:
		var target: int = int(role[{"development": "reserve", "reserve": "starter", "regular": "retain"}[before]])
		var performance := hits * 100 >= sample * target
		if before == "regular":
			pro["poor_reviews"] = 0 if performance else int(pro["poor_reviews"]) + 1
			reason = "retained" if performance else "warning"
			if pro["poor_reviews"] >= rule["demotion_reviews"]:
				after = "development"
				reason = "reassigned"
		elif not performance:
			reason = "results"
		elif pro["condition"] < rule["minimum_condition"]:
			reason = "condition"
		elif delta < -int(rule["starter_skill_gap" if before == "reserve" else "reserve_skill_gap"]):
			reason = "competition"
		else:
			after = "regular" if before == "reserve" else "reserve"
			reason = "starter" if after == "regular" else "registered"
	if after != before:
		pro["poor_reviews"] = 0
	pro["roster"] = after
	return {"fixture": pro["recent"].back()["fixture"], "day": pro["day"], "before": before, "after": after,
		"reason": reason, "sample": sample, "success": hits, "competitor": contender.get("id", ""),
		"skill": skill, "competitor_skill": contender.get("level", skill),
		"condition": pro["condition"]}


static func settle(pro: Dictionary, receipt: Dictionary, position: String, contender: Dictionary) -> void:
	var competition := kind(pro)
	var box: Dictionary = receipt["record"]
	var summary: Dictionary = pro["book"][competition]
	var pitching := position == "SP"
	var appeared: bool = box["batters_faced" if pitching else "plate_appearances"] > 0
	var award := Growth.match_award(summary, pro["skills"], box, pitching)
	Growth.append_record(summary, box, false)
	summary["appearances"] += int(appeared)
	var row := receipt.merged({"competition": competition, "roster": pro["roster"], "day": pro["day"],
		"appeared": appeared, "award": award}, true)
	pro["recent"].append(row)
	if pro["recent"].size() > RECENT_LIMIT:
		pro["recent"].pop_front()
	if competition == "first_team" and appeared and pro["debut"].is_empty():
		pro["debut"] = {"id": receipt["fixture"] + ":debut", "game": row.duplicate(true), "seen": false}
	pro["review"] = review(pro, competition, position, contender)
	pro["cycle"] += 1
	pro["prep"] = 0
	pro["day"] += 1


static func _integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and value >= minimum and value <= maximum and value == floor(value)
