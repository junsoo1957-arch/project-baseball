extends RefCounted
## Separate career league ledger, season archive and contract terms.

const Ledger = preload("res://scripts/domain/league_season.gd")
const Pro = preload("res://scripts/domain/career_pro.gd")
const CONFIG := "res://data/config/career_season_review.json"
const GOALS := ["debut", "starter", "record"]
const RIVAL_CHOICES := ["compete", "together", "self"]


static func settings() -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	return data if data is Dictionary else {}


static func start(profile: Dictionary) -> Dictionary:
	var rules := settings()
	rules.erase("dialogue")
	if not valid_rules(rules):
		return {}
	var agreement: Dictionary = profile["draft"]["contract"]
	var active := {"id": agreement["id"], "club": agreement["club_id"], "from": 1,
		"through": int(agreement["years"]), "annual": int(agreement["annual"])}
	return {"rules": rules, "number": 1, "ledger": new_ledger(profile["athlete"]["id"], 1, rules),
		"archive": [], "opening_book": profile["pro"]["book"].duplicate(true),
		"opening_skills": profile["pro"]["skills"].duplicate(true), "contract": active,
		"offer": {}, "retry": {}, "previous_appearances": {}, "rival_choice": "", "goal": ""}


static func new_ledger(athlete: String, number: int, rules: Dictionary) -> Dictionary:
	var ledger := Ledger.new()
	return ledger.export_data() if ledger.setup("%s:season:%d" % [athlete, number], Pro.LEAGUE_CLUBS,
		int(rules["round_robin_cycles"])) else {}


static func upcoming(current: Dictionary, club: String) -> Dictionary:
	var ledger: Dictionary = current["ledger"]
	var schedule: Array = ledger["schedule"]
	for index in range(ledger["results"].size(), schedule.size()):
		var fixture: Dictionary = schedule[index]
		if club in [fixture["home"], fixture["away"]]:
			return fixture
	return {}


static func prospect_key(club: String, player: String) -> String:
	return club + "|" + player


static func _slot(card: String) -> String:
	return card.get_slice(":", 1) if card.begins_with("pro-slot:") else ""


static func score_position(stats: Dictionary, rules: Dictionary, batter: bool) -> Dictionary:
	if batter:
		var pa := int(stats.get("plate_appearances", 0))
		if pa < rules["batter_min_pa"]:
			return {}
		var reach := float(stats["hits"] + stats["walks"]) / pa
		var power := float(stats["home_runs"]) / pa
		return {"score": roundi(reach * rules["batter_rate_weight"] / rules["reference_batter_reach"] \
			+ power * rules["batter_home_run_weight"] / rules["reference_home_run"]), "sample": pa}
	var faced := int(stats.get("batters_faced", 0))
	if faced < rules["pitcher_min_bf"]:
		return {}
	return {"score": roundi(float(stats["strikeouts"]) / faced * rules["pitcher_rate_weight"] / rules["reference_pitcher_strikeout"] \
		+ float(stats["outs_recorded"]) / faced * rules["pitcher_out_weight"] / rules["reference_pitcher_out"]), "sample": faced}


static func ranking(records: Array, rules: Dictionary, prior: Dictionary, athlete_id: String) -> Dictionary:
	var candidates: Array = []
	var hitter := ""
	var pitcher := ""
	for row in records:
		var stats: Dictionary = row["stats"]
		var batter := stats.has("at_bats")
		var mark := score_position(stats, rules, batter)
		if mark.is_empty():
			continue
		var key := prospect_key(row["club_id"], row["player_id"])
		var rookie: bool = (row["player_id"] == athlete_id or _slot(row["card_instance_id"]) in rules["rookie_slots"]) \
			and int(prior.get(key, 0)) <= rules["rookie_prior_appearances"]
		candidates.append({"key": key, "player_id": row["player_id"], "club": row["club_id"], "batter": batter,
			"rookie": rookie, "sample": mark["sample"], "score": mark["score"], "stats": stats})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary):
		if a["score"] != b["score"]:
			return a["score"] > b["score"]
		return a["key"] < b["key"])
	var rookies: Array = []
	for row in candidates:
		if row["rookie"]:
			rookies.append(row["key"])
		if row["batter"] and hitter.is_empty():
			hitter = row["key"]
		elif not row["batter"] and pitcher.is_empty():
			pitcher = row["key"]
	return {"ranked": candidates, "rookies": rookies, "rookie": rookies.front() if not rookies.is_empty() else "",
		"hitter": hitter, "pitcher": pitcher}


