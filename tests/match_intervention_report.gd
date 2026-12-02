extends SceneTree

const Auto = preload("res://scripts/services/auto_match.gd")
const Practice = preload("res://scripts/domain/batting_practice.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")
const Economy = preload("res://scripts/domain/gold_economy.gd")

const SCENARIOS := ["auto", "semi_skip", "manual_low", "manual_mid", "manual_high", "manual_perfect_all", "semi_perfect_selective"]
const HOME := Match.TeamSide.HOME
const AWAY := Match.TeamSide.AWAY
var _catalog := Catalog.new()
var _economy := Economy.new()
var _rules: Dictionary
var _probabilities: Dictionary
var _schema: Dictionary
var _intervention: Dictionary
var _batting: Dictionary
var _home: Variant
var _away: Variant


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not _catalog.load_files() or not _economy.configure(_read(Economy.CONFIG), _read(Economy.IDLE_CONFIG)):
		quit(1)
		return
	_home = Loader.load_club(_catalog)
	_away = Loader.load_club(_catalog)
	_away.club_id = "away"
	_rules = _read("res://data/config/match_config.json")
	_probabilities = _read("res://data/config/plate_appearance_config.json")
	_schema = _read(Catalog.TEST_SCHEMA)
	_intervention = _read(Auto.INTERVENTION_CONFIG)
	_batting = _read(Practice.CONFIG)
	var args := OS.get_cmdline_user_args()
	var count := 250 if "--full" in args else 8
	var results: Dictionary = {}
	var baseline: Array[Dictionary] = []
	for scenario in SCENARIOS:
		var totals := {"wins": 0, "draws": 0, "runs": 0, "hits": 0, "at_bats": 0, "home_runs": 0,
			"gold": 0, "direct": 0, "swings": 0, "contacts": 0}
		var game := Auto.new()
		for index in count:
			var seed_value := 16000 + index
			if not _play(game, scenario, seed_value, totals):
				printerr("PB-016 failed: %s seed=%d %s" % [scenario, seed_value, game.error_text])
				quit(1)
				return
			var home := game.team_state(HOME)
			var away := game.team_state(AWAY)
			if scenario == "auto":
				baseline.append({"home": home, "away": away})
			elif scenario == "semi_skip" and baseline[index] != {"home": home, "away": away}:
				printerr("Semi-auto changed an automatic scorebook at seed %d." % seed_value)
				quit(1)
				return
			totals["wins"] += int(game.result() == "WIN")
			totals["draws"] += int(game.result() == "DRAW")
			totals["runs"] += game.score(HOME)
			totals["gold"] += _economy.match_gold(game.result())
			for id in home["batting_order"]:
				var record: Dictionary = home["records"][id]
				totals["hits"] += record["hits"]
				totals["at_bats"] += record["at_bats"]
				totals["home_runs"] += record["home_runs"]
		results[scenario] = {
			"games": count, "wins": totals["wins"], "draws": totals["draws"],
			"runs_per_game": float(totals["runs"]) / count,
			"batting_average": float(totals["hits"]) / maxi(totals["at_bats"], 1),
			"home_runs_per_game": float(totals["home_runs"]) / count,
			"gold_per_game": float(totals["gold"]) / count,
			"direct_pa_per_game": float(totals["direct"]) / count,
			"contact_rate": float(totals["contacts"]) / maxi(totals["swings"], 1)
		}
		print("%s %s" % [scenario, JSON.stringify(results[scenario])])
	for arg in args:
		if arg.begins_with("--output="):
			var file := FileAccess.open(arg.trim_prefix("--output="), FileAccess.WRITE)
			if file == null or not file.store_string(JSON.stringify(results, "\t") + "\n"):
				quit(1)
				return
	quit()


func _play(game: Auto, scenario: String, seed_value: int, totals: Dictionary) -> bool:
	var mode := "auto" if scenario == "auto" else ("semi_auto" if scenario.begins_with("semi_") else "manual")
	if not game.start_match(_home, _away, _catalog, _rules, _probabilities, _schema, seed_value, mode, _intervention):
		return false
	if scenario == "auto":
		return game.finish_match()
	var input_rng := RandomNumberGenerator.new()
	input_rng.seed = seed_value ^ 87211
	while game.is_active():
		var offer := game.offer()
		if offer.is_empty():
			if not game.next_at_bat():
				return false
			continue
		if scenario == "semi_skip":
			if not game.continue_automatically():
				return false
			continue
		var request := game.begin_direct()
		var batting := Practice.new()
		if request.is_empty() or not batting.begin(_batting, request):
			return false
		var done := false
		for index in 64:
			if not batting.next_pitch():
				return false
			var arrival := batting.preparation() + float(batting.pitch["flight"])
			var offset := _swing_offset(scenario, batting, input_rng)
			if is_finite(offset):
				batting.swing(arrival + offset)
				totals["swings"] += 1
				totals["contacts"] += int(batting.last["kind"] in ["foul", "ball_in_play"])
			else:
				batting.advance(arrival + 1.0)
			if batting.result()["completed"]:
				done = true
				break
		if not done or not game.submit_direct(request["ticket"], batting.result()):
			return false
		totals["direct"] += 1
	return game.phase == Auto.Phase.FINAL


func _swing_offset(scenario: String, batting: Practice, rng: RandomNumberGenerator) -> float:
	if scenario == "manual_perfect_all":
		return 0.0
	var in_zone := batting.in_zone(batting.pitch["target"])
	var accuracy := 0.25
	var take_rate := 0.0
	match scenario:
		"manual_mid":
			accuracy = 0.55
			take_rate = 0.60
		"manual_high":
			accuracy = 0.85
			take_rate = 0.85
		"semi_perfect_selective":
			return 0.0 if in_zone else INF
	if not in_zone and rng.randf() < take_rate:
		return INF
	return 0.0 if rng.randf() < accuracy else rng.randf_range(-0.245, -0.145)


func _read(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
