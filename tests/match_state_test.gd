extends SceneTree

const Match = preload("res://scripts/domain/match_state.gd")
const Club = preload("res://scripts/domain/club.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")

var _failures := 0


func _initialize() -> void:
	var catalog := Catalog.new()
	if not catalog.load_files():
		printerr(catalog.last_error)
		quit(1)
		return
	var home := Loader.load_club(catalog)
	var away := Loader.load_club(catalog)
	if home == null or away == null:
		printerr("Test clubs could not be loaded.")
		quit(1)
		return
	away.club_id = "test-away"
	away.club_name = "Away Club"

	var match_state := Match.new()
	var h := Match.TeamSide.HOME
	var a := Match.TeamSide.AWAY
	_check(match_state.state()["status"] == Match.Status.NOT_STARTED, "Initial status should be not started.")
	if not match_state.start("test-match", away, home):
		printerr("Match could not start.")
		quit(1)
		return

	var initial := match_state.state()
	var home_state := match_state.team_state(h)
	var away_state := match_state.team_state(a)
	var home_order: PackedStringArray = home_state["batting_order"]
	var away_order: PackedStringArray = away_state["batting_order"]
	_check(initial["match_id"] == "test-match" and initial["status"] == Match.Status.IN_PROGRESS
		and initial["inning"] == 1 and initial["half"] == Match.Half.TOP and initial["outs"] == 0
		and initial["bases"] == PackedStringArray(["", "", ""]), "Invalid initial situation.")
	_check(match_state.score(h) == 0 and match_state.score(a) == 0
		and initial["batter_id"] == away_order[0] and initial["pitcher_id"] == home_state["pitcher_id"],
		"Initial batter, pitcher or score is wrong.")

	for team in [home_state, away_state]:
		_check(team["batting_order"].size() == 9 and team["participants"].size() == 10,
			"Expected nine batters and one pitcher.")
		for card_id in team["records"]:
			var fields := Match.PITCHER_FIELDS if card_id == team["pitcher_id"] else Match.BATTER_FIELDS
			_check(team["records"][card_id].keys() == fields, "Unexpected record fields.")
			for value in team["records"][card_id].values():
				_check(value == 0, "Records must start at zero.")

	home.move_batter(0, 8)
	home.club_name = "Changed Club"
	home.find_card(home_order[0]).level = 4
	home_state["records"][home_order[0]]["hits"] = 9
	_check(match_state.team_state(h)["batting_order"] == home_order
		and match_state.team_state(h)["name"] == "Ember Harbor Foxes"
		and match_state.team_state(h)["participants"][home_order[0]]["level"] == 1
		and match_state.team_state(h)["records"][home_order[0]]["hits"] == 0, "Snapshot changed externally.")

	var bases := PackedStringArray([home_order[0], "", home_order[1]])
	_check(match_state.set_batting_index(h, 2), "Could not set up home batter.")
	_check(match_state.set_situation(2, Match.Half.BOTTOM, 2, bases), "Valid bottom-half state rejected.")
	_check(match_state.set_batting_index(h, 2) and match_state.current_batter_id() == home_order[2]
		and match_state.current_pitcher_id() == away_state["pitcher_id"]
		and match_state.team_state(a)["batting_index"] == 0, "Teams share a batting index or wrong current participants.")
	_check(match_state.set_inning_runs(h, 1, 3) and match_state.set_inning_runs(h, 2, 1)
		and match_state.score(h) == 4 and match_state.score(a) == 0, "Inning scores are not independent.")
	_check(match_state.set_stat(h, home_order[2], "plate_appearances", 1)
		and match_state.set_stat(h, home_order[2], "at_bats", 1)
		and match_state.set_stat(h, home_order[2], "hits", 1)
		and match_state.set_stat(a, away_state["pitcher_id"], "batters_faced", 1)
		and match_state.set_stat(a, away_state["pitcher_id"], "hits_allowed", 1)
		and match_state.team_state(a)["records"][away_order[2]]["hits"] == 0, "Player records are not independent.")

	var valid := match_state.state()
	_check(not match_state.set_situation(0, Match.Half.BOTTOM, 0, bases)
		and not match_state.set_situation(1, Match.Half.BOTTOM, 0, bases)
		and not match_state.set_situation(2, 42, 0, bases)
		and not match_state.set_situation(2, Match.Half.BOTTOM, 3, bases)
		and not match_state.set_situation(2, Match.Half.TOP, -1, bases), "Invalid inning, half or outs accepted.")
	_check(not match_state.set_situation(2, Match.Half.TOP, 0, bases)
		and not match_state.set_situation(2, Match.Half.BOTTOM, 0, PackedStringArray([home_order[0], home_order[0], ""]))
		and not match_state.set_situation(2, Match.Half.BOTTOM, 0, PackedStringArray(["unknown", "", ""]))
		and not match_state.set_situation(2, Match.Half.BOTTOM, 0, PackedStringArray([""])),
		"Invalid base references accepted.")
	_check(not match_state.set_batting_index(h, 9) and not match_state.set_batting_index(a, -1)
		and not match_state.set_batting_index(123, 0) and not match_state.set_stat(h, away_order[0], "hits", 1)
		and not match_state.set_stat(h, home_order[0], "hits", -1)
		and not match_state.set_inning_runs(h, 3, 1), "Invalid order, score or record accepted.")
	var empty_club := Club.new("empty", "Empty Club", home.batting_order(), home.pitcher_position)
	_check(not match_state.start("invalid", empty_club, home)
		and not match_state.start("invalid", home, home)
		and match_state.state() == valid, "Rejected mutation or initialization modified state.")
	_check(match_state.finish() and not match_state.set_batting_index(a, 1)
		and match_state.state()["status"] == Match.Status.FINISHED, "Finished match should reject mutations.")
	_check(match_state.start("reset", away, home) and match_state.score(h) == 0
		and match_state.team_state(h)["records"][home_order[2]]["hits"] == 0, "Reset did not clear match data.")

	if _failures == 0:
		print("Match state, lineup snapshots, team isolation and validation passed.")
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
