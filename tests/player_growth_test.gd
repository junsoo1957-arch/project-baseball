extends SceneTree

const Growth = preload("res://scripts/domain/player_growth.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Auto = preload("res://scripts/services/auto_match.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")
const Batch = preload("res://scripts/services/balance_batch.gd")
const EngineModel = preload("res://scripts/domain/plate_appearance_engine.gd")

class WriteFailureStore extends Store:
	var block := false

	func _rename(from: String, to: String) -> Error:
		if block and to.ends_with("/profile.json"):
			return ERR_CANT_CREATE
		return super._rename(from, to)

var _catalog := Catalog.new()
var _f := 0
var _rules: Dictionary
var _profile: Dictionary
var _schema: Dictionary


func _initialize() -> void:
	if not _catalog.load_files():
		printerr(_catalog.last_error)
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if args.size() == 3 and args[0] == "--verify-growth" and args[1].begins_with("user://test-growth-"):
		var restored := Store.new(_catalog, args[1])
		var ok := restored.open_profile()
		var card = restored.club.find_card(args[2]) if ok else null
		quit(0 if card != null and card.experience == 50 and card.level == 2
			and restored.snapshot()["matches"]["completed"] == 1 else 1)
		return
	_rules = _json("res://data/config/match_config.json")
	_profile = _json("res://data/config/plate_appearance_config.json")
	_schema = _json(Catalog.TEST_SCHEMA)
	var directory := "user://test-growth-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var store := WriteFailureStore.new(_catalog, directory)
	if not store.open_profile() or store.growth == null:
		printerr("Growth fixture could not load.")
		quit(1)
		return
	_test_model(store.growth)
	_test_transactions(store, directory)
	_test_performance(store.growth, 500 if "--full" in OS.get_cmdline_user_args() else 16)
	var path := ProjectSettings.globalize_path(directory)
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
	if _f == 0:
		print("Card growth, training and completed match atomicity passed.")
	quit(1 if _f > 0 else 0)


func _test_model(model: Growth) -> void:
	_check(model.threshold(1) == 0 and model.threshold(2) == 40
		and model.threshold(3) == 100 and model.progress(1, 20)["fraction"] == 0.5,
		"Threshold or progress is wrong.")
	var gain := model.grant(1, 39, 121)
	_check(gain["level"] == 3 and gain["experience"] == 160, "Multiple level advancement failed.")
	_check(model.grant(1, 0, 10000)["level"] == 10 and model.grant(15, 1, 20)["level"] == 15,
		"Level cap or legacy level retention failed.")
	var batter := {"role": "batter", "skills": {"contact": 99, "power": 60, "discipline": 50}}
	var pitcher := {"role": "pitcher", "skills": {"velocity": 70, "control": 60, "stamina": 50}}
	_check(model.effective_skills(batter, 10) == {"contact": 100, "power": 63, "discipline": 53}
		and batter["skills"]["contact"] == 99
		and model.effective_skills(pitcher, 10) == {"velocity": 73, "control": 64, "stamina": 54},
		"Role-specific applied skills mutated the input or exceeded the cap.")
	var invalid := _json(Growth.CONFIG)
	invalid["test_defaults"]["levels_per_skill_point"]["batter"]["contact"] = 0
	_check(not Growth.new().configure(invalid, _schema), "Invalid growth interval accepted.")


func _test_transactions(store: WriteFailureStore, directory: String) -> void:
	var home := store.club
	var away := Loader.load_club(_catalog)
	var starter := home.find_card(home.starter_id("SS"))
	var bench := home.reserve_ids()
	var game := Auto.new(store.growth)
	_check(game.start_match(home, away, _catalog, _rules, _profile, _schema, 1711)
		and game.completed_home_participants().is_empty(), "Unfinished match offered experience.")
	# Change the lineup after kickoff; only the original lineup participates.
	var original := starter.card_instance_id
	var replacement := ""
	for id in bench:
		if home.find_card(id).player_id == "test-thorn":
			replacement = id
	_check(home.assign_starter("SS", replacement).is_empty() and game.finish_match(),
		"Could not finish the snapshot test match.")
	var participants := game.completed_home_participants()
	_check(participants.size() == 10 and original in participants and replacement not in participants,
		"Experience recipients did not use played snapshot cards.")
	var result := {
		"match_id": game.state()["match_id"], "opponent": away.club_name, "result": game.result(),
		"runs_for": game.score(Match.TeamSide.HOME), "runs_against": game.score(Match.TeamSide.AWAY),
	}
	var path := directory.path_join("profile.json")
	var old_disk := FileAccess.get_file_as_string(path)
	store.block = true
	_check(not store.record_result(result, participants) and starter.experience == 0
		and store.snapshot()["matches"]["completed"] == 0 and FileAccess.get_file_as_string(path) == old_disk,
		"Failed save partially awarded the match.")
	store.block = false
	_check(store.save_now() and store.record_result(result, participants), "Retry or duplicate submission failed.")
	_check(store.snapshot()["matches"]["completed"] == 1
		and store.match_awards(result["match_id"]).size() == participants.size(),
		"Match experience ledger or notices were incorrect.")
	for id in participants:
		_check(home.find_card(id).experience == 20, "Participant XP missing or duplicated.")
	for id in bench:
		_check(home.find_card(id).experience == 0, "Bench or duplicate card received XP.")
	store.block = true
	_check(not store.train_card(original) and starter.experience == 20 and starter.level == 1,
		"Failed training partially changed the card.")
	store.block = false
	_check(store.train_card(original) and starter.experience == 50 and starter.level == 2
		and home.find_card(replacement).experience == 0, "Training or independence failed.")
	var output: Array = []
	var exit_code := OS.execute(OS.get_executable_path(), ["--headless", "--path",
		ProjectSettings.globalize_path("res://"), "--script", "res://tests/player_growth_test.gd",
		"--", "--verify-growth", directory, original], output, true)
	_check(exit_code == 0, "A fresh process could not restore training: %s" % str(output))
	var reopened := Store.new(_catalog, directory)
	_check(reopened.open_profile() and reopened.club.find_card(original).level == 2
		and reopened.club.find_card(original).experience == 50
		and reopened.snapshot()["matches"]["completed"] == 1
		and reopened.record_result(result, participants)
		and reopened.club.find_card(original).experience == 50, "Growth did not restore or deduplicate.")
	reopened.club.find_card(original).level = 10
	_check(not reopened.train_card(original), "A max-level card was trainable.")


func _test_performance(model: Growth, count: int) -> void:
	var trained := Loader.load_club(_catalog)
	var opponent := Loader.load_club(_catalog)
	opponent.club_id = "comparison"
	var card_id := trained.starter_id("SS")
	var game := Auto.new(model)
	_check(game.start_match(trained, opponent, _catalog, _rules, _profile, _schema, 1812), "Baseline setup failed.")
	var base := game.player_skills(card_id)
	var pitcher := game.player_skills(game.team_state(Match.TeamSide.AWAY)["pitcher_id"])
	trained.find_card(card_id).level = 4
	_check(game.player_skills(card_id) == base, "Mid-game growth changed the captured abilities.")
	var next := Auto.new(model)
	_check(next.start_match(trained, opponent, _catalog, _rules, _profile, _schema, 1812), "Grown setup failed.")
	var applied := next.player_skills(card_id)
	var engine := EngineModel.new()
	_check(engine.configure(_profile, _schema), "Probability fixture invalid.")
	_check(applied["contact"] == base["contact"] + 1
		and engine.probabilities(applied, pitcher, 0, 0) != engine.probabilities(base, pitcher, 0, 0),
		"Growth did not affect the probability input.")
	# Same clubs, lineup and seeds. Repeat once per orientation before and after development.
	for side in ["home", "away"]:
		var inputs := [trained, opponent, _catalog, _rules, _profile, _schema] \
			if side == "home" else [opponent, trained, _catalog, _rules, _profile, _schema]
		var before := Batch.new(inputs, count, 71000, model)
		for id in trained.card_ids():
			trained.find_card(id).level = 1
		for index in count:
			before.step()
		var after := Batch.new(inputs, count, 71000, model)
		for id in trained.card_ids():
			trained.find_card(id).level = 4
		for index in count:
			after.step()
		var initial := before.summary()
		var developed := after.summary()
		_check(initial["abnormal"] == 0 and developed["abnormal"] == 0, "A growth comparison match failed.")
		var metric: String = side + "_wins"
		print("Growth %s, %d paired seeds: wins %d → %d; runs %.3f → %.3f; RA9 %.3f → %.3f" % [
			side, count, initial[metric], developed[metric], initial[side]["avg_runs"],
			developed[side]["avg_runs"], initial[side]["ra9"], developed[side]["ra9"]])


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _check(condition: bool, message: String) -> void:
	if not condition:
		_f += 1
		printerr(message)
