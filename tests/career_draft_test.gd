extends SceneTree

const Store = preload("res://scripts/infrastructure/career_store.gd")
const Draft = preload("res://scripts/domain/career_draft.gd")
const Setup = preload("res://scripts/services/career_setup.gd")
const AutoMatch = preload("res://scripts/services/auto_match.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const BUILD32 := "res://tests/fixtures/pb_integration_012/draft_ready.json"

var _base := "user://career-draft-" + Crypto.new().generate_random_bytes(7).hex_encode()
var _failures := 0


class FixtureStore extends Store:
	var reject_primary := false
	var seed_override := -1

	func _rename(from: String, to: String) -> Error:
		return ERR_CANT_CREATE if reject_primary and to.ends_with(Store.FILE) else super._rename(from, to)

	func _save(next: Dictionary, mirror_draft := false) -> bool:
		if seed_override >= 0 and next["stage"] == "training" and int(next["tournament"]["day"]) == 0:
			next["seed"] = seed_override
		return super._save(next, mirror_draft)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(Draft.valid_rules(Draft.rules()), "review JSON covers every legal position")
	_check(Draft.choose_club(Draft.rules(), "SP", 8, 0) != Draft.choose_club(Draft.rules(), "SP", 9, 0),
		"pitcher position can match distinct existing clubs")
	_contract_and_recovery()
	_decline_and_retry()
	_draft_from_real_games("SS", 34, false)
	_draft_from_real_games("SP", 32, true)
	print("PB-CAREER-004 failures=%d" % _failures)
	quit(int(_failures > 0))


func _contract_and_recovery() -> void:
	var store := _from_build32("contract")
	var original := store.state()
	_check(original.get("version") == Store.VERSION and original.get("stage") == "draft_wait", "migrate Build 32 D7")
	_check(not store.begin_pro_welcome() and not store.answer_offer("unknown", true), "EP.08 blocked until contract")
	store.reject_primary = true
	_check(not store.resolve_draft() and store.state() == original, "failed draft does not expose a selection")
	store.reject_primary = false
	if not _check(store.resolve_draft(), "actual three-game line meets draft threshold: " + store.status):
		return
	var picked := store.state()
	var proposal: Dictionary = picked["draft"]["offers"]["0"]
	_check(picked["draft"]["assessment"]["success"] == 3 and proposal["club_id"] == "league-silver", "real evaluation and position fit")
	store.open()
	_check(store.state() == picked and not store.resolve_draft(), "relaunch never rerolls draft or terms")
	store.reject_primary = true
	_check(not store.answer_offer(proposal["id"], true) and store.state() == picked, "failed signing is atomic")
	store.open()
	_check(store.state() == picked and not store.begin_pro_welcome(), "failed signing cannot open EP.08 after restart")
	store.reject_primary = false
	if not _check(store.answer_offer(proposal["id"], true), "valid offer commits"):
		return
	var signed := store.state()
	var draft: Dictionary = signed["draft"]
	_check(draft["contract"]["offer_id"] == proposal["id"] and draft["membership"]["athlete_id"] == original["athlete"]["id"]
		and draft["signing_payment"]["status"] == "pending_policy", "contract, membership and one unpaid reservation")
	_check(not store.answer_offer(proposal["id"], true) and not store.start_tryout(), "signed states reject repeat or retry")
	_check(store.begin_pro_welcome() and store.advance_pro_welcome(), "welcome and uniform steps save")
	store.open()
	_check(store.state().get("stage") == "pro_welcome" and store.state()["draft"]["welcome_page"] == 1, "welcome resumes at exact page")
	_check(store.advance_pro_welcome() and store.advance_pro_welcome() and not store.advance_pro_welcome(), "enter pro home once")
	var final := store.state()
	var corrupted := FileAccess.open(store._path(Store.FILE), FileAccess.WRITE)
	corrupted.store_string("{invalid")
	corrupted.close()
	store.open()
	_check(store.state() == final and not store.answer_offer(proposal["id"], true), "recovery cannot resurrect resolved proposal")
	for key in ["athlete", "skills", "tournament", "progress", "result", "xp"]:
		_check(final[key] == original[key], "preserved data: " + key)
	_check(final["draft"]["signing_payment"] == draft["signing_payment"] and final["draft"]["contract"] == draft["contract"],
		"welcome and recovery cannot create another payment or contract")


func _decline_and_retry() -> void:
	for reject in [true, false]:
		var store := _from_build32("decline" if reject else "expiry")
		if not _check(store.resolve_draft(), "draft for alternative path: " + store.status):
			return
		var draft: Dictionary = store.state()["draft"]
		var id: String = draft["offers"]["0"]["id"]
		if reject:
			_check(store.answer_offer(id, false), "explicit refusal")
		else:
			_check(store.wait_on_offer(id), "review advances one in-game day")
			store.open()
			_check(store.state()["stage"] == "draft_result" and store.wait_on_offer(id), "reopened offer expires on displayed day")
		store.open()
		_check(store.state()["stage"] == "draft_retry" and not store.answer_offer(id, true)
			and not store.begin_pro_welcome() and not store.resolve_draft(), "closed offer remains closed")
		_tryout(store)
		var state := store.state()
		var trial: Dictionary = state["draft"]["attempts"]["1"]
		_check(trial.has("receipt") and state["draft"]["assessment"] == draft["assessment"]
			and state["draft"]["selected_club"] == draft["selected_club"], "retry adds a new actual result and keeps original D7 selection")
		for iteration in range(6):
			if store.state()["stage"] != "draft_retry":
				break
			_tryout(store)
		draft = store.state()["draft"]
		if _check(store.state()["stage"] == "draft_result", "new offer comes from a qualifying actual tryout"):
			var new_offer: Dictionary = draft["offers"][str(int(draft["attempt"]))]
			_check(new_offer["id"] != id and new_offer["source"] == "tryout" and not store.answer_offer(id, true)
				and store.answer_offer(new_offer["id"], true), "accept only the new real offer")


func _tryout(store: FixtureStore) -> void:
	if not _check(store.start_tryout(), "retry schedules another game day"):
		return
	var fixture := store.fixture_key()
	var seed := store.fixture_seed()
	store.open()
	_check(fixture == store.fixture_key() and seed == store.fixture_seed(), "tryout fixture and seed survive restart")
	var receipt := _actual_result(store)
	store.reject_primary = true
	_check(not store.complete_match(receipt) and store.fixture_key() == fixture, "failed tryout settlement keeps pending fixture")
	store.reject_primary = false
	_check(store.complete_match(receipt) and not store.complete_match(receipt), "real tryout settles only once")
	print("Tryout record ", store.state()["draft"]["attempts"][str(int(store.state()["draft"]["attempt"]))]["assessment"],
		" -> ", store.state()["stage"])


func _draft_from_real_games(position: String, seed: int, expected_selected: bool) -> void:
	var athlete: Dictionary = _json(BUILD32)["athlete"].duplicate()
	athlete.erase("id")
	athlete["position"] = position
	var store := FixtureStore.new(_base.path_join("real-" + position))
	store.seed_override = seed
	store.open()
	if not _check(store.opening_step(true) and store.register_athlete(athlete), "new athlete"):
		return
	_check(store.train("rest") and store.prepare_match() and store.choose_dialogue("joker", "rival"), "first real fixture")
	_check(store.complete_match(_actual_result(store)) and store.next_training(), "D1 complete")
	_check(store.train("rest") and store.prepare_match() and store.choose_dialogue("phantom", "respect"), "second real fixture")
	_check(store.complete_match(_actual_result(store)) and store.next_training(), "D3 complete")
	_check(store.choose_dialogue("encore", "identity") and store.train("rest") and store.prepare_match()
		and store.train("rest") and store.prepare_match(), "D4 and D5 completed")
	if not _check(store.complete_match(_actual_result(store)) and store.choose_dialogue("closing", "accept")
			and store.enter_draft_wait() and store.resolve_draft(), "real three-game evaluation: " + store.status):
		return
	var state := store.state()
	var draft: Dictionary = state["draft"]
	print("Real fixtures position=", position, " seed=", seed, " evaluation=", draft["assessment"], " -> ", state["stage"])
	_check((state["stage"] == "draft_result") == expected_selected, "stable position-specific draft decision")
	if not expected_selected:
		_check(draft["selected_club"].is_empty() and draft["offers"].is_empty()
			and not store.begin_pro_welcome(), "real below-threshold player remains unpicked")
		_tryout(store)
	else:
		_check(draft["assessment"]["denominator"] == state["progress"]["totals"]["batters_faced"]
			and draft["assessment"]["success"] == state["progress"]["totals"]["strikeouts"], "pitcher assessed from real pitching record")


func _from_build32(name: String) -> FixtureStore:
	var directory := _base.path_join(name)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var file := FileAccess.open(directory.path_join(Store.FILE), FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(BUILD32))
	file.close()
	var store := FixtureStore.new(directory)
	store.open()
	return store


func _actual_result(store: Store) -> Dictionary:
	var roster := Setup.fixture(store.state())
	var game := AutoMatch.new()
	_check(game.start_match(roster["home"], roster["away"], roster["catalog"],
		_json("res://data/config/match_config.json"), _json("res://data/config/plate_appearance_config.json"),
		_json(Catalog.TEST_SCHEMA), store.fixture_seed()) and game.finish_match(), "actual match engine fixture")
	var recorded: Dictionary = game.team_state(Match.TeamSide.HOME)["records"][roster["card_id"]]
	var summary := {}
	for key in Store.RECORD_KEYS:
		summary[key] = int(recorded.get(key, 0))
	return {"fixture": store.fixture_key(), "match_id": game.state()["match_id"], "result": game.result(),
		"runs_for": game.score(Match.TeamSide.HOME), "runs_against": game.score(Match.TeamSide.AWAY), "record": summary}


func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _check(ok: bool, message: String) -> bool:
	if not ok:
		printerr("FAIL: " + message)
		_failures += 1
	return ok
