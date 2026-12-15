extends SceneTree

const Store = preload("res://scripts/infrastructure/career_store.gd")
const Tournament = preload("res://scripts/domain/career_tournament.gd")
const Setup = preload("res://scripts/services/career_setup.gd")
const AutoMatch = preload("res://scripts/services/auto_match.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const OLD_SAVE := "res://tests/fixtures/pb_career_002/completed.json"
const PLAYER := {"name": "정하준", "number": 11, "position": "SS", "throws": "R", "bats": "R",
	"appearance": "burgundy", "talent": "balanced", "background": "unknown", "goal": "team"}
var _failures := 0
var _base: String


class FailingStore extends Store:
	var fail_writes := false

	func _rename(from: String, to: String) -> Error:
		return ERR_CANT_CREATE if fail_writes and to.ends_with(FILE) else super._rename(from, to)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_base = "user://career-tournament-" + Crypto.new().generate_random_bytes(10).hex_encode()
	_run_schedule("SS")
	_run_schedule("SP")
	_migration()
	var settings := Tournament.settings()
	_check(Tournament.tag(0, 0, 0, false, true, settings) == "no_appearance", "no appearance branch")
	_check(Tournament.tag(4, 0, 0, false, true, settings) == "insufficient", "missing at-bats branch")
	_check(Tournament.tag(10, 10, 0, false, true, settings) == "uncertain", "low actual performance")
	_check(Tournament.tag(10, 10, 2, false, true, settings) == "competitive", "competitive actual performance")
	_check(Tournament.tag(10, 10, 4, false, true, settings) == "strong", "strong actual performance")
	print("PB-CAREER-003 failures=%d" % _failures)
	quit(int(_failures > 0))


func _run_schedule(position: String) -> void:
	var directory := _base.path_join(position)
	var store := FailingStore.new(directory)
	store.open()
	_check(store.opening_step(true) and store.register_athlete(PLAYER.merged({"position": position}, true)), "register")
	_check(store.train("rest") and store.prepare_match() and _day(store) == 1, "D0 to D1")
	_check(store.fixture_key().is_empty(), "no start before Joker decision")
	_choice(store, "joker", "rival")
	var one := _actual_result(store)
	_check(store.complete_match(one) and not store.complete_match(one), "D1 result exactly once")
	_check(store.next_training() and _day(store) == 2 and not store.prepare_match(), "D2 training required")
	_check(store.train("rest") and not store.train("rest") and store.prepare_match() and _day(store) == 3, "D2 to D3")
	_choice(store, "phantom", "respect")
	_check(not store.complete_match(one), "stale D1 receipt rejected on D3")
	_check(store.complete_match(_actual_result(store)) and store.next_training() and _day(store) == 4, "D3 to D4")
	_check(not store.train("rest"), "D4 requires recorded Encore encounter")
	_choice(store, "encore", "identity")
	_check(store.train("rest") and store.prepare_match() and _day(store) == 5, "D4 to D5")
	var reopened := Store.new(directory)
	reopened.open()
	_check(_day(reopened) == 5 and reopened.state() == store.state(), "reload preserves D4 choice and training")
	_check(not store.prepare_match() and store.train("rest") and store.prepare_match() and _day(store) == 6,
		"D5 training required before final")
	var third := _actual_result(store)
	store.fail_writes = true
	_check(not store.complete_match(third) and not store.state()["tournament"].has("evaluation")
		and store.state()["progress"]["games"] == 2, "failed finalization applies neither reward nor report")
	store.fail_writes = false
	_check(store.complete_match(third) and not store.enter_draft_wait(), "D6 result and report settle before D7")
	var frozen: Dictionary = store.state()["tournament"]["evaluation"]
	_choice(store, "closing", "accept")
	_check(store.enter_draft_wait() and _day(store) == 7, "D7 waiting")
	_check(not store.train("rest") and not store.complete_match(third) and not store.next_training(), "D7 boundary")
	reopened.open()
	var profile := reopened.state()
	var schedule: Dictionary = profile["tournament"]
	_check(schedule["matches"].size() == 3 and schedule["training_days"].size() == 4
		and schedule["choices"].size() == 4 and schedule["evaluation"] == frozen, "three real results and fixed assessment")
	_check(frozen["recorded_games"] == 3 and frozen["denominator"] > 0 and profile["progress"]["games"] == 3,
		"role-specific sample comes from three games")
	_check(profile["athlete"]["goal"] == PLAYER["goal"] and not profile.has("relationship"), "choices have no relationship or goal side-effect")
	print(position, " · days 0–7 · ", frozen)


func _choice(store: FailingStore, scene: String, id: String) -> void:
	var before := store.state()
	_check(store.pending_dialogue() == scene and not store.choose_dialogue(scene, "unknown"), "valid choice gate")
	store.fail_writes = true
	_check(not store.choose_dialogue(scene, id) and store.state() == before, "choice save failure leaves checkpoint")
	store.fail_writes = false
	_check(store.choose_dialogue(scene, id) and not store.choose_dialogue(scene, id), "choice recorded once")
	var after := store.state()
	for key in ["athlete", "skills", "condition", "xp", "progress"]:
		_check(before[key] == after[key], "choice did not alter " + key)


func _migration() -> void:
	var directory := _base.path_join("migrated")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var file := directory.path_join(Store.FILE)
	var source := FileAccess.get_file_as_string(OLD_SAVE)
	FileAccess.open(file, FileAccess.WRITE).store_string(source)
	var old: Dictionary = JSON.parse_string(source)
	var store := Store.new(directory)
	store.open()
	var profile := store.state()
	_check(FileAccess.get_file_as_string(file) == source, "legacy load does not rewrite source")
	_check(profile.get("version") == Store.VERSION and profile.get("athlete") == old["athlete"]
		and profile.get("progress") == old["progress"], "v2 totals and card retained")
	var schedule: Dictionary = profile["tournament"]
	_check(schedule["matches"]["1"]["imported"] and schedule["matches"]["1"]["record"] == old["result"]["record"]
		and schedule["previous_games"] == int(old["progress"]["games"]) - 1, "only available real receipt imported")
	_check(store.next_training() and store.train("rest") and store.prepare_match(), "v2 can advance to D3")
	var ready := Store.new(directory)
	ready.open()
	_check(_day(ready) == 3 and ready.pending_dialogue() == "phantom", "migrated story resumes without invented Joker choice")


func _actual_result(store: Store) -> Dictionary:
	var roster := Setup.fixture(store.state())
	var game := AutoMatch.new()
	_check(game.start_match(roster["home"], roster["away"], roster["catalog"],
		_json("res://data/config/match_config.json"), _json("res://data/config/plate_appearance_config.json"),
		_json(Catalog.TEST_SCHEMA), store.fixture_seed()) and game.finish_match(), "existing engine fixture ends")
	var recorded: Dictionary = game.team_state(Match.TeamSide.HOME)["records"][roster["card_id"]]
	var summary := {}
	for key in Store.RECORD_KEYS:
		summary[key] = int(recorded.get(key, 0))
	return {"fixture": store.fixture_key(), "match_id": game.state()["match_id"], "result": game.result(),
		"runs_for": game.score(Match.TeamSide.HOME), "runs_against": game.score(Match.TeamSide.AWAY), "record": summary}


func _day(store: Store) -> int:
	return int(store.state()["tournament"]["day"])


func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: " + message)
		_failures += 1
