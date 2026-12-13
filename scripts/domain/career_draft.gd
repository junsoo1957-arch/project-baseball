extends RefCounted
## Draft decisions and contract terms are pure functions of saved results and review rules.

const CONFIG := "res://data/config/career_draft_review.json"
const League = preload("res://scripts/services/league_runner.gd")
const Setup = preload("res://scripts/services/career_setup.gd")
const Tournament = preload("res://scripts/domain/career_tournament.gd")
const STAGES := ["draft_result", "draft_retry", "tryout_ready", "contract_signed", "pro_welcome", "pro_home"]


static func settings() -> Dictionary:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	return value if value is Dictionary else {}


static func rules() -> Dictionary:
	var value := settings()
	value.erase("dialogue")
	return value if valid_rules(value) else {}


static func integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and value >= minimum and value <= maximum and value == floor(value)


static func valid_rules(rule: Variant) -> bool:
	if rule is not Dictionary or rule.get("policy_status") != "review" or not integer(rule.get("rules_version"), 1, 10000) \
			or not integer(rule.get("offer_days"), 1, 30) or not integer(rule.get("tryout_wait_days"), 1, 30):
		return false
	var clubs: Variant = rule.get("clubs")
	if clubs is not Dictionary or clubs.is_empty():
		return false
	var positions := {}
	for id in clubs:
		var club: Variant = clubs[id]
		if not League.NPC_NAMES.has(id) or club is not Dictionary or club.get("name") is not String \
				or club["name"].strip_edges().is_empty() or club.get("needs") is not Array \
				or club["needs"].is_empty() or not integer(club.get("years"), 1, 10) \
				or not integer(club.get("annual"), 0, 1000000) or not integer(club.get("bonus"), 0, 1000000):
			return false
		for position in club["needs"]:
			if position not in Setup.POSITIONS:
				return false
			positions[position] = true
	if positions.size() != Setup.POSITIONS.size():
		return false
	for key in ["draft", "tryout"]:
		var group: Variant = rule.get(key)
		if group is not Dictionary:
			return false
		for role in ["batter", "pitcher"]:
			var gate: Variant = group.get(role)
			if gate is not Dictionary or not integer(gate.get("sample"), 1, 30000) \
					or not integer(gate.get("percent"), 1, 100):
				return false
	return true


static func assessment(matches: Dictionary, position: String) -> Dictionary:
	var report := Tournament.assess(matches, position == "SP", matches.size() != 1)
	# The policy evaluates counts. The tournament's label is only for the original D7 UI.
	report.erase("tag")
	return report


static func qualifies(report: Dictionary, rule: Dictionary, position: String, source: String) -> bool:
	var gate: Dictionary = rule[source]["pitcher" if position == "SP" else "batter"]
	return report["denominator"] >= gate["sample"] and report["success"] * 100 >= report["denominator"] * gate["percent"]


static func choose_club(rule: Dictionary, position: String, seed: int, attempt: int) -> String:
	var clubs: Dictionary = rule["clubs"]
	var eligible: Array = clubs.keys()
	eligible.sort()
	eligible = eligible.filter(func(id): return position in clubs[id]["needs"])
	return eligible[posmod(seed + attempt, eligible.size())]


static func offer(id: String, club: String, source: String, attempt: int, day: int, rule: Dictionary) -> Dictionary:
	var terms: Dictionary = rule["clubs"][club]
	return {"id": "%s:offer:%d" % [id, attempt], "source": source, "club_id": club,
		"club_name": terms["name"], "issued_day": day, "expires_day": day + int(rule["offer_days"]),
		"years": terms["years"], "annual": terms["annual"], "bonus": terms["bonus"], "status": "open"}


static func contract(proposal: Dictionary, day: int) -> Dictionary:
	var snapshot := proposal.duplicate(true)
	snapshot.erase("status")
	snapshot["offer_id"] = snapshot["id"]
	snapshot["id"] = snapshot["offer_id"] + ":contract"
	snapshot["signed_day"] = day
	return snapshot


static func payment_reservation(agreement: Dictionary) -> Dictionary:
	return {"id": agreement["id"] + ":signing-bonus", "status": "pending_policy", "review_amount": agreement["bonus"]}
