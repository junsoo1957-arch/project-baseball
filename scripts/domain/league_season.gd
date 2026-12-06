extends RefCounted
## Independent season ledger. Persist export_data() with the profile in integration.
const Match = preload("res://scripts/domain/match_state.gd")
const Auto = preload("res://scripts/services/auto_match.gd")
var _id := ""
var _clubs: Dictionary = {}
var _schedule: Array = []
var _results: Dictionary = {}
var _match_ids: Dictionary = {}

func setup(season_id: String, clubs: Dictionary, cycles: int = 1) -> bool:
	if not _id.is_empty() or season_id.strip_edges().is_empty() or clubs.size() < 2 or clubs.size() > 32 or cycles < 1 or cycles > 10:
		return false
	for key in clubs:
		if key is not String or key.strip_edges().is_empty() or clubs[key] is not String or clubs[key].strip_edges().is_empty():
			return false
	_id = season_id
	_clubs = clubs.duplicate(true)
	var rotation: Array = clubs.keys()
	rotation.sort()
	if rotation.size() % 2 == 1:
		rotation.append("")
	var rounds := rotation.size() - 1
	var day := 0
	for cycle in range(cycles):
		for leg in range(2):
			for round_index in range(rounds):
				day += 1
				for i in range(rotation.size() >> 1):
					var a: String = rotation[i]
					var b: String = rotation[rotation.size() - 1 - i]
					if a.is_empty() or b.is_empty():
						continue
					var flip := (round_index + i + leg) % 2 == 1
					_schedule.append({"id": "%s:%d" % [_id, _schedule.size() + 1], "day": day, "home": b if flip else a, "away": a if flip else b})
				var last: Variant = rotation.pop_back()
				rotation.insert(1, last)
	return true

func fixtures() -> Array:
	return _schedule.duplicate(true)

func next_fixture() -> Dictionary:
	# record_result/restore keep results a contiguous prefix of the schedule.
	return {} if _results.size() >= _schedule.size() else _schedule[_results.size()].duplicate()

func remaining_rounds() -> int:
	var next := next_fixture()
	return 0 if next.is_empty() else int(_schedule.back()["day"]) - int(next["day"]) + 1


func is_complete() -> bool:
	return not _schedule.is_empty() and _results.size() == _schedule.size()

func record_match(fixture_id: String, match: Auto) -> bool:
	if match == null or match.phase != Auto.Phase.FINAL:
		return false
	return record_result(fixture_id, {"match_id": match.state()["match_id"], "home": match.team_state(Match.TeamSide.HOME), "away": match.team_state(Match.TeamSide.AWAY), "home_score": match.score(Match.TeamSide.HOME), "away_score": match.score(Match.TeamSide.AWAY)})

static func _count(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0 and value <= 1000000 and value == floor(value)

func record_result(fixture_id: String, result: Dictionary) -> bool:
	if _results.has(fixture_id):
		return false
	var fixture: Dictionary = next_fixture()
	if fixture.is_empty() or fixture["id"] != fixture_id:
		return false
	var match_id: Variant = result.get("match_id")
	if match_id is not String or match_id.is_empty():
		return false
	if _match_ids.has(match_id):
		return false
	var clean := {"match_id": match_id}
	for side in ["home", "away"]:
		var score: Variant = result.get(side + "_score")
		var team: Variant = result.get(side)
		if not _count(score) or team is not Dictionary or team.get("club_id") != fixture[side]:
			return false
		var records: Variant = team.get("records")
		var participants: Variant = team.get("participants")
		if records is not Dictionary or participants is not Dictionary or records.is_empty() or records.size() != participants.size():
			return false
		var normalized := {}
		var runs := 0
		for card in records:
			var rec: Variant = records[card]
			var person: Variant = participants.get(card)
			if card is not String or card.is_empty() or rec is not Dictionary or person is not Dictionary or person.get("player_id") is not String or person["player_id"].is_empty():
				return false
			var fields: Array = Match.PITCHER_FIELDS if card == team.get("pitcher_id") else Match.BATTER_FIELDS
			var stats := {}
			for field in fields:
				if not _count(rec.get(field)):
					return false
				stats[field] = int(rec[field])
			if stats.has("at_bats"):
				if stats["hits"] > stats["at_bats"] or stats["home_runs"] > stats["hits"] or stats["plate_appearances"] != stats["at_bats"] + stats["walks"]:
					return false
				runs += stats["runs"]
			normalized[card] = {"player_id": person["player_id"], "stats": stats}
		if runs != int(score) or not normalized.has(team.get("pitcher_id")):
			return false
		clean[side + "_score"] = int(score)
		clean[side] = {"club_id": fixture[side], "records": normalized, "pitcher_id": team["pitcher_id"]}
	_results[fixture_id] = clean
	_match_ids[match_id] = true
	return true

func standings() -> Array:
	var table := {}
	for club in _clubs:
		table[club] = {"club_id": club, "name": _clubs[club], "wins": 0, "losses": 0, "draws": 0, "runs_for": 0, "runs_against": 0}
	for result in _results.values():
		for side in ["home", "away"]:
			var other := "away" if side == "home" else "home"
			var row: Dictionary = table[result[side]["club_id"]]
			var scored: int = result[side + "_score"]
			var allowed: int = result[other + "_score"]
			row["runs_for"] += scored
			row["runs_against"] += allowed
			row["wins" if scored > allowed else ("losses" if scored < allowed else "draws")] += 1
	var rows: Array = table.values()
	for row in rows:
		var decisions: int = row["wins"] + row["losses"]
		row["games"] = decisions + row["draws"]
		row["win_pct"] = float(row["wins"]) / decisions if decisions > 0 else 0.0
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["win_pct"] != b["win_pct"]:
			return a["win_pct"] > b["win_pct"]
		if a["wins"] != b["wins"]:
			return a["wins"] > b["wins"]
		return a["club_id"] < b["club_id"])
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		row["rank"] = i + 1
		row["games_back"] = (rows[0]["wins"] - row["wins"] + row["losses"] - rows[0]["losses"]) / 2.0
	return rows

