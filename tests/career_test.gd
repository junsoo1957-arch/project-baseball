extends SceneTree

const Main = preload("res://scenes/main/main.tscn")
const Career = preload("res://scripts/ui/career_screen.gd")
const Store = preload("res://scripts/infrastructure/career_store.gd")
const Fixture = preload("res://scripts/services/career_setup.gd")
const Auto = preload("res://scripts/services/auto_match.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const PLAYER := {"name": "  김해준  ", "number": 17, "position": "CF", "throws": "R", "bats": "R",
	"appearance": "burgundy", "talent": "power", "background": "unknown", "goal": "team"}
var _failures := 0
var _base: String


class FailingStore extends Store:
	var fail_primary := false
	func _rename(from: String, to: String) -> Error:
		return ERR_CANT_CREATE if fail_primary and to.ends_with(FILE) else super._rename(from, to)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_base = "user://career-test-" + Crypto.new().generate_random_bytes(10).hex_encode()
	_store_cases()
	_pitcher_fixture()
	await _ui_case()
	print("PB-CAREER-001 failures=%d" % _failures)
	quit(int(_failures > 0))


func _store_cases() -> void:
	var directory := _base.path_join("checkpoints")
	var store := FailingStore.new(directory)
	store.open()
	_check(not store.prepare_match() and not store.train("rest"), "stage gate")
	_check(store.opening_step(), "opening first scene")
	var reloaded := Store.new(directory)
	reloaded.open()
	_check(reloaded.state().get("opening_page") == 1 and not reloaded.state().has("athlete"), "resume opening")
	_check(store.opening_step(true) and not store.opening_step(true), "skip does not create a player")
	_check(not store.register_athlete(PLAYER.merged({"throws": "L"}, true)), "unsupported hand rejected")
	_check(not store.register_athlete(PLAYER.merged({"name": "a\nb"}, true)), "control character rejected")
	_check(store.register_athlete(PLAYER), "create valid athlete")
	_check(store.state()["athlete"]["name"] == "김해준" and not store.register_athlete(PLAYER), "normalize name, prevent duplicate")
	store.fail_primary = true
	_check(not store.train("contact") and store.state().get("xp") == 0, "failed write does not apply training")
	reloaded.open()
	_check(reloaded.state().get("stage") == "training", "failed write preserves checkpoint")
	store.fail_primary = false
	_check(store.train("contact") and not store.train("contact"), "one committed action")
	var config := Fixture.review_config()
	_check(store.state()["skills"]["contact"] == config["starter_skill"] + config["focused_training"]["skill_gain"]
		and store.state()["xp"] == config["focused_training"]["xp"], "actual skill and XP change")
	_check(store.prepare_match(), "D1 persisted")
	reloaded.open()
	_check(reloaded.state() == store.state(), "resume ready checkpoint")
	FileAccess.open(directory.path_join(Store.FILE), FileAccess.WRITE).store_string("{")
	reloaded.open()
	_check(reloaded.state().get("stage") == "training_result" and not reloaded.status.is_empty(), "fallback to previous valid checkpoint")
	var future := "{\"version\":999}"
	FileAccess.open(directory.path_join(Store.FILE), FileAccess.WRITE).store_string(future)
	reloaded.open()
	_check(reloaded.blocked and not reloaded.prepare_match()
		and FileAccess.get_file_as_string(directory.path_join(Store.FILE)) == future, "future checkpoint preserved")


