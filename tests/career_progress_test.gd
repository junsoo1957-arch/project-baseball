extends SceneTree

const Career = preload("res://scenes/career/career_screen.tscn")
const Store = preload("res://scripts/infrastructure/career_store.gd")
const Growth = preload("res://scripts/domain/career_growth.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const Auto = preload("res://scripts/services/auto_match.gd")
const OLD_SAVE := "res://tests/fixtures/pb_career_001/completed.json"
const PLAYER := {"name": "정하준", "number": 11, "position": "SS", "throws": "R", "bats": "R",
	"appearance": "navy", "talent": "contact", "background": "unknown", "goal": "team"}
var _failures := 0
var _base: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_base = "user://career-progress-" + Crypto.new().generate_random_bytes(10).hex_encode()
	_migration()
	_rewards()
	await _play()
	print("PB-CAREER-002 failures=%d" % _failures)
	quit(int(_failures > 0))


func _migration() -> void:
	var directory := _base.path_join("legacy")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var file := directory.path_join(Store.FILE)
	var original := FileAccess.get_file_as_string(OLD_SAVE)
	FileAccess.open(file, FileAccess.WRITE).store_string(original)
	var legacy := Store.new(directory)
	legacy.open()
	var loaded := legacy.state()
	_check(FileAccess.get_file_as_string(file) == original, "opening preserves v1 bytes")
	_check(loaded.get("version") == Store.VERSION and loaded.get("stage") == "complete", "v1 complete loads")
	if loaded.get("stage") != "complete":
		return
	_check(loaded["result"]["record"]["hits"] == 3 and loaded["progress"]["totals"]["hits"] == 3
		and loaded["progress"]["covered_games"] == 0 and loaded["progress"]["match_xp"] == 0,
		"historical hits retained without fabricating at-bats or backpay")
	_check(legacy.next_training() and legacy.train("rest") and legacy.prepare_match() and legacy.choose_dialogue("phantom", "respect"),
		"migrated profile can grow again")
	var next := Store.new(directory)
	next.open()
	_check(next.state()["athlete"] == loaded["athlete"] and next.fixture_key().ends_with(":2"), "migration round trip")
	_check(next.complete_match(_receipt(next.fixture_key())), "migrated profile can record game 2")
	var progress: Dictionary = next.state()["progress"]
	_check(progress["games"] == 2 and progress["covered_games"] == 1 and progress["totals"]["hits"] == 5
		and Growth.average(int(progress["covered_hits"]), int(progress["totals"]["at_bats"])) == ".667",
		"batting average only uses hits and at-bats from complete records")


func _rewards() -> void:
	var store := Store.new(_base.path_join("awards"))
	_ready_match(store)
	var first := _receipt(store.fixture_key())
	_check(not store.complete_match(first.merged({"fixture": "old-fixture"}, true)), "stale fixture is rejected")
	_check(store.complete_match(first) and not store.complete_match(first), "same fixture is awarded once")
	var one := store.state()
	_check(one["progress"]["match_xp"] > 0, "real participation earns XP")
	_check(store.next_training() and store.train("power") and store.prepare_match() and store.choose_dialogue("phantom", "self"), "second cycle ready")
	var second := _receipt(store.fixture_key())
	_check(not store.complete_match(first), "previous result cannot apply to new schedule")
	_check(store.complete_match(second), "second result applied")
	var final := store.state()
	_check(final["progress"]["match_xp"] == one["progress"]["match_xp"] * 2
		and final["progress"]["totals"]["home_runs"] == 2
		and final["result"]["award"]["skill_delta"] == 1, "match XP accumulates and yields a skill point")
	var file := Store.new(_base.path_join("awards"))
	file.open()
	_check(file.state() == final and not file.complete_match(second), "reload keeps one settled award per fixture")


func _play() -> void:
	var directory := _base.path_join("live")
	var store := Store.new(directory)
	_ready_match(store)
	var career := Career.instantiate()
	career.save_directory = directory
	root.add_child(career)
	await process_frame
	career.find_child("LaunchCareerDirect", true, false).pressed.emit()
	var screen: Control = career._match_screen
	_check(is_instance_valid(screen), "direct route opens existing match scene")
	if not is_instance_valid(screen):
		return
	var hero: String = screen._career_batter
	var game: Auto = screen._game
	var before := 0
	for tick in range(60):
		var situation := game.state()
		if not game.pending_offer().is_empty():
			_check(situation["batter_id"] == hero and situation["half"] == Match.Half.BOTTOM, "offer is exclusively the hero")
		screen._on_timeout()
		if is_instance_valid(screen._batting_screen):
			break
		before += 1
	_check(before > 0 and game.plate_appearances > 0, "other batters automatically play")
	var batting: Control = screen._batting_screen
	_check(is_instance_valid(batting) and batting.batter_card_id() == hero, "hero enters actual batting scene")
	if not is_instance_valid(batting):
		return
	var old_ticket: Dictionary = screen._batting_ticket.duplicate()
	var clock := {"time": batting._pitch_start}
	batting.clock = func(): return clock["time"]
	var appearances := game.plate_appearances
	for pitch in range(10):
		clock["time"] = batting._pitch_start + roundi((batting._game.preparation() + float(batting._game.pitch["flight"])) * 1000000.0)
		batting._process(0.0)
		batting.get_node("%Swing").pressed.emit()
		clock["time"] = int(clock["time"]) + 5000000
		batting._process(0.0)
		if not is_instance_valid(screen._batting_screen):
			break
	_check(game.plate_appearances == appearances + 1 and game.recent_events()[0].get("source") == "direct",
		"timed swing uses base judge and commits exactly one actual appearance")
	_check(not game.submit_direct(old_ticket, {"completed": true, "cancelled": false, "outcome": "home_run"}),
		"duplicate direct result rejected")
	_check(game.state()["batter_id"] != hero or game.state()["half"] != Match.Half.BOTTOM,
		"return resumes automatic play after the hero's plate appearance")
	screen._finish()
	for frame in range(180):
		if career._store.state().get("stage") == "complete":
			break
		await process_frame
	var profile: Dictionary = career._store.state()
	_check(profile.get("stage") == "complete" and profile["result"]["record"]["plate_appearances"] > 0
		and profile["progress"]["match_xp"] > 0, "live game saves real stats and growth")
	career.queue_free()


func _ready_match(store: Store) -> void:
	store.open()
	_check(store.opening_step(true) and store.register_athlete(PLAYER) and store.train("contact")
		and store.prepare_match() and store.choose_dialogue("joker", "friend"), "create ready fixture")


func _receipt(fixture: String) -> Dictionary:
	var record := {}
	for key in Store.RECORD_KEYS:
		record[key] = 0
	record.merge({"plate_appearances": 4, "at_bats": 3, "walks": 1, "hits": 2, "home_runs": 1, "runs_batted_in": 3}, true)
	return {"match_id": Crypto.new().generate_random_bytes(16).hex_encode(), "fixture": fixture,
		"runs_for": 5, "runs_against": 3, "result": "WIN", "record": record}


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: " + message)
		_failures += 1
