extends SceneTree

const Store = preload("res://scripts/infrastructure/career_store.gd")
const Setup = preload("res://scripts/services/career_setup.gd")
const Pro = preload("res://scripts/domain/career_pro.gd")
const AutoMatch = preload("res://scripts/services/auto_match.gd")
const League = preload("res://scripts/services/career_league.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const BUILD32_PRO := "res://tests/fixtures/pb_career_004/pro_home.json"

var _base := "user://pro-career-tests-" + Crypto.new().generate_random_bytes(6).hex_encode()
var _failures := 0
var _receipt_id := 0


class FailingStore extends Store:
	var fail_primary := false

	func _rename(from: String, to: String) -> Error:
		return ERR_CANT_CREATE if fail_primary and to.ends_with(Store.FILE) else super._rename(from, to)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_progression()
	_live_matches()
	_pitcher_debut()
	_no_appearance()
	print("PB-CAREER-005 failures=%d" % _failures)
	quit(int(_failures > 0))


func _progression() -> void:
	var store := _load("progress")
	var before := store.state()
	if not _check(before.get("version") == Store.VERSION and before.get("pro", {}).get("roster") == "development", "v4 migration creates pro calendar"):
		return
	_check(not store.pro_teamwork("team", true) and not store.pro_ack_debut() and store.fixture_key().is_empty(), "initial story gates")
	_check(store.pro_plan("strength") and not store.pro_plan("recover"), "training plan recorded once")
	_prep(store)
	var first := _receipt(store, false, 4, 0, 0)
	store.fail_primary = true
	_check(not store.complete_match(first) and store.state()["pro"]["cycle"] == 0, "failed save creates no review, reward or result")
	store.open()
	_check(store.fixture_key() == first["fixture"], "restart resumes same pending fixture")
	store.fail_primary = false
	_check(store.complete_match(first) and not store.complete_match(first), "first real-result schema settles once")
	var pro := _pro(store)
	_check(pro["review"]["reason"] == "results" and pro["roster"] == "development" and pro["debut"].is_empty(),
		"weak performance holds athlete in repeatable development")
	_check(store.pro_teamwork("prove") and _pro(store)["encounter"].is_empty() and not store.pro_teamwork("team"),
		"public story does not fabricate a meeting")
	var before_meeting := _pro(store)
	_check(store.pro_teamwork("team", true) and not store.pro_teamwork("team", true), "scheduled educational meeting once")
	_check(_pro(store)["encounter"]["attended"] and _pro(store)["skills"] == before_meeting["skills"],
		"actual education encounter adds no performance or reward")
	for index in 18:
		if _pro(store)["roster"] == "regular":
			break
		_prep(store)
		_check(not store.fixture_key().contains(":first_team:"), "development and reserve can play evaluations")
		_check(store.complete_match(_receipt(store, false, 4, 4, 0)), "new strong evaluation")
		var now := _pro(store)
		_check(now["debut"].is_empty() and now["book"]["first_team"]["games"] == 0, "registration alone cannot debut")
	if not _check(_pro(store)["roster"] == "regular", "strong performance and competitor criteria permit a start"):
		return
	_prep(store)
	_check(store.fixture_key().contains(":first_team:"), "selection opens official competition")
	# A walk is an official appearance without an at-bat, even in a loss.
	var debut := _receipt(store, false, 1, 0, 1)
	_check(store.complete_match(debut), "loss with a walk produces official debut")
	var event: Dictionary = _pro(store)["debut"]
	_check(event["game"]["record"]["plate_appearances"] == 1 and event["game"]["record"]["at_bats"] == 0,
		"walk triggers a first plate appearance, with zero at-bats")
	_check(store.pro_ack_debut() and not store.pro_ack_debut(), "debut acknowledgement is idempotent")
	while _pro(store)["roster"] == "regular":
		_prep(store)
		if not _check(store.complete_match(_receipt(store, false, 4, 0, 0)), "new official review game"):
			return
	_check(_pro(store)["roster"] == "development" and _pro(store)["review"]["reason"] == "reassigned", "sustained poor official results reassign")
	var demoted := store.state()
	_prep(store)
	_check(store.fixture_key().contains(":evaluation:") and store.complete_match(_receipt(store, false, 4, 3, 0)),
		"evaluation resumes after demotion")
	var settled := store.state()
	_check(settled["pro"]["book"]["first_team"] == demoted["pro"]["book"]["first_team"], "evaluation cannot enter official totals")
	_check(settled["pro"]["debut"]["id"] == event["id"], "debut persists after reassigning")
	for key in ["athlete", "draft", "progress", "tournament", "skills", "xp"]:
		_check(settled[key] == before[key], "pro progression preserves " + key)
	var file := FileAccess.open(store._path(Store.FILE), FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	store.open()
	_check(store.state() == settled and not store.complete_match(debut), "backup recovery keeps record, contract and one debut")
	print("Scripted branches verified; development evaluation resumed at D", _pro(store)["day"])


func _live_matches() -> void:
	var store := _load("live")
	_check(store.pro_plan("balance"), "real game route starts after selecting a plan")
	var first := true
	var completed := 0
	for index in 14:
		_prep(store)
		var done: bool = _pro(store)["book"]["first_team"]["games"] > 0
		var direct: bool = first or (_pro(store)["roster"] == "regular" and not done)
		var row := _play(store, direct)
		if not _check(not row.is_empty() and store.complete_match(row), "actual career engine game saves: " + store.status + " | " + str(row)):
			return
		first = false
		completed += 1
		if not _pro(store)["debut"].is_empty():
			break
	_check(completed >= 3 and not _pro(store)["debut"].is_empty()
		and _pro(store)["book"]["first_team"]["appearances"] > 0, "actual games unlock and settle official debut")
	print("Real games=", completed, ", eval=", _pro(store)["book"]["evaluation"]["games"],
		", official=", _pro(store)["book"]["first_team"]["games"], ", roster=", _pro(store)["roster"])


func _pitcher_debut() -> void:
	var store := _load("pitcher", true)
	_check(_pro(store)["roster"] == "reserve" and _pro(store)["debut"].is_empty(),
		"exceptional amateur pitching earns immediate first-team reserve registration without official appearance")
	if not _check(store.pro_plan("recover"), "eligible pitcher profile"):
		return
	for index in 18:
		if _pro(store)["roster"] == "regular":
			break
		_prep(store)
		_check(store.complete_match(_receipt(store, true, 24, 12)), "pitching promotion uses batters faced and strikeouts")
	if not _check(_pro(store)["roster"] == "regular", "pitcher can earn first-team start: " + str(_pro(store)["review"])):
		return
	_prep(store)
	_check(store.complete_match(_receipt(store, true, 6, 0)), "pitcher can debut without getting an out")
	var debut: Dictionary = _pro(store)["debut"]
	_check(debut["game"]["record"]["outs_recorded"] == 0 and debut["game"]["record"]["batters_faced"] == 6,
		"first outing counts independently of outs, wins or runs")


func _no_appearance() -> void:
	var store := _load("unused")
	_check(store.pro_plan("balance"), "no appearance case is planned")
	for index in 18:
		if _pro(store)["roster"] == "regular":
			break
		_prep(store)
		_check(store.complete_match(_receipt(store, false, 4, 4)), "strong evaluation before DNP")
	_prep(store)
	_check(store.complete_match(_receipt(store, false, 0, 0)), "official fixture permits zero recorded chances")
	var pro := _pro(store)
	_check(pro["book"]["first_team"]["games"] == 1 and pro["book"]["first_team"]["appearances"] == 0
		and pro["debut"].is_empty() and pro["review"]["reason"] == "sample", "DNP neither produces debut nor counts as poor performance")


func _prep(store: FailingStore) -> void:
	var season: Dictionary = store.state()["season"]
	if season["archive"].size() == season["number"]:
		var offer: Dictionary = season["offer"]
		if offer.get("status") == "open":
			_check(store.answer_renewal(offer["id"], true), "accept a valid renewal before further fixtures")
		_check(store.next_pro_season(int(season["number"])), "roll over closed schedule")
	var action := "balanced_training"
	if _pro(store)["condition"] < 65:
		action = "rest"
	var day := int(_pro(store)["day"])
	_check(store.pro_train(action, day) and not store.pro_train(action, day), "single action per in-game day")
	_check(store.pro_train("rest", day + 1) and not store.fixture_key().is_empty(), "rest advances to scheduled match")


func _play(store: FailingStore, direct: bool) -> Dictionary:
	var fixture := Setup.fixture(store.state())
	var game := AutoMatch.new()
	var card_id: String = fixture["card_id"]
	var user_side := Match.TeamSide.AWAY if fixture.get("career_away", false) else Match.TeamSide.HOME
	var other_side := Match.TeamSide.HOME if user_side == Match.TeamSide.AWAY else Match.TeamSide.AWAY
	direct = direct and user_side == Match.TeamSide.HOME
	if not _check(game.start_match(fixture["home"], fixture["away"], fixture["catalog"],
			_json("res://data/config/match_config.json"), _json("res://data/config/plate_appearance_config.json"),
			_json(Catalog.TEST_SCHEMA), store.fixture_seed(), "manual" if direct else "auto",
			_json("res://data/config/match_intervention_config.json"), card_id if direct else ""), "real fixture starts"):
		return {}
	if direct:
		for step in 50:
			if not game.offer().is_empty():
				break
			game.next_at_bat()
		var input := game.begin_direct()
		if not _check(input.get("card_id") == card_id and game.submit_direct(input["ticket"],
				{"completed": true, "cancelled": false, "outcome": "single"}), "actual engine accepts direct result for career batter only"):
			return {}
	if not _check(game.finish_match(), "real fixture ends"):
		return {}
	var box: Dictionary = game.team_state(user_side)["records"][card_id]
	var summary := {}
	for key in Store.RECORD_KEYS:
		summary[key] = int(box.get(key, 0))
	var runs_for := game.score(user_side)
	var runs_against := game.score(other_side)
	var result := "WIN" if runs_for > runs_against else ("LOSS" if runs_for < runs_against else "DRAW")
	return {"fixture": store.fixture_key(), "match_id": game.state()["match_id"], "result": result,
		"runs_for": runs_for, "runs_against": runs_against, "record": summary, "league_match": League.snapshot(game)}


func _receipt(store: FailingStore, pitching: bool, sample: int, success: int, walks := 0) -> Dictionary:
	_receipt_id += 1
	var record := {}
	for key in Store.RECORD_KEYS:
		record[key] = 0
	if pitching:
		record.merge({"batters_faced": sample, "outs_recorded": success, "strikeouts": success}, true)
	else:
		record.merge({"plate_appearances": sample, "at_bats": sample - walks, "hits": success, "walks": walks}, true)
	var receipt := {"fixture": store.fixture_key(), "match_id": "%032d" % _receipt_id,
		"result": "LOSS", "runs_for": 1, "runs_against": 2, "record": record}
	if store.fixture_key().contains(":pro:first_team:"):
		var fixture := Setup.fixture(store.state())
		var game := AutoMatch.new()
		if not _check(game.start_match(fixture["home"], fixture["away"], fixture["catalog"],
				_json("res://data/config/match_config.json"), _json("res://data/config/plate_appearance_config.json"),
				_json(Catalog.TEST_SCHEMA), store.fixture_seed()), "official synthetic scorecard has real fixture lineups"):
			return {}
		var raw := League.snapshot(game)
		raw["match_id"] = receipt["match_id"]
		var away: bool = fixture.get("career_away", false)
		raw["home_score"] = 2 if away else 1
		raw["away_score"] = 1 if away else 2
		var team: Dictionary = raw["away" if away else "home"]
		var card := str(fixture["card_id"])
		team["records"][card].merge(record, true)
		for side in ["home", "away"]:
			var side_team: Dictionary = raw[side]
			for id in side_team["batting_order"]:
				if id != card:
					side_team["records"][id]["runs"] = raw[side + "_score"]
					break
		receipt["league_match"] = raw
	return receipt


func _load(name: String, pitching := false) -> FailingStore:
	var directory := _base.path_join(name)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var profile: Dictionary = _json(BUILD32_PRO)
	if pitching:
		# Use the existing amateur pipeline to build a signed pitcher profile.
		return _pitcher_profile(directory, profile["athlete"])
	var file := FileAccess.open(directory.path_join(Store.FILE), FileAccess.WRITE)
	file.store_string(JSON.stringify(profile))
	file.close()
	var store := FailingStore.new(directory)
	store.open()
	return store


func _pitcher_profile(directory: String, athlete: Dictionary) -> FailingStore:
	var store := FailingStore.new(directory)
	store.open()
	var player := athlete.merged({"position": "SP", "talent": "balanced"}, true)
	_check(store.opening_step(true) and store.register_athlete(player), "create starting pitcher")
	_check(store.train("rest") and store.prepare_match() and store.choose_dialogue("joker", "rival"), "start D1")
	_check(store.complete_match(_receipt(store, true, 24, 12)) and store.next_training(), "resolve D1")
	_check(store.train("rest") and store.prepare_match() and store.choose_dialogue("phantom", "respect"), "start D3")
	_check(store.complete_match(_receipt(store, true, 24, 12)) and store.next_training(), "resolve D3")
	_check(store.choose_dialogue("encore", "identity") and store.train("rest") and store.prepare_match()
		and store.train("rest") and store.prepare_match(), "progress D4–D6")
	_check(store.complete_match(_receipt(store, true, 24, 12)) and store.choose_dialogue("closing", "accept")
		and store.enter_draft_wait() and store.resolve_draft(), "eligible pitcher receives draft offer")
	var offer: Dictionary = store.state()["draft"]["offers"]["0"]
	_check(store.answer_offer(offer["id"], true) and store.begin_pro_welcome() and store.advance_pro_welcome()
		and store.advance_pro_welcome() and store.advance_pro_welcome(), "pitcher signs and enters pro home")
	return store


func _pro(store: FailingStore) -> Dictionary:
	return store.state().get("pro", {})


func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _check(ok: bool, message: String) -> bool:
	if not ok:
		printerr("FAIL: " + message)
		_failures += 1
	return ok
