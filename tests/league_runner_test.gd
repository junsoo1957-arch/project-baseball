extends SceneTree
const Runner = preload("res://scripts/services/league_runner.gd")
const Season = preload("res://scripts/domain/league_season.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")
var failures := 0
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr(label)
func load_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
func _initialize() -> void:
	var catalog := Catalog.new()
	if not catalog.load_files():
		quit(1)
		return
	var user := Loader.load_club(catalog)
	if user == null:
		quit(1)
		return
	var season := Runner.new_default_season("test-season-1", user)
	if season == null:
		quit(1)
		return
	check(season.fixtures().size() == 90, "90 fixtures")
	var rules := load_json("res://data/config/match_config.json")
	var probs := load_json("res://data/config/plate_appearance_config.json")
	var schema := load_json(Catalog.TEST_SCHEMA)
	var runner := Runner.new()
	if not runner.setup(season, user, catalog, rules, probs, schema):
		printerr(runner.last_error)
		quit(1)
		return
	check(runner.play_day().size() == 3, "first day")
	var copy := Season.new()
	var snapshot: Variant = JSON.parse_string(JSON.stringify(season.export_data()))
	if not copy.restore(snapshot):
		printerr("restore failed")
		quit(1)
		return
	var resumed := Runner.new()
	if not resumed.setup(copy, user, catalog, rules, probs, schema):
		quit(1)
		return
	var a := runner.play_next()
	var b := resumed.play_next()
	check(not a.is_empty() and not b.is_empty() and a.get("home_score") == b.get("home_score") and a.get("away_score") == b.get("away_score"), "resumed deterministic scores")
	check(season.player_records() == copy.player_records(), "resumed records")
	while not season.is_complete():
		if runner.play_next().is_empty():
			check(false, runner.last_error)
			break
	check(season.is_complete(), "complete season")
	var wins := 0
	var losses := 0
	var draws := 0
	for row in season.standings():
		check(row["games"] == 30, "30 games per club")
		wins += row["wins"]
		losses += row["losses"]
		draws += row["draws"]
	check(wins == losses and wins + losses + draws == 180, "league totals")
	check(runner.play_next().is_empty(), "cannot play after season")
	print("League runner failures: ", failures)
	quit(0 if failures == 0 else 1)
