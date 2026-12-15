extends SceneTree
## Captures official season closing, EP.12 and actual salary renewal using the regular UI.

const Main = preload("res://scenes/main/main.tscn")
const Store = preload("res://scripts/infrastructure/career_store.gd")
const Setup = preload("res://scripts/services/career_setup.gd")
const League = preload("res://scripts/services/career_league.gd")
const Auto = preload("res://scripts/services/auto_match.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const PROFILE := "res://tests/fixtures/pb_career_005/completed_debut.json"
const FPS := 24

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(360, 640)
	var mode: String = OS.get_cmdline_user_args()[0]
	var main := Main.instantiate()
	main.save_directory = "user://season-video-manager"
	main.career_directory = "user://season-video-player"
	if mode == "first":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(main.career_directory))
		var file := FileAccess.open(main.career_directory.path_join(Store.FILE), FileAccess.WRITE)
		file.store_string(FileAccess.get_file_as_string(PROFILE))
		file.close()
	if mode != "resume":
		var store := Store.new(main.career_directory)
		store.open()
		for index in 7:
			if not _advance_actual_game(store):
				_abort("Could not prepare the saved season before its last fixture: " + store.status)
				return
	root.add_child(main)
	await _hold(0.55)
	await _press(main.get_node("%Lobby"), "Career")
	var career: Control = main._career_screen
	var manager: Dictionary = main._store.snapshot()
	if mode == "resume":
		await _hold(2.2)
		var active: Dictionary = career._store.state()["season"]
		if active["number"] != 3 or active["archive"].size() != 2:
			_abort("Third season and closed ledgers did not survive restart")
		print("Fresh process restored season 3 with two closed seasons")
	else:
		if mode == "first":
			await _press(career, "SeasonRivals")
			await _hold(1.8)
			await _scroll_to(career.find_child("RivalChoice_self", true, false))
			await _hold(1.35)
			await _press(career, "RivalChoice_self")
			await _press(career, "BackToSeason")
		await _play_final_fixture(career)
		var closed: Dictionary = career._store.state()["season"]
		if closed["archive"].size() != closed["number"]:
			_abort("Actual league failed to close")
			return
		print("Closed season ", closed["number"], " with ", closed["ledger"]["results"].size(),
			" official fixtures, eligible rookies=", closed["archive"].back()["awards"]["rookies"].size())
		if mode == "first":
			await _scroll_to(_label(career, "시즌 시상"))
			await _hold(2.2)
			await _scroll_to(_label(career, "최종 구단 순위"))
			await _hold(1.5)
		else:
			await _hold(2.0)
			var proposal: Dictionary = closed["offer"]
			await _press(career, "AcceptRenewal")
			await _hold(1.8)
			print("Renewal accepted, ", closed["contract"]["annual"], " -> ", proposal["annual"],
				" at season ", proposal["from"])
		await _press(career, "NextProSeason")
		await _hold(2.4)
	print("Manager snapshot unchanged: ", main._store.snapshot() == manager)
	quit(int(_failed or main._store.snapshot() != manager))


func _advance_actual_game(store: Store) -> bool:
	var profile := store.state()
	var day: int = int(profile["pro"]["day"])
	if not store.pro_train("balanced_training", day) or not store.pro_train("rest", day + 1):
		return false
	var roster := Setup.fixture(store.state())
	var auto := Auto.new()
	if not auto.start_match(roster["home"], roster["away"], roster["catalog"],
			_json("res://data/config/match_config.json"), _json("res://data/config/plate_appearance_config.json"),
			_json("res://data/config/player_schema.json"), store.fixture_seed()) or not auto.finish_match():
		return false
	var away: bool = roster.get("career_away", false)
	var side := Match.TeamSide.AWAY if away else Match.TeamSide.HOME
	var other := Match.TeamSide.HOME if away else Match.TeamSide.AWAY
	var box: Dictionary = auto.team_state(side)["records"][roster["card_id"]]
	var stats := {}
	for key in Store.RECORD_KEYS:
		stats[key] = int(box.get(key, 0))
	var runs := auto.score(side)
	var given := auto.score(other)
	return store.complete_match({"fixture": store.fixture_key(), "match_id": auto.state()["match_id"],
		"result": "WIN" if runs > given else ("LOSS" if runs < given else "DRAW"),
		"runs_for": runs, "runs_against": given, "record": stats, "league_match": League.snapshot(auto)})


func _play_final_fixture(career: Control) -> void:
	await _press(career, "ProTrain_balanced_training")
	await _press(career, "ProTrain_rest")
	await _hold(0.8)
	await _press(career, "LaunchCareerMatch")
	var match_screen: Control = career._match_screen
	await _hold(1.3)
	await _press(match_screen, "Finish")
	for step in 100:
		var cache: Dictionary = career._store.state()["season"]
		if cache["archive"].size() == cache["number"]:
			break
		await process_frame
	await _hold(1.0)
	await _press(match_screen, "Back")


func _press(parent: Node, name: String) -> void:
	var button := parent.find_child(name, true, false) as BaseButton
	if not is_instance_valid(button) or button.disabled:
		_abort("Missing capture action " + name)
		return
	await _scroll_to(button)
	button.pressed.emit()
	await process_frame


func _label(parent: Node, prefix: String) -> Control:
	for label in parent.find_children("*", "Label", true, false):
		if label.text.begins_with(prefix):
			return label
	return null


func _hold(seconds: float) -> void:
	for frame in roundi(seconds * FPS):
		await process_frame


func _scroll_to(node: Control) -> void:
	if not is_instance_valid(node):
		return
	var parent := node.get_parent()
	while parent != null and parent is not ScrollContainer:
		parent = parent.get_parent()
	if parent != null:
		parent.ensure_control_visible(node)
	await process_frame


func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _abort(message: String) -> void:
	_failed = true
	push_error(message)
	quit(1)