func player_records() -> Array:
	var totals := {}
	for result in _results.values():
		for side in ["home", "away"]:
			var team: Dictionary = result[side]
			for card in team["records"]:
				var rec: Dictionary = team["records"][card]
				var key := JSON.stringify([team["club_id"], card])
				if not totals.has(key):
					totals[key] = {"club_id": team["club_id"], "card_instance_id": card, "player_id": rec["player_id"], "stats": {}, "games": 0}
				var row: Dictionary = totals[key]
				row["games"] += 1
				for field in rec["stats"]:
					row["stats"][field] = row["stats"].get(field, 0) + rec["stats"][field]
	for row in totals.values():
		var stats: Dictionary = row["stats"]
		if stats.has("at_bats"):
			row["avg"] = float(stats["hits"]) / stats["at_bats"] if stats["at_bats"] > 0 else null
		else:
			row["ra9"] = 27.0 * stats["runs_allowed"] / stats["outs_recorded"] if stats["outs_recorded"] > 0 else null
	var rows: Array = totals.values()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["club_id"] != b["club_id"]:
			return a["club_id"] < b["club_id"]
		return a["card_instance_id"] < b["card_instance_id"])
	return rows

func progress() -> Dictionary:
	return {"season_id": _id, "completed": _results.size(), "scheduled": _schedule.size()}


func export_data() -> Dictionary:
	return {"schema_version": 1, "season_id": _id, "clubs": _clubs.duplicate(true), "schedule": _schedule.duplicate(true), "results": _results.duplicate(true)}

## Restore transactionally; reconstruct and validate the schedule and each result.
func restore(data: Dictionary) -> bool:
	if not _id.is_empty() or data.get("schema_version") != 1 or data.get("season_id") is not String or data.get("clubs") is not Dictionary or data.get("schedule") is not Array or data.get("results") is not Dictionary:
		return false
	var clubs: Dictionary = data["clubs"]
	var n := clubs.size()
	if n < 2 or n > 32:
		return false
	var cycles := float(data["schedule"].size()) / (n * (n - 1))
	if cycles != floor(cycles) or cycles < 1 or cycles > 10:
		return false
	var candidate = get_script().new()
	if not candidate.setup(data["season_id"], clubs, int(cycles)):
		return false
	var expected: Array = candidate._schedule
	var saved: Array = data["schedule"]
	if expected.size() != saved.size():
		return false
	for i in range(expected.size()):
		var item: Variant = saved[i]
		if item is not Dictionary:
			return false
		if not _count(item.get("day")):
			return false
		if int(item["day"]) != expected[i]["day"]:
			return false
		for key in ["id", "home", "away"]:
			if item.get(key) != expected[i][key]:
				return false
	var results: Dictionary = data["results"]
	for fixture in candidate._schedule:
		var id: String = fixture["id"]
		if not results.has(id):
			continue
		if results[id] is not Dictionary:
			return false
		var raw: Dictionary = results[id].duplicate()
		for side in ["home", "away"]:
			var team: Variant = raw.get(side)
			if team is not Dictionary or team.get("records") is not Dictionary:
				return false
			team = team.duplicate()
			raw[side] = team
			var participants := {}
			var records := {}
			for card in team["records"]:
				var rec: Variant = team["records"][card]
				if rec is not Dictionary:
					return false
				participants[card] = {"player_id": rec.get("player_id")}
				records[card] = rec.get("stats")
			team["participants"] = participants
			team["records"] = records
		if not candidate.record_result(id, raw):
			return false
	if candidate._results.size() != results.size():
		return false
	_id = candidate._id
	_clubs = candidate._clubs
	_schedule = candidate._schedule
	_results = candidate._results
	_match_ids = candidate._match_ids
	return true
