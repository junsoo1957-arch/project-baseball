extends RefCounted
## Drives every official fixture through the existing match engine.

const Ledger = preload("res://scripts/domain/league_season.gd")
const Season = preload("res://scripts/domain/career_season.gd")
const Setup = preload("res://scripts/services/career_setup.gd")
const Auto = preload("res://scripts/services/auto_match.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")


static func advance(profile: Dictionary, receipt: Dictionary, official: bool) -> Ledger:
	var year: Dictionary = profile["season"]
	var ledger := Ledger.new()
	if not ledger.restore(year["ledger"]):
		return null
	var club: String = year["contract"]["club"]
	var target := Season.upcoming(year, club)
	if target.is_empty():
		return null
	var rules: Variant = _json("res://data/config/match_config.json")
	var probabilities: Variant = _json("res://data/config/plate_appearance_config.json")
	var schema: Variant = _json(Catalog.TEST_SCHEMA)
	var played_target := false
	while not ledger.is_complete():
		var fixture := ledger.next_fixture()
		if played_target \
				and club in [fixture["home"], fixture["away"]]:
			break
		var is_target: bool = fixture["id"] == target["id"]
		played_target = played_target or is_target
		if official and is_target:
			var raw: Variant = receipt.get("league_match")
			if not _matches_personal(raw, receipt, fixture, club, profile["athlete"]["id"]):
				return null
			if not ledger.record_result(fixture["id"], raw):
				return null
			continue
		var roster := Setup.league_fixture(profile, fixture, false)
		if roster.is_empty():
			return null
		var game := Auto.new()
		var seed := int(profile["seed"]) ^ hash(fixture["id"])
		if not game.start_match(roster["home"], roster["away"], roster["catalog"], rules, probabilities, schema, seed) \
				or not game.finish_match() or not ledger.record_match(fixture["id"], game):
			return null
	year["ledger"] = ledger.export_data()
	return ledger


static func _matches_personal(raw: Variant, receipt: Dictionary, fixture: Dictionary, club: String, athlete: String) -> bool:
	if raw is not Dictionary or raw.get("match_id") != receipt["match_id"]:
		return false
	var side := "home" if fixture["home"] == club else "away"
	var other := "away" if side == "home" else "home"
	var team: Variant = raw.get(side)
	if raw.get(side + "_score") != receipt["runs_for"] or raw.get(other + "_score") != receipt["runs_against"] \
			or team is not Dictionary or team.get("participants") is not Dictionary or team.get("records") is not Dictionary:
		return false
	var player: Variant = team["participants"].get(athlete + "-fixture")
	var record: Variant = team["records"].get(athlete + "-fixture")
	if player is not Dictionary or player.get("player_id") != athlete or record is not Dictionary:
		return false
	for field in receipt["record"]:
		if record.get(field, 0) != receipt["record"][field]:
			return false
	return true


static func snapshot(game: Auto) -> Dictionary:
	return {"match_id": game.state()["match_id"], "home": game.team_state(Match.TeamSide.HOME),
		"away": game.team_state(Match.TeamSide.AWAY), "home_score": game.score(Match.TeamSide.HOME),
		"away_score": game.score(Match.TeamSide.AWAY)}


static func appearances(ledger: Dictionary, prior: Dictionary) -> Dictionary:
	var out := prior.duplicate()
	for result in ledger["results"].values():
		for side in ["home", "away"]:
			var team: Dictionary = result[side]
			for row in team["records"].values():
				var stats: Dictionary = row["stats"]
				if stats.get("plate_appearances", stats.get("batters_faced", 0)) > 0:
					var key := Season.prospect_key(team["club_id"], row["player_id"])
					out[key] = int(out.get(key, 0)) + 1
	return out


static func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
