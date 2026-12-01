extends SceneTree

const Match = preload("res://scripts/domain/match_state.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")
const AWAY = Match.TeamSide.AWAY
const HOME = Match.TeamSide.HOME
const TOP = Match.Half.TOP
const BOTTOM = Match.Half.BOTTOM

var _home
var _away
var _config: Dictionary
var _failures := 0


func _initialize() -> void:
	var catalog := Catalog.new()
	if not catalog.load_files():
		printerr(catalog.last_error)
		quit(1)
		return
	_home = Loader.load_club(catalog)
	_away = Loader.load_club(catalog)
	_away.club_id = "away"
	_config = JSON.parse_string(FileAccess.get_file_as_string("res://data/config/match_config.json"))
	_test_base_occupancy()
	_test_records_and_order()
	_test_finishes()
	_test_atomic_rejections()
	if _failures == 0:
		print("56 runner/outcome cases, scoring, inning transitions and atomic rejection passed.")
	quit(1 if _failures else 0)


func _new_match() -> Match:
	var game := Match.new()
	_check(game.configure_rules(_config) and game.start("rules", _away, _home), "Match setup failed.")
	return game


func _test_base_occupancy() -> void:
	var outcomes := ["strikeout", "out", "walk", "single", "double", "triple", "home_run"]
	# T is the batter, A/B/C are the starting first/second/third base runners.
	var expected_walk := ["T--", "TA-", "TB-", "TAB", "T-C", "TAC", "TBC", "TAB"]
	for mask in 8:
		for outcome in outcomes:
			var game := _new_match()
			var order: PackedStringArray = game.team_state(AWAY)["batting_order"]
			var bases := PackedStringArray(["", "", ""])
			var labels := ["A", "B", "C"]
			var card_labels := {order[0]: "T", "": "-"}
			for index in 3:
				if mask & (1 << index):
					bases[index] = order[index + 2]
					card_labels[bases[index]] = labels[index]
			_check(game.set_situation(1, TOP, 0, bases), "Could not seed the base case.")
			var event := game.apply_plate_appearance(outcome)
			if event.is_empty():
				_check(false, "Result rejected: %s mask %d" % [outcome, mask])
				continue
			var before := ""
			var after := ""
			for index in 3:
				before += card_labels[bases[index]]
				after += card_labels[game.state()["bases"][index]]
			var expected := before
			var runs := 0
			match outcome:
				"walk":
					expected = expected_walk[mask]
					runs = int(mask == 7)
				"single":
					expected = "T" + before.left(2)
					runs = int((mask & 4) != 0)
				"double":
					expected = "-T" + before.left(1)
					runs = int((mask & 2) != 0) + int((mask & 4) != 0)
				"triple":
					expected = "--T"
					runs = 3 - before.count("-")
				"home_run":
					expected = "---"
					runs = 4 - before.count("-")
			_check(after == expected and event["runs"] == runs and game.score(AWAY) == runs
				and game.state()["outs"] == int(outcome in ["strikeout", "out"]),
				"Wrong base occupancy or runs: %s mask %d, %s != %s" % [outcome, mask, after, expected])


func _test_records_and_order() -> void:
	var game := _new_match()
	var first := game.current_batter_id()
	var pitcher := game.current_pitcher_id()
	_play(game, "strikeout", 1)
	_play(game, "walk", 3)
	var homer := game.current_batter_id()
	_play(game, "home_run", 1)
	var away := game.team_state(AWAY)
	var pitching: Dictionary = game.team_state(HOME)["records"][pitcher]
	var hr: Dictionary = away["records"][homer]
	var k: Dictionary = away["records"][first]
	_check(hr["plate_appearances"] == 1 and hr["at_bats"] == 1 and hr["hits"] == 1
		and hr["home_runs"] == 1 and hr["runs_batted_in"] == 4 and hr["runs"] == 1,
		"Home run record is wrong.")
	_check(k["plate_appearances"] == 1 and k["at_bats"] == 1 and k["strikeouts"] == 1,
		"Strikeout record is wrong.")
	for index in range(1, 4):
		var bb: Dictionary = away["records"][away["batting_order"][index]]
		_check(bb["plate_appearances"] == 1 and bb["at_bats"] == 0 and bb["walks"] == 1
			and bb["runs"] == 1, "Walk or runner scoring record is wrong.")
	_check(pitching == {"batters_faced": 5, "outs_recorded": 1, "hits_allowed": 1,
		"home_runs_allowed": 1, "runs_allowed": 4, "strikeouts": 1}
		and away["inning_runs"] == {1: 4}, "Pitching totals or inning score are wrong.")
	_play(game, "walk", 4)
	_check(game.current_batter_id() == first, "Batting order did not wrap from ninth to first.")
	_play(game, "out", 2)
	_check(game.state()["half"] == BOTTOM and game.state()["outs"] == 0
		and game.state()["bases"] == PackedStringArray(["", "", ""])
		and game.team_state(AWAY)["batting_index"] == 2 and game.team_state(HOME)["batting_index"] == 0,
		"Third out did not clear bases or preserve team order.")
	_play(game, "out", 3)
	_check(game.state()["inning"] == 2 and game.state()["half"] == TOP
		and game.team_state(HOME)["batting_index"] == 3
		and game.team_state(AWAY)["batting_index"] == 2, "Independent order was lost across innings.")


