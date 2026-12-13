extends RefCounted
## Review rules apply to both play modes using only confirmed engine box-score stats.

const CONFIG := "res://data/config/career_growth_review.json"
const MAX_TOTAL := 1000000000
const LEGACY_KEYS := ["plate_appearances", "hits", "home_runs", "runs_batted_in", "batters_faced",
	"outs_recorded", "strikeouts", "runs_allowed"]
const RECORD_KEYS := ["plate_appearances", "at_bats", "hits", "home_runs", "runs_batted_in", "walks", "runs",
	"batters_faced", "outs_recorded", "hits_allowed", "home_runs_allowed", "strikeouts", "runs_allowed"]


static func new_progress() -> Dictionary:
	var totals := {}
	for key in RECORD_KEYS:
		totals[key] = 0
	return {"games": 0, "covered_games": 0, "covered_hits": 0, "match_xp": 0, "totals": totals}


static func append_record(progress: Dictionary, record: Dictionary, legacy: bool) -> void:
	progress["games"] += 1
	if not legacy:
		progress["covered_games"] += 1
		progress["covered_hits"] += int(record["hits"])
	for key in RECORD_KEYS:
		progress["totals"][key] += int(record.get(key, 0))


static func match_award(progress: Dictionary, skills: Dictionary, record: Dictionary, pitching: bool) -> Dictionary:
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	var chances: int = int(record["batters_faced"] if pitching else record["plate_appearances"])
	var full: int = int(rules["full_pitcher_batters_faced"] if pitching else rules["full_batter_plate_appearances"])
	var earned := 0
	if chances > 0:
		earned = int(rules["full_participation_xp"] if chances >= full else rules["participation_xp"])
	var span := maxi(1, int(rules["match_xp_per_skill_point"]))
	var prior := int(progress["match_xp"])
	var after := mini(MAX_TOTAL, prior + earned)
	var gain := floori(float(after) / span) - floori(float(prior) / span)
	var skill := "contact"
	if pitching:
		skill = "velocity" if int(record["strikeouts"]) > 0 else "control"
	elif int(record["home_runs"]) > 0:
		skill = "power"
	elif int(record["walks"]) > 0 and int(record["hits"]) == 0:
		skill = "discipline"
	var applied := mini(gain, 100 - int(skills[skill]))
	skills[skill] += applied
	progress["match_xp"] = after
	return {"xp": after - prior, "skill": skill, "skill_delta": applied}


static func average(hits: int, at_bats: int) -> String:
	return ("%.3f" % (float(hits) / at_bats)).trim_prefix("0") if at_bats > 0 else "—"


static func innings(outs: int) -> String:
	return "%d.%d" % [floori(float(outs) / 3.0), outs % 3]
