extends SceneTree

const Auto = preload("res://scripts/services/auto_match.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")
const AWAY = Match.TeamSide.AWAY
const HOME = Match.TeamSide.HOME

var _catalog := Catalog.new()
var _home
var _away
var _rules: Dictionary
var _probabilities: Dictionary
var _schema: Dictionary
var _failures := 0


func _initialize() -> void:
	if not _catalog.load_files():
		printerr(_catalog.last_error)
		quit(1)
		return
	_home = Loader.load_club(_catalog)
	_away = Loader.load_club(_catalog)
	_away.club_id = "away"
	_rules = _json("res://data/config/match_config.json")
	_probabilities = _json("res://data/config/plate_appearance_config.json")
	_schema = _json(Catalog.TEST_SCHEMA)
	_test_controls_and_replay()
	_test_new_seeds_and_safety()
	_test_batch()
	quit(1 if _failures > 0 else 0)


func _test_controls_and_replay() -> void:
	var game := Auto.new()
	var previous_first: String = _home.starter_id(_home.batting_order()[0])
	_check(_home.move_batter(0, 1), "Could not edit the home lineup.")
	_check(_start(game, 725), "Could not start a seeded match.")
	var order: PackedStringArray = game.team_state(HOME)["batting_order"]
	_check(order[1] == previous_first and _home.move_batter(1, 0)
		and order == game.team_state(HOME)["batting_order"], "Home lineup snapshot is wrong.")

	var replay := Auto.new()
	_home.move_batter(0, 1)
	_check(_start(replay, 725) and replay.finish_match(), "Could not fast-finish seeded replay.")
	_home.move_batter(1, 0)
	_check(game.next_at_bat() and game.plate_appearances == 1, "Manual step failed.")
	_check(game.auto_play() and not game.auto_play() and not _start(game, 900)
		and not game.next_at_bat() and game.tick(), "Auto guard or timer tick failed.")
	_check(game.pause() and not game.pause() and not game.tick() and game.plate_appearances == 2,
		"Pause did not stop progress.")
	_check(game.set_speed(1) and is_equal_approx(game.tick_seconds(), 0.7)
		and game.set_speed(2) and is_equal_approx(game.tick_seconds(), 0.35)
		and game.set_speed(4) and is_equal_approx(game.tick_seconds(), 0.175)
		and not game.set_speed(3), "Speed multipliers are wrong.")
	_check(game.resume() and not game.resume(), "Resume did not restore auto mode.")
	while game.phase == Auto.Phase.AUTO:
		game.tick()
	_check(game.phase == Auto.Phase.FINAL and game.result() == replay.result()
		and game.plate_appearances == replay.plate_appearances
		and game.team_state(AWAY) == replay.team_state(AWAY)
		and game.team_state(HOME) == replay.team_state(HOME)
		and game.recent_events() == replay.recent_events(), "Seeded modes diverged.")
	var count := game.plate_appearances
	_check(not game.tick() and not game.next_at_bat() and game.finish_match()
		and game.plate_appearances == count, "A completed match advanced again.")


func _test_new_seeds_and_safety() -> void:
	var game := Auto.new()
	_check(_start(game) and game.finish_match(), "First unseeded match failed.")
	var seed := game.match_seed
	var match_id: String = game.state()["match_id"]
	_check(_start(game) and game.match_seed != seed and game.state()["match_id"] != match_id
		and game.plate_appearances == 0 and game.recent_events().is_empty()
		and game.score(HOME) == 0 and game.score(AWAY) == 0, "New match did not clear the previous session.")

	var capped := Auto.new()
	var rules := _rules.duplicate(true)
	rules["test_defaults"]["max_plate_appearances"] = 1
	_check(capped.start_match(_home, _away, _catalog, rules, _probabilities, _schema, 15)
		and not capped.finish_match() and capped.phase == Auto.Phase.ERROR
		and capped.plate_appearances == 1 and capped.result().is_empty()
		and "Safety limit" in capped.error_text and not capped.next_at_bat(), "Safety limit produced a result.")

	var invalid := Auto.new()
	rules["test_defaults"]["max_plate_appearances"] = 0
	_check(not invalid.start_match(_home, _away, _catalog, rules, _probabilities, _schema)
		and invalid.phase == Auto.Phase.ERROR, "Invalid safety policy was accepted.")
	var all_outs := _probabilities.duplicate(true)
	for outcome in all_outs["base_probabilities"]:
		all_outs["base_probabilities"][outcome] = float(outcome == "out")
	_check(invalid.start_match(_home, _away, _catalog, _rules, all_outs, _schema, 15)
		and invalid.finish_match() and invalid.result() == "DRAW"
		and invalid.state()["inning"] == 12 and invalid.plate_appearances == 72, "Tied match did not finish.")


func _test_batch() -> void:
	var counts := {"WIN": 0, "LOSS": 0, "DRAW": 0}
	var min_appearances := 512
	var max_appearances := 0
	var extra_innings := 0
	var game := Auto.new()
	for index in 100:
		if not _start(game, 8000 + index) or not game.finish_match():
			_check(false, "Batch match failed with seed %d: %s" % [8000 + index, game.error_text])
			break
		var inning: int = game.state()["inning"]
		_check(inning >= 9 and inning <= 12 and game.plate_appearances <= 512, "Unexpected game length.")
		extra_innings += int(inning > 9)
		counts[game.result()] += 1
		min_appearances = mini(min_appearances, game.plate_appearances)
		max_appearances = maxi(max_appearances, game.plate_appearances)
		for side in [AWAY, HOME]:
			var club := game.team_state(side)
			var opponent := game.team_state(HOME if side == AWAY else AWAY)
			var runs := 0
			var hits := 0
			var home_runs := 0
			var appearances := 0
			for card_id in club["batting_order"]:
				var record: Dictionary = club["records"][card_id]
				runs += record["runs"]
				hits += record["hits"]
				home_runs += record["home_runs"]
				appearances += record["plate_appearances"]
				_check(record["hits"] <= record["at_bats"], "Hit count exceeds at bats.")
			var pitcher: Dictionary = opponent["records"][opponent["pitcher_id"]]
			_check(runs == game.score(side) and pitcher["runs_allowed"] == runs
				and pitcher["hits_allowed"] == hits and pitcher["home_runs_allowed"] == home_runs
				and pitcher["batters_faced"] == appearances, "Final score and player records diverged.")
	_check(counts["WIN"] > 0 and counts["LOSS"] > 0
		and counts["WIN"] + counts["LOSS"] + counts["DRAW"] == 100, "Batch results were incomplete.")
	print("100 matches (seeds 8000–8099): %s; extra innings: %d; plate appearances: %d–%d" % [
		counts, extra_innings, min_appearances, max_appearances
	])


func _start(game: Auto, seed: Variant = null) -> bool:
	return game.start_match(_home, _away, _catalog, _rules, _probabilities, _schema, seed)


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