func _test_finishes() -> void:
	var game := _new_match()
	_play(game, "out", 3)
	_play(game, "home_run", 1)
	_to_half(game, 9, TOP)
	_play(game, "out", 3)
	_check(_finished(game) and game.state()["half"] == TOP and game.score(HOME) == 1,
		"Home lead did not skip the bottom of the ninth.")

	game = _new_match()
	_play(game, "home_run", 1)
	_to_half(game, 9, BOTTOM)
	_play(game, "out", 3)
	_check(_finished(game) and game.score(AWAY) == 1 and game.score(HOME) == 0,
		"Away lead at the third out did not end the game.")

	game = _new_match()
	_to_half(game, 9, BOTTOM)
	_play(game, "walk", 3)
	var walkoff := game.apply_plate_appearance("triple")
	_check(_finished(game) and walkoff.get("runs") == 1 and game.score(HOME) == 1,
		"Non-homer walk-off must count only the winning run.")

	game = _new_match()
	_to_half(game, 10, TOP)
	_check(not _finished(game) and game.state()["inning"] == 10, "Tie did not trigger extra innings.")
	_play(game, "out", 3)
	_play(game, "walk", 3)
	_play(game, "home_run", 1)
	_check(_finished(game) and game.score(HOME) == 4, "Extra-inning walk-off homer must count all four runs.")

	game = _new_match()
	_to_half(game, 12, BOTTOM)
	_play(game, "out", 3)
	_check(_finished(game) and game.state()["inning"] == 12 and game.score(HOME) == game.score(AWAY),
		"Tie limit did not end the game.")


func _test_atomic_rejections() -> void:
	var game := _new_match()
	var snapshot := _snapshot(game)
	var order: PackedStringArray = game.team_state(AWAY)["batting_order"]
	_check(game.apply_plate_appearance("unsupported").is_empty()
		and not game.set_situation(1, TOP, 0, PackedStringArray([order[0], "", ""]))
		and not game.set_situation(1, TOP, 0, PackedStringArray([order[2], order[2], ""]))
		and not game.set_stat(AWAY, order[0], "hits", 1) and _snapshot(game) == snapshot,
		"An invalid mutation was accepted.")
	_check(game.set_situation(1, TOP, 0, PackedStringArray([order[1], "", ""])),
		"Could not set rejection fixture.")
	snapshot = _snapshot(game)
	_check(not game.set_batting_index(AWAY, 1) and game.apply_plate_appearance("out").is_empty()
		and _snapshot(game) == snapshot, "Rejected transition partially changed the match.")
	_check(game.set_situation(1, TOP, 0, PackedStringArray(["", "", ""]))
		and game.set_inning_runs(AWAY, 1, 1), "Could not set inconsistent scorebook fixture.")
	snapshot = _snapshot(game)
	_check(game.apply_plate_appearance("out").is_empty() and _snapshot(game) == snapshot,
		"Inconsistent scorebook was accepted or partially modified.")
	_to_half_after_reset(game)


func _to_half_after_reset(game: Match) -> void:
	_check(game.start("reset", _away, _home), "Reset failed.")
	_to_half(game, 9, BOTTOM)
	_play(game, "home_run", 1)
	var snapshot := _snapshot(game)
	_check(game.apply_plate_appearance("walk").is_empty() and not game.set_inning_runs(HOME, 9, 99)
		and not game.set_stat(AWAY, game.current_pitcher_id(), "runs_allowed", 99)
		and _snapshot(game) == snapshot, "Finished match changed.")


func _play(game: Match, outcome: String, count: int) -> void:
	for index in count:
		if game.apply_plate_appearance(outcome).is_empty():
			_check(false, "Expected valid play: " + outcome)
			break


func _to_half(game: Match, inning: int, half: int) -> void:
	for index in 80:
		var state := game.state()
		if state["inning"] == inning and state["half"] == half:
			return
		if _finished(game):
			break
		_play(game, "out", 3 - state["outs"])
	_check(false, "Could not reach requested inning and half.")


func _finished(game: Match) -> bool:
	return game.state()["status"] == Match.Status.FINISHED


func _snapshot(game: Match) -> Array:
	return [game.state(), game.team_state(AWAY), game.team_state(HOME)]


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