static func salary_offer(current: Dictionary, ending: Dictionary, athlete: String, batter: bool, attempt := 0) -> Dictionary:
	var contract: Dictionary = current["contract"]
	var rules: Dictionary = current["rules"]
	var personal: Dictionary = ending["book"]["first_team"]["totals"]
	var level := score_position(personal, rules, batter)
	var annual := int(contract["annual"])
	var reference := int(rules["batter_rate_weight"] + rules["batter_home_run_weight"]) if batter else (
		int(rules["pitcher_rate_weight"] + rules["pitcher_out_weight"]))
	var change := 0 if level.is_empty() else clampi(roundi((int(level["score"]) - reference) / float(rules["salary_score_step"])),
		-int(rules["salary_adjustment_limit"]), int(rules["salary_adjustment_limit"]))
	return {"id": "%s:renewal:%d:%d" % [athlete, current["number"], attempt], "from": int(current["number"]) + 1,
		"through": int(current["number"]) + int(rules["renewal_years"]), "club": contract["club"],
		"annual": maxi(int(rules["salary_floor"]), annual + change), "status": "open", "attempt": attempt}


static func year_book(total: Dictionary, opening: Dictionary) -> Dictionary:
	var out := {}
	for kind in Pro.KINDS:
		var before: Dictionary = opening[kind]
		var after: Dictionary = total[kind]
		var line := {"games": after["games"] - before["games"], "appearances": after["appearances"] - before["appearances"],
			"match_xp": after["match_xp"] - before["match_xp"], "totals": {}}
		for stat in after["totals"]:
			line["totals"][stat] = after["totals"][stat] - before["totals"][stat]
		out[kind] = line
	return out


static func summarize(profile: Dictionary, league: Dictionary, ledger: Ledger) -> Dictionary:
	var pro: Dictionary = profile["pro"]
	var id: String = ledger.progress()["season_id"]
	var year := year_book(pro["book"], league["opening_book"])
	var records := ledger.player_records()
	var awards := ranking(records, league["rules"], league["previous_appearances"], profile["athlete"]["id"])
	awards["id"] = id + ":awards"
	return {"id": id, "number": league["number"], "team": league["contract"]["club"],
		"book": year, "standings": ledger.standings(), "rivals": rival_rows(records, league["rules"]), "awards": awards,
		"opening_skills": league["opening_skills"].duplicate(), "closing_skills": pro["skills"].duplicate(),
		"contract": league["contract"].duplicate(), "rival_choice": league["rival_choice"], "goal": league["goal"]}


static func rival_rows(records: Array, rules: Dictionary) -> Array:
	var out: Array = []
	for rival in rules["rivals"].values():
		var row: Dictionary = rival.duplicate()
		row["record"] = {}
		for record in records:
			if record["player_id"] == rival["id"] and record["club_id"] == rival["club"]:
				row["record"] = record["stats"]
				break
		out.append(row)
	return out


static func valid_rules(rule: Variant) -> bool:
	if rule is not Dictionary or rule.get("policy_version") != 1:
		return false
	for key in ["round_robin_cycles", "renewal_years"]:
		if not _whole(rule.get(key), 1, 10):
			return false
	for key in ["batter_min_pa", "pitcher_min_bf", "salary_score_step", "retry_min_pa", "retry_min_bf"]:
		if not _whole(rule.get(key), 1, 10000):
			return false
	for key in ["rookie_prior_appearances", "batter_rate_weight", "batter_home_run_weight", "pitcher_rate_weight",
			"pitcher_out_weight", "salary_adjustment_limit", "salary_floor"]:
		if not _whole(rule.get(key), 0, 100000):
			return false
	for key in ["reference_batter_reach", "reference_home_run", "reference_pitcher_strikeout", "reference_pitcher_out",
			"retry_batter_rate", "retry_pitcher_rate"]:
		var value: Variant = rule.get(key)
		if not (value is float or value is int) or not (value > 0 and value <= 1):
			return false
	var rivals: Variant = rule.get("rivals")
	return rule.get("rookie_slots") is Array and rivals is Dictionary and rivals.size() == 2 \
		and _valid_rival(rivals.get("joker"), "career-rival:joker", "SP") \
		and _valid_rival(rivals.get("phantom"), "career-rival:phantom", "SS")


static func _valid_rival(value: Variant, key: String, position: String) -> bool:
	return value is Dictionary and value.get("id") == key and value.get("position") == position \
		and Pro.LEAGUE_CLUBS.has(value.get("club")) and value.get("name") is String and not value["name"].is_empty()


static func _whole(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value == floor(value) and value >= low and value <= high


static func rival_comparison(own: Dictionary, rival: Dictionary, pitching: bool, rule: Dictionary) -> String:
	if (rival["position"] == "SP") != pitching:
		return "rival_roles"
	var self_mark := score_position(own, rule, not pitching)
	var other := score_position(rival["record"], rule, not pitching)
	if self_mark.is_empty() or other.is_empty():
		return "rival_sample"
	if self_mark["score"] == other["score"]:
		return "rival_level"
	return "rival_ahead" if self_mark["score"] > other["score"] else "rival_behind"
