extends SceneTree

const Main = preload("res://scenes/main/main.tscn")
const Store = preload("res://scripts/infrastructure/career_store.gd")
const Growth = preload("res://scripts/domain/career_growth.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const Setup = preload("res://scripts/services/career_setup.gd")
const Season = preload("res://scripts/domain/career_season.gd")
const Fixture := "res://tests/fixtures/pb_career_004/pro_home.json"
const PRIMARY_FAILURE := "커리어 저장에 실패했습니다. 기존 진행을 보관했습니다."
const BACKUP_WARNING := "현재 진행은 저장했습니다. 복구용 사본은 갱신하지 못했습니다."

enum SaveOutcome { CLEAN, PRIMARY_FAILURE, BACKUP_WARNING }

var _base := "user://career-settlement-" + Crypto.new().generate_random_bytes(8).hex_encode()
var _failures := 0


class FaultStore extends Store:
	var outcome := SaveOutcome.CLEAN
	var primary_committed := false

	func _rename(from: String, to: String) -> Error:
		if outcome == SaveOutcome.PRIMARY_FAILURE and to.ends_with(Store.FILE):
			return ERR_CANT_CREATE
		if outcome == SaveOutcome.BACKUP_WARNING and primary_committed and to.ends_with(Store.FILE + ".bak"):
			return ERR_CANT_CREATE
		var result := super._rename(from, to)
		if to.ends_with(Store.FILE) and result == OK:
			primary_committed = true
		return result


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(720, 1280)
	TranslationServer.set_locale("ko")
	await _evaluation(SaveOutcome.CLEAN, "saved")
	await _evaluation(SaveOutcome.PRIMARY_FAILURE, "primary-failure")
	await _evaluation(SaveOutcome.BACKUP_WARNING, "backup-warning")
	print("PB-CAREER-007 evaluation settlement failures=%d" % _failures)
	quit(int(_failures > 0))


func _evaluation(outcome: int, name: String) -> void:
	var directory := _base.path_join(name)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var path := directory.path_join(Store.FILE)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(Fixture))
	file.close()
	var store := FaultStore.new(directory)
	store.open()
	var old := store.state()
	_check(old["version"] == Store.VERSION and old["athlete"] == _read(path)["athlete"], "old build profile opens")
	_check(store.pro_plan("balance"), "coach plan is saved")
	var day: int = store.state()["pro"]["day"]
	_check(store.pro_train("balanced_training", day) and store.pro_train("rest", day + 1), "planned match is ready")
	var before := store.state()
	var fixture_key := store.fixture_key()
	_check(fixture_key.contains(":pro:evaluation:"), "club evaluation selected")
	var fixture := Setup.fixture(before)
	var main := Main.instantiate()
	main.save_directory = _base.path_join(name + "-manager")
	main.career_directory = directory
	root.add_child(main)
	await process_frame
	var manager_before: Dictionary = main._store.snapshot()
	var manager_path: String = main._store._path(false)
	var manager_bytes := FileAccess.get_file_as_bytes(manager_path) if FileAccess.file_exists(manager_path) else PackedByteArray()
	(main.get_node("%Lobby").get_node("%Career") as Button).pressed.emit()
	var career: Control = main._career_screen
	store.primary_committed = false
	store.outcome = outcome
	career._store = store
	var launch := career.find_child("LaunchCareerMatch", true, false) as Button
	if not _check(launch != null and not launch.disabled, "evaluation can start from career UI"):
		main.queue_free()
		await process_frame
		return
	launch.pressed.emit()
	await process_frame
	var screen: Control = career._match_screen
	(screen.get_node("%Finish") as Button).pressed.emit()
	for frame in 240:
		if not screen._finishing:
			break
		await process_frame
	if not _check(not screen.displayed_match_id().is_empty(), "existing match engine reaches final"):
		main.queue_free()
		await process_frame
		return
	var display: String = screen.get_node("%Phase").text
	var saved_before_retry := _read(path)
	var after: Dictionary = store.state()
	var away: bool = fixture.get("career_away", false)
	var record: Dictionary = screen.career_record(fixture["card_id"], away)
	var home_runs: int = screen._game.score(Match.TeamSide.HOME)
	var away_runs: int = screen._game.score(Match.TeamSide.AWAY)
	var runs_for := away_runs if away else home_runs
	var runs_against := home_runs if away else away_runs
	var pending: Dictionary = career._pending_result.duplicate(true)
	print("%s | %s | score=%d:%d saved_games=%d saved_xp=%d pending=%s" % [name, display, runs_for,
		runs_against, saved_before_retry["pro"]["book"]["evaluation"]["games"],
		saved_before_retry["pro"]["book"]["evaluation"]["match_xp"], not pending.is_empty()])
	if outcome == SaveOutcome.PRIMARY_FAILURE:
		_check(display == "경기 종료 · " + PRIMARY_FAILURE, "primary write failure shows the specific error")
		_check(after == before and saved_before_retry == before and pending.get("fixture") == fixture_key,
			"failure leaves all in-memory and on-disk results untouched and retains the original receipt")
		var failed_reload := Store.new(directory)
		failed_reload.open()
		_check(failed_reload.state() == before and failed_reload.fixture_key() == fixture_key,
			"after failed commit an app restart restores the still-available fixture")
		(screen.get_node("%Back") as Button).pressed.emit()
		await process_frame
		var retry := career.find_child("RetryCareerResult", true, false) as Button
		if _check(retry != null, "existing retry action is available on return"):
			retry.pressed.emit()
			_check(store.state() == before and career._pending_result == pending
				and career._status.text == PRIMARY_FAILURE, "retry failure keeps the original receipt and reason")
			store.outcome = SaveOutcome.CLEAN
			retry.pressed.emit()
			after = store.state()
			_check(not after["pro"]["recent"].is_empty(), "retry commits a single match")
			if not after["pro"]["recent"].is_empty():
				var retried: Dictionary = after["pro"]["recent"].back()
				_check(retried["match_id"] == pending["match_id"], "retry does not replay the match")
				_check(career._status.text == "프로 커리어 저장 · 경기 XP +%d" % retried["award"]["xp"],
					"successful retry confirms the saved award")
				retry.pressed.emit()
				_check(store.state() == after, "queued double tap on retry does not change the result")
	else:
		var message := BACKUP_WARNING if outcome == SaveOutcome.BACKUP_WARNING else \
			"프로 커리어 저장 · 경기 XP +%d" % after["pro"]["book"]["evaluation"]["match_xp"]
		_check(display == "경기 종료 · " + message, "successful primary save shows the correct status")
		_check(pending.is_empty() and saved_before_retry == after, "committed result does not become pending")
	var expected_book: Dictionary = before["pro"]["book"]["evaluation"].duplicate(true)
	var expected_skills: Dictionary = before["pro"]["skills"].duplicate(true)
	if _check(after["pro"]["recent"].size() == 1, "only one personal evaluation result"):
		var settled: Dictionary = after["pro"]["recent"].back()
		var award := Growth.match_award(expected_book, expected_skills, settled["record"], false)
		Growth.append_record(expected_book, settled["record"], false)
		expected_book["appearances"] += 1
		for key in Store.RECORD_KEYS:
			_check(settled["record"][key] == record.get(key, 0), "actual box score: " + key)
		_check(settled["fixture"] == fixture_key and settled["runs_for"] == runs_for and settled["runs_against"] == runs_against
			and settled["result"] == ("WIN" if runs_for > runs_against else "LOSS" if runs_for < runs_against else "DRAW"),
			"saved score and result match the finished game")
		var book: Dictionary = after["pro"]["book"]["evaluation"]
		for key in ["games", "appearances", "covered_games", "covered_hits", "match_xp"]:
			_check(book[key] == expected_book[key], "evaluation book: " + key)
		for key in Store.RECORD_KEYS:
			_check(book["totals"][key] == expected_book["totals"][key], "evaluation totals: " + key)
		for key in expected_skills:
			_check(after["pro"]["skills"][key] == expected_skills[key], "applied skill: " + key)
		_check(award["xp"] > 0, "the participating player earned XP")
		for key in award:
			_check(settled["award"][key] == award[key], "actual record's award: " + key)
		_check(not store.complete_match(settled) and store.state() == after, "duplicate result does not advance or pay again")
	_check(after["pro"]["day"] == before["pro"]["day"] + 1 and after["pro"]["cycle"] == before["pro"]["cycle"] + 1
		and after["pro"]["prep"] == 0 and not after["pro"]["review"].is_empty() and store.fixture_key().is_empty(),
		"evaluation review and calendar advance once")
	for key in ["condition", "teamwork", "encounter", "debut"]:
		_check(after["pro"][key] == before["pro"][key], "evaluation preserves " + key)
	for key in ["athlete", "draft", "progress", "tournament"]:
		_check(after[key] == before[key], "old profile data and story are preserved: " + key)
	var official_fixture := Season.upcoming(before["season"], before["season"]["contract"]["club"])
	_check(after["pro"]["book"]["first_team"] == before["pro"]["book"]["first_team"]
		and not before["season"]["ledger"]["results"].has(official_fixture["id"])
		and after["season"]["ledger"]["results"].has(official_fixture["id"]),
		"official schedule advances separately from personal evaluation stats")
	var reload := Store.new(directory)
	reload.open()
	_check(reload.state() == after, "restart restores the complete transaction")
	_check(reload.pro_teamwork("prove"), "settled evaluation unlocks the existing story choice")
	reload.open()
	_check(reload.state()["pro"]["teamwork"].get("choice") == "prove"
		and reload.state()["pro"]["book"] == after["pro"]["book"], "next story choice persists without duplicate progress")
	_check(main._store.snapshot() == manager_before
		and (FileAccess.get_file_as_bytes(manager_path) if FileAccess.file_exists(manager_path) else PackedByteArray())
		== manager_bytes, "director save and state remain independent")
	main.queue_free()
	await process_frame


func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _check(ok: bool, message: String) -> bool:
	if not ok:
		printerr("FAIL: " + message)
		_failures += 1
	return ok