func _pitcher_fixture() -> void:
	var store := FailingStore.new(_base.path_join("pitcher"))
	store.open()
	_check(store.opening_step() and store.opening_step() and store.opening_step() and store.opening_step(), "watch EP.00")
	_check(store.state().get("opening") == "viewed" and not store.state().has("result"), "opening grants no result")
	_check(store.register_athlete(PLAYER.merged({"position": "SP", "talent": "control"}, true)), "pitcher registration")
	var initial: int = store.state()["condition"]
	_check(store.train("rest") and store.state()["condition"] > initial and store.state()["xp"] == 0,
		"rest restores condition without XP")
	_check(store.prepare_match() and store.choose_dialogue("joker", "friend"), "pitcher D1")
	var profile := store.state()
	var fixture := Fixture.fixture(profile)
	_check(not fixture.is_empty(), "pitcher fixture")
	if fixture.is_empty():
		return
	var game := Auto.new()
	_check(game.start_match(fixture["home"], fixture["away"], fixture["catalog"],
		_json("res://data/config/match_config.json"), _json("res://data/config/plate_appearance_config.json"),
		_json(Catalog.TEST_SCHEMA), int(profile["seed"])) and game.finish_match(), "pitcher plays actual engine match")
	var pitching: Dictionary = game.team_state(Match.TeamSide.HOME)["records"][fixture["card_id"]]
	_check(pitching["batters_faced"] > 0 and pitching["outs_recorded"] > 0, "actual pitching record")
	var record := {}
	for key in Store.RECORD_KEYS:
		record[key] = pitching.get(key, 0)
	var result := {"fixture": store.fixture_key(), "match_id": game.state()["match_id"], "result": game.result(), "record": record,
		"runs_for": game.score(Match.TeamSide.HOME), "runs_against": game.score(Match.TeamSide.AWAY)}
	store.fail_primary = true
	_check(not store.complete_match(result) and store.state().get("stage") == "match_ready", "failed result stays pending")
	store.fail_primary = false
	_check(store.complete_match(result) and not store.complete_match(result), "match result saves exactly once on retry")


func _ui_case() -> void:
	var main := Main.instantiate()
	main.save_directory = _base.path_join("manager")
	main.career_directory = _base.path_join("career")
	root.add_child(main)
	await process_frame
	var director: Dictionary = main._store.snapshot()
	(main.get_node("%Lobby").get_node("%Career") as Button).pressed.emit()
	var career: Career = main._career_screen
	_check(career != null and not main.get_node("Margins").visible, "real lobby route and separate screen")
	if career == null:
		return
	_press(career, "OpeningNext")
	var replay: Control
	for child in career._body.get_children():
		if child.has_signal("homer_shown"):
			replay = child
	_check(is_instance_valid(replay), "opening animation node available")
	if is_instance_valid(replay):
		replay._process(1.5)
		_check(replay._timeline.last.get("outcome") == "home_run" and not career._store.state().has("result"),
			"scripted homer rendered without career result")
	_press(career, "OpeningSkip")
	var name_field: LineEdit = career.find_child("AthleteName", true, false)
	name_field.text = "김해준"
	_press(career, "RegisterAthlete")
	_press(career, "Training_power")
	_press(career, "PrepareMatch")
	_press(career, "LeaveCareer")
	await process_frame
	_check(main.get_node("%Lobby").is_visible_in_tree(), "return to existing manager lobby")
	main.get_node("%Lobby").get_node("%Career").pressed.emit()
	career = main._career_screen
	_check(career._store.state().get("stage") == "match_ready", "continue D1 via lobby")
	_press(career, "Story_friend")
	_press(career, "StoryContinue")
	_press(career, "LaunchCareerMatch")
	var screen: Control = career._match_screen
	_press(screen, "Back")
	await process_frame
	_check(career._store.state().get("stage") == "match_ready", "leaving unfinished match keeps checkpoint")
	_press(career, "LaunchCareerMatch")
	screen = career._match_screen
	screen._finish()
	for frame in range(250):
		if career._store.state().get("stage") == "complete":
			break
		await process_frame
	var receipt: Dictionary = career._store.state().get("result", {})
	_check(not receipt.is_empty() and receipt.get("record", {}).get("plate_appearances", 0) > 0, "actual UI match saved")
	_check(not screen.get_node("%RewardPanel").visible and not screen.get_node("%Start").visible,
		"career match has no manager rewards and no rematch")
	_press(screen, "Back")
	_press(career, "LeaveCareer")
	await process_frame
	main.get_node("%Lobby").get_node("%Career").pressed.emit()
	var reopened: Career = main._career_screen
	_check(reopened._store.state().get("result", {}) == receipt and not receipt.is_empty(), "continue from saved result")
	_check(main._store.snapshot() == director, "manager profile untouched")
	main.queue_free()


func _press(parent: Node, id: String) -> void:
	var button := parent.find_child(id, true, false) as Button
	_check(is_instance_valid(button), "button " + id)
	if button != null:
		if parent is Career:
			for tap in 8:
				if button.is_visible_in_tree() or not is_instance_valid(parent._story):
					break
				parent._story.advance()
		_check(button.is_visible_in_tree(), "visible button " + id)
		if button.is_visible_in_tree():
			button.pressed.emit()


func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: " + message)
		_failures += 1
