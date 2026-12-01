extends SceneTree
## Headless report generator. --full runs the development sample.

const Batch = preload("res://scripts/services/balance_batch.gd")
const Club = preload("res://scripts/domain/club.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")
const SCENARIOS := {
	"equal": ["", ""], "strength": ["all", "all"],
	"contact": ["contact", "contact"], "power": ["power", "power"],
	"discipline": ["discipline", "discipline"], "velocity": ["velocity", "velocity"],
	"control": ["control", "control"], "extremes": ["mixed", "mixed"],
}
const METRICS := {
	"strength": ["avg_runs", "ra9"], "contact": ["avg", "k_rate"], "power": ["slg", "avg_hr"],
	"discipline": ["obp", "bb_rate"], "velocity": ["pitching_k_rate", "pitching_hit_rate"],
	"control": ["ra9", "pitching_hit_rate", "pitching_bb_rate"],
}

var _rules: Dictionary
var _probabilities: Dictionary
var _schema: Dictionary
var _source: Dictionary


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var full := "--full" in args
	_rules = _json("res://data/config/match_config.json")
	_probabilities = _json("res://data/config/plate_appearance_config.json")
	_schema = _json(Catalog.TEST_SCHEMA)
	_source = _json(Catalog.TEST_PLAYERS)
	var report := {"godot": Engine.get_version_info()["string"], "scenarios": {},
		"first_seed": 90000, "settings": _probabilities, "rules": _rules}
	var failures := 0
	for name in SCENARIOS:
		var total := 40 if name == "equal" else (800 if full else 24)
		var pair := _pair(SCENARIOS[name][0], SCENARIOS[name][1], name == "extremes")
		if pair.is_empty():
			printerr("Could not build scenario: " + name)
			quit(1)
			return
		var home := Batch.new(pair, total / 2, 90000)
		var reversed := pair.duplicate()
		reversed[0] = pair[1]
		reversed[1] = pair[0]
		var away := Batch.new(reversed, total / 2, 90000)
		for index in total / 2:
			home.step()
			away.step()
		var entry := {"high_home": home.summary(), "high_away": away.summary()}
		if name == "equal":
			# Equal skills make either orientation equivalent for a given seed.
			# Use a distinct seed per game for the aggregate prevalence estimates.
			var baseline_count := 10000 if full else 40
			var all_games := Batch.new(pair, baseline_count, 91000)
			for index in baseline_count:
				all_games.step()
			entry["baseline"] = all_games.summary()
			failures += all_games.errors.size()
		failures += home.errors.size() + away.errors.size()
		if METRICS.has(name):
			var deltas: Dictionary = {}
			for metric in METRICS[name]:
				deltas[metric] = (entry["high_home"]["home"][metric] - entry["high_home"]["away"][metric]
					+ entry["high_away"]["away"][metric] - entry["high_away"]["home"][metric]) / 2.0
			entry["high_minus_low"] = deltas
			if not _expected_direction(name, deltas):
				failures += 1
				printerr("Unexpected skill performance: %s %s" % [name, deltas])
		report["scenarios"][name] = entry
		print("%s: %d paired games, %d errors" % [name, total, home.errors.size() + away.errors.size()])
	# Verify the same seeds produce the same totals and wins on a fresh batch.
	var equal_pair := _pair("", "", false)
	if equal_pair.is_empty():
		quit(1)
		return
	var sample := Batch.new(equal_pair, 12, 90000)
	var replay := Batch.new(equal_pair, 12, 90000)
	for index in 12:
		sample.step()
		replay.step()
	for metric in ["overall", "home", "away", "home_wins", "away_wins", "draws"]:
		if sample.summary()[metric] != replay.summary()[metric]:
			failures += 1
			printerr("Reproducibility failure: " + metric)
	var failure_inputs := equal_pair.duplicate()
	var capped_rules := _rules.duplicate(true)
	capped_rules["test_defaults"]["max_plate_appearances"] = 1
	failure_inputs[3] = capped_rules
	var capped := Batch.new(failure_inputs, 2, 42)
	capped.step()
	capped.step()
	var failed := capped.summary()
	if failed["normal"] != 0 or failed["abnormal"] != 2 \
			or failed["errors"][0]["seed"] != 42 or failed["errors"][1]["seed"] != 43 \
			or failed["errors"][0]["state"]["inning"] != 1 \
			or not failed["errors"][0]["reason"].contains("Safety limit"):
		failures += 1
		printerr("Safety errors were not isolated and recorded with their seeds.")
	report["baseline_first_seed"] = 91000
	report["failures"] = failures
	for arg in args:
		if arg.begins_with("--output="):
			var file := FileAccess.open(arg.trim_prefix("--output="), FileAccess.WRITE)
			if file == null:
				printerr("Could not write the report.")
				quit(1)
				return
			file.store_string(JSON.stringify(report, "\t") + "\n")
	quit(1 if failures > 0 else 0)


func _expected_direction(name: String, deltas: Dictionary) -> bool:
	match name:
		"strength": return deltas["avg_runs"] > 0 and deltas["ra9"] < 0
		"contact": return deltas["avg"] > 0 and deltas["k_rate"] < 0
		"power": return deltas["slg"] > 0 and deltas["avg_hr"] > 0
		"discipline": return deltas["obp"] > 0 and deltas["bb_rate"] > 0
		"velocity": return deltas["pitching_k_rate"] > 0 and deltas["pitching_hit_rate"] < 0
		"control": return deltas["ra9"] < 0 and deltas["pitching_hit_rate"] < 0 and deltas["pitching_bb_rate"] < 0
	return true


func _pair(high_skill: String, low_skill: String, extreme: bool) -> Array:
	var data := {"schema_version": 1, "players": []}
	var catalog := Catalog.new()
	var template_catalog := Catalog.new()
	if not template_catalog.load_data(_source, _schema):
		return []
	var template := Loader.load_club(template_catalog)
	if template == null:
		return []
	for index in 2:
		var fields := high_skill if index == 0 else low_skill
		var level := 80 if index == 0 else 20
		for entry in _source["players"]:
			var player: Dictionary = entry.duplicate(true)
			player["player_id"] = "%d-%s" % [index, entry["player_id"]]
			var skill_index := 0
			for skill in player["skills"]:
				var value := 50
				if extreme:
					value = 100 if (index + skill_index) % 2 == 0 else 1
				elif fields == "all" or fields == skill:
					value = level
				player["skills"][skill] = value
				skill_index += 1
			data["players"].append(player)
	if not catalog.load_data(data, _schema):
		return []
	var order := template.batting_order()
	var clubs: Array = []
	for index in 2:
		var club := Club.new("balance-%d" % index, "Profile %d" % index, order, template.pitcher_position)
		for position in order + PackedStringArray([template.pitcher_position]):
			var card := template.find_card(template.starter_id(position))
			var player_id := "%d-%s" % [index, card.player_id]
			var copy := catalog.create_card(player_id)
			if not club.register_card(copy, catalog.find_player(player_id)) \
					or not club.assign_starter(position, copy.card_instance_id).is_empty():
				return []
		clubs.append(club)
	return clubs + [catalog, _rules, _probabilities, _schema]


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
