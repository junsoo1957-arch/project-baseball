extends SceneTree

const Tactics = preload("res://scripts/domain/offense_tactics.gd")
const Growth = preload("res://scripts/domain/player_growth.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")
const Batch = preload("res://scripts/services/balance_batch.gd")

const PAIRS := [["balanced", "balanced"], ["contact", "balanced"],
	["power", "balanced"], ["contact", "power"]]
const ROSTERS := ["equal", "contact_roster", "power_roster", "balanced_roster", "high_first", "low_first"]
const FIRST_SEED := 131000


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var full := "--full" in args
	var pair_filter := -1
	var output := ""
	for arg in args:
		if arg.begins_with("--pair="):
			pair_filter = int(arg.trim_prefix("--pair="))
		elif arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	var tactics := Tactics.new()
	var growth := Growth.new()
	var schema := _json(Catalog.TEST_SCHEMA)
	var rules := _json("res://data/config/match_config.json")
	var probability := _json("res://data/config/plate_appearance_config.json")
	if not tactics.configure(_json(Tactics.CONFIG)) or not growth.configure(_json(Growth.CONFIG), schema):
		printerr("Could not load tactics analysis settings.")
		quit(1)
		return

	var report: Array = []
	var failures := 0
	for pair_index in PAIRS.size():
		if pair_filter >= 0 and pair_filter != pair_index:
			continue
		var pair: Array = PAIRS[pair_index]
		for roster in ROSTERS:
			var catalog := _roster(roster, schema)
			if catalog == null:
				printerr("Failed to build " + roster)
				quit(1)
				return
			var left := Loader.load_club(catalog)
			var right := Loader.load_club(catalog)
			right.club_id = "right"
			if roster == "high_first" or roster == "low_first":
				var high := left if roster == "high_first" else right
				for id in high.card_ids():
					high.find_card(id).level = 6
			var count := 2000 if roster == "equal" else 300
			if not full:
				count = 8
			var left_home := Batch.new([left, right, catalog, rules, probability, schema],
				count, FIRST_SEED, growth, tactics, pair[0], pair[1])
			var left_away := Batch.new([right, left, catalog, rules, probability, schema],
				count, FIRST_SEED, growth, tactics, pair[1], pair[0])
			for index in count:
				left_home.step()
				left_away.step()
			var home := left_home.summary()
			var away := left_away.summary()
			failures += home["abnormal"] + away["abnormal"]
			report.append({"roster": roster, "pair": pair, "left_home": home, "left_away": away})
			print("%s / %s: %d + %d games, errors %d" % [roster, pair, count, count,
				home["abnormal"] + away["abnormal"]])

	if output != "":
		var file := FileAccess.open(output, FileAccess.WRITE)
		if file == null:
			printerr("Could not write analysis.")
			quit(1)
			return
		file.store_string(JSON.stringify({"seed": FIRST_SEED, "comparisons": report}, "\t") + "\n")
	quit(1 if failures else 0)


func _roster(roster: String, schema: Dictionary) -> Catalog:
	var data := _json(Catalog.TEST_PLAYERS)
	var catalog := Catalog.new()
	if roster in ["equal", "contact_roster", "power_roster"]:
		for player in data["players"]:
			for skill in player["skills"]:
				player["skills"][skill] = 50
			if player["role"] == "batter" and roster == "contact_roster":
				player["skills"]["contact"] = 70
			elif player["role"] == "batter" and roster == "power_roster":
				player["skills"]["power"] = 70
	return catalog if catalog.load_data(data, schema) else null


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
