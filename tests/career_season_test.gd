extends SceneTree

const Store = preload("res://scripts/infrastructure/career_store.gd")
const Setup = preload("res://scripts/services/career_setup.gd")
const Season = preload("res://scripts/domain/career_season.gd")
const League = preload("res://scripts/services/career_league.gd")
const Auto = preload("res://scripts/services/auto_match.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const BUILD32_D7 := "res://tests/fixtures/pb_integration_012/draft_ready.json"
const V5 := "res://tests/fixtures/pb_career_005/completed_debut.json"

var _dir := "user://career-season-" + Crypto.new().generate_random_bytes(7).hex_encode()
var _failed := 0
var _receipt_id := 0


class FailingStore extends Store:
	var fail_primary := false

	func _rename(from: String, to: String) -> Error:
		return ERR_CANT_CREATE if fail_primary and to.ends_with(Store.FILE) else super._rename(from, to)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_real_season()
	_no_debut_and_contract()
	print("PB-CAREER-006 failures=", _failed)
	quit(int(_failed != 0))


func _real_season() -> void:
	var store := _open("v5", V5)
	var baseline := store.state()
	if not _check(baseline.get("version") == Store.VERSION and baseline["season"]["ledger"]["results"].is_empty(),
			"v5 official history loads into a new full calendar"):
		return
	var previous: int = int(baseline["pro"]["book"]["first_team"]["appearances"])
	var player_key := Season.prospect_key(baseline["season"]["contract"]["club"], baseline["athlete"]["id"])
	_check(baseline["season"]["previous_appearances"].get(player_key) == previous,
		"migration preserves debut and counts official appearances for rookie eligibility")
	var saw_home := false
	var saw_away := false
	for round_index in 8:
		if not _prepare(store):
			return
		var row := _real_receipt(store, not saw_home)
		if round_index == 0 and row.get("fixture", "").contains(":first_team:"):
			var prior := store.state()
			var forged := row.duplicate(true)
			forged["league_match"]["home_score"] += 1
			_check(not store.complete_match(forged) and store.state() == prior, "inconsistent scoreboard cannot publish partial results")
		if not _check(not row.is_empty() and store.complete_match(row), "complete official result from existing engine: " + store.status):
			return
		if row["fixture"].contains(":first_team:"):
			saw_away = saw_away or row["away"]
			saw_home = saw_home or not row["away"]
		if round_index == 0:
			_check(store.season_choice("self") and not store.season_choice("compete"), "rival selection persists once")
			store.open()
	if not _check(saw_away and saw_home, "first-team season has actual home and away appearances"):
		return
	var now := store.state()
	var year: Dictionary = now["season"]
	var result: Dictionary = year["archive"][0]
	var first: Dictionary = result["book"]["first_team"]
	_check(first["appearances"] == now["pro"]["book"]["first_team"]["appearances"] - previous,
		"pre-migration professional games are preserved in lifetime totals with no rebooking")
	_check(not result["awards"]["rookies"].has(player_key), "previous real appearances exclude player from rookie award")
	_check(result["rivals"][0]["record"].size() > 0 and result["rivals"][1]["record"].size() > 0,
		"rivals' separate roles have actual official statistics")
	_check(_sum_games(result["standings"]) == 40 and year["ledger"]["results"].size() == 20,
		"every league fixture settled and every club played eight official games")
	_check(now["pro"]["debut"] == baseline["pro"]["debut"] and now["draft"] == baseline["draft"],
		"archive doesn't change confirmed debut or old financial events")
	var review: Dictionary = row_for_salary(result, year, baseline["athlete"]["id"])
	_check(review["sample"] > 0 and review["offer"] != year["contract"]["annual"],
		"an expiring-contract quote uses the actual full-season score")
	print("Actual season fixtures=", year["ledger"]["results"].size(),
		" pro appearances=", first["appearances"], " rookie candidates=", result["awards"]["rookies"].size())


func row_for_salary(result: Dictionary, year: Dictionary, athlete: String) -> Dictionary:
	var score := Season.score_position(result["book"]["first_team"]["totals"], year["rules"], true)
	var quote := Season.salary_offer(year, result, athlete, true)
	return {"sample": score.get("sample", 0), "offer": quote["annual"]}


func _no_debut_and_contract() -> void:
	var store := _open("without-debut", BUILD32_D7)
	var before_draft := store.state()
	if not _check(before_draft.get("stage") == "draft_wait" and store.resolve_draft(),
			"Build 32 D7 profile reaches the integrated draft"):
		return
	var offer_id := "%s:offer:0" % before_draft["athlete"]["id"]
	if not _check(store.answer_offer(offer_id, true) and store.begin_pro_welcome()
			and store.advance_pro_welcome() and store.advance_pro_welcome() and store.advance_pro_welcome(),
			"Build 32 profile signs the rookie contract and enters the pro calendar"):
		return
	store.open()
	var opening := store.state()
	if not _check(opening.get("version") == Store.VERSION and opening.get("stage") == "pro_home"
			and opening["athlete"] == before_draft["athlete"]
			and opening["tournament"] == before_draft["tournament"] and opening["progress"] == before_draft["progress"],
			"draft and pro entry preserve the Build 32 athlete and amateur results across reload"):
		return
	if not _check(store.pro_plan("recover"), "signed profile begins pro schedule"):
		return
	for year_index in 2:
		for index in 8:
			if not _prepare(store):
				return
			var row := _evaluation_receipt(store)
			if index == 7 and year_index == 0:
				var before := store.state()
				store.fail_primary = true
				_check(not store.complete_match(row) and store.state() == before, "failed final save cannot publish results or awards")
				store.open()
				_check(store.fixture_key() == row["fixture"], "pending fixture and clock survive restart")
				store.fail_primary = false
			if not _check(store.complete_match(row) and not store.complete_match(row), "evaluations progress no-debut season: " + store.status):
				return
		var year: Dictionary = store.state()["season"]
		_check(year["archive"].size() == year_index + 1 and store.state()["pro"]["debut"].is_empty(),
			"no debut is required to finish a season")
		var summary: Dictionary = year["archive"].back()
		_check(summary["book"]["first_team"]["games"] == 0 and summary["book"]["evaluation"]["games"] == 8,
			"archive keeps development and official records distinct")
		if year_index == 0:
			var all_candidates: Array = summary["awards"]["rookies"]
			_check(all_candidates.size() > 3 and not summary["awards"]["rookie"].is_empty() and
				not str(summary["awards"]["rookie"]).ends_with(opening["athlete"]["id"]), "rookie pool is league-wide and may award an unrelated NPC")
			_check(year["offer"].is_empty() and not store.answer_renewal("fake", false), "guaranteed active terms cannot be renegotiated")
			_check(store.season_goal("debut") and store.next_pro_season(1) and not store.next_pro_season(1),
				"fixed contract continues with a single season rollover")
			_check(store.state()["season"]["contract"] == year["contract"], "fixed multi-year salary retains original terms")
	var expired: Dictionary = store.state()["season"]
	var proposal: Dictionary = expired["offer"]
	_check(proposal["annual"] == expired["contract"]["annual"], "missing sample keeps a neutral salary reference")
	_check(store.answer_renewal(proposal["id"], false) and not store.next_pro_season(2), "declined expired deal blocks official registration")
	_check(store.schedule_renewal_trial() and not store.schedule_renewal_trial(), "new real re-evaluation fixture scheduled only once")
	_check(store.complete_match(_evaluation_receipt(store)) and store.state()["season"]["offer"]["status"] == "failed",
		"weak trial does not create a guaranteed offer")
	_check(store.schedule_renewal_trial(), "failed trial can be followed by a new trial")
	var retry := _evaluation_receipt(store)
	retry["record"]["hits"] = 3
	_check(store.complete_match(retry), "qualifying trial leads to actual proposal")
	var renewed: Dictionary = store.state()["season"]["offer"]
	_check(renewed["id"] != proposal["id"] and not store.answer_renewal(proposal["id"], true), "stale contract offer rejected")
	store.fail_primary = true
	_check(not store.answer_renewal(renewed["id"], true) and store.state()["season"]["offer"]["status"] == "open",
		"failed contract write leaves unsigned employment state unchanged")
	store.fail_primary = false
	_check(store.answer_renewal(renewed["id"], true) and not store.answer_renewal(renewed["id"], true), "renewal accepts once")
	_check(store.state()["season"]["contract"] == expired["contract"], "new salary does not take effect before season start")
	_check(store.next_pro_season(2), "actual accepted renewal allows season 3")
	var active := store.state()
	_check(active["season"]["archive"][1]["renewal_trials"].size() == 2,
		"off-season trials remain in their own archive and do not inflate league records")
	_check(active["season"]["contract"]["id"] == renewed["id"] and active["season"]["number"] == 3
		and active["draft"] == opening["draft"], "effective deal begins once with original bonus/contract snapshot unchanged")
	var file := FileAccess.open(store._path(Store.FILE), FileAccess.WRITE)
	file.store_string("{invalid")
	file.close()
	store.open()
	_check(store.state() == active and not store.next_pro_season(2), "backup recovers the settled archive and contract exactly")
	print("Build 32 D7 no-debut profile advanced to season ", active["season"]["number"], " with ", active["season"]["archive"].size(), " archived seasons.")


func _prepare(store: FailingStore) -> bool:
	var day := int(store.state()["pro"]["day"])
	return _check(store.pro_train("rest", day) and store.pro_train("rest", day + 1)
		and not store.fixture_key().is_empty(), "regular prep retains next fixture")


func _evaluation_receipt(store: FailingStore) -> Dictionary:
	_receipt_id += 1
	var record := {}
	for key in Store.RECORD_KEYS:
		record[key] = 0
	record["plate_appearances"] = 4
	record["at_bats"] = 4
	return {"fixture": store.fixture_key(), "match_id": "%032d" % _receipt_id, "result": "LOSS",
		"runs_for": 0, "runs_against": 1, "record": record}


func _real_receipt(store: FailingStore, request_direct: bool) -> Dictionary:
	var fixture := Setup.fixture(store.state())
	var away: bool = fixture.get("career_away", false)
	var direct: bool = request_direct and not away
	var card: String = fixture["card_id"]
	var game := Auto.new()
	if not _check(game.start_match(fixture["home"], fixture["away"], fixture["catalog"],
			_json("res://data/config/match_config.json"), _json("res://data/config/plate_appearance_config.json"),
			_json(Catalog.TEST_SCHEMA), store.fixture_seed(), "manual" if direct else "auto",
			_json("res://data/config/match_intervention_config.json"), card if direct else ""), "real scheduled game opens"):
		return {}
	if direct:
		for step in 60:
			if not game.offer().is_empty():
				break
			game.next_at_bat()
		var ticket := game.begin_direct()
		if not _check(ticket.get("card_id") == card and game.submit_direct(ticket["ticket"],
				{"completed": true, "cancelled": false, "outcome": "single"}), "official home direct timing route"):
			return {}
	if not _check(game.finish_match(), "engine completes actual official result"):
		return {}
	var side := Match.TeamSide.AWAY if away else Match.TeamSide.HOME
	var other := Match.TeamSide.HOME if away else Match.TeamSide.AWAY
	var for_runs := game.score(side)
	var against := game.score(other)
	var line: Dictionary = game.team_state(side)["records"][card]
	var record := {}
	for key in Store.RECORD_KEYS:
		record[key] = int(line.get(key, 0))
	return {"fixture": store.fixture_key(), "match_id": game.state()["match_id"], "away": away,
		"runs_for": for_runs, "runs_against": against, "record": record, "league_match": League.snapshot(game),
		"result": "WIN" if for_runs > against else ("LOSS" if for_runs < against else "DRAW")}


func _sum_games(rows: Array) -> int:
	var games := 0
	for row in rows:
		games += int(row["games"])
	return games


func _open(name: String, source: String) -> FailingStore:
	var directory := _dir.path_join(name)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var file := FileAccess.open(directory.path_join(Store.FILE), FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(source))
	file.close()
	var store := FailingStore.new(directory)
	store.open()
	return store


func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _check(ok: bool, message: String) -> bool:
	if not ok:
		printerr("FAIL: ", message)
		_failed += 1
	return ok
