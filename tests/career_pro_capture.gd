extends SceneTree
## Replays real UI actions from a signed PB-CAREER-004 review profile.

const Main = preload("res://scenes/main/main.tscn")
const Store = preload("res://scripts/infrastructure/career_store.gd")
const Practice = preload("res://scripts/domain/batting_practice.gd")
const BASE := "res://tests/fixtures/pb_career_004/pro_home.json"
const FPS := 24

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(360, 640)
	var main := Main.instantiate()
	main.save_directory = "user://pro-video-manager"
	main.career_directory = "user://pro-video-career"
	var mode := "setup"
	for arg in OS.get_cmdline_user_args():
		mode = arg
	if mode == "setup":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(main.career_directory))
		var file := FileAccess.open(main.career_directory.path_join(Store.FILE), FileAccess.WRITE)
		file.store_string(FileAccess.get_file_as_string(BASE))
		file.close()
	root.add_child(main)
	await _hold(0.55)
	await _press(main.get_node("%Lobby"), "Career")
	var career: Control = main._career_screen
	var manager: Dictionary = main._store.snapshot()
	match mode:
		"setup": await _road_to_first_team(career)
		"official": await _official(career)
		"restore":
			var pro := _state(career)
			if pro["book"]["first_team"]["appearances"] != 1 or not pro["debut"]["seen"]:
				_fail("Pro debut did not survive process restart")
			await _hold(2.4)
			print("Fresh process restored official debut and separate books.")
		_: _fail("Unknown recording chapter")
	print("Manager snapshot unchanged: ", main._store.snapshot() == manager)
	quit(int(_failed or main._store.snapshot() != manager))


func _road_to_first_team(career: Control) -> void:
	await _hold(1.8)
	await _press(career, "ProPlan_balance")
	await _hold(0.9)
	for index in 12:
		if _state(career)["roster"] == "regular":
			print("Actual evaluations opened a first-team start after ", index, " games.")
			await _hold(1.7)
			return
		await _prep(career)
		await _match(career, false, 1.15 if index == 0 else 0.1)
		if index == 0:
			await _scroll_to(career.find_child("ProTeamwork", true, false))
			await _hold(1.0)
			await _press(career, "ProTeamwork")
			await _hold(1.55)
			await _press(career, "ProMentor_prove")
			await _press(career, "ProWorkshop")
			await _hold(1.8)
			await _press(career, "ProMentor_team")
	_fail("Review profile did not earn a start")


func _official(career: Control) -> void:
	if _state(career)["roster"] != "regular" or not _state(career)["debut"].is_empty():
		_fail("Recording must start with an earned first-team slot before debut")
		return
	await _prep(career)
	await _match(career, true, 0.4)
	await _press(career, "ProDebut")
	await _hold(2.25)
	await _press(career, "ConfirmProDebut")
	await _hold(1.05)
	var pro := _state(career)
	print("Official debut: ", pro["debut"]["game"]["record"], " books: evaluation=",
		pro["book"]["evaluation"]["games"], " first_team=", pro["book"]["first_team"]["games"])
	if not pro["debut"]["seen"]:
		_fail("Debut card was not saved")


func _prep(career: Control) -> void:
	await _press(career, "ProTrain_balanced_training")
	await _hold(0.3)
	await _press(career, "ProTrain_rest")
	await _hold(0.5)


func _match(career: Control, direct: bool, hold_result: float) -> void:
	var cycle: int = int(_state(career)["cycle"])
	await _press(career, "LaunchCareerDirect" if direct else "LaunchCareerMatch")
	var screen: Control = career._match_screen
	if not is_instance_valid(screen):
		_fail("Career match did not open")
		return
	if direct:
		await _take_at_bat(screen)
	else:
		await _hold(hold_result)
	await _press(screen, "Finish")
	for frame in 150:
		if _state(career)["cycle"] > cycle:
			break
		await process_frame
	if _state(career)["cycle"] == cycle:
		_fail("Match result was not saved")
		return
	await _hold(hold_result)
	await _press(screen, "Back")


func _take_at_bat(screen: Control) -> void:
	for attempt in 45:
		if is_instance_valid(screen._batting_screen):
			break
		screen._on_timeout()
		await process_frame
	var batting: Control = screen._batting_screen
	if not is_instance_valid(batting):
		_fail("Career athlete's direct batting screen missing")
		return
	batting.clock = _capture_clock
	batting._pitch_start = _capture_clock()
	var swung_at := -1
	var swings := 0
	for frame in FPS * 13:
		if not is_instance_valid(screen._batting_screen):
			break
		var pitch: Dictionary = batting._game.pitch
		var impact: float = batting._game.preparation() + pitch["flight"]
		var elapsed := float(_capture_clock() - batting._pitch_start) / 1000000.0
		if batting._game.phase == Practice.Phase.FLIGHT and elapsed >= impact \
				and swung_at != batting._pitch_start:
			swung_at = batting._pitch_start
			batting.get_node("%Swing").pressed.emit()
			swings += 1
		await process_frame
	if swings == 0 or is_instance_valid(screen._batting_screen):
		_fail("Direct plate appearance did not settle from the swing input")
	print("Official direct at bat settled: swings=", swings)


func _capture_clock() -> int:
	return int(Engine.get_process_frames() * 1000000.0 / FPS)


func _state(career: Control) -> Dictionary:
	return career._store.state()["pro"]


func _hold(seconds: float) -> void:
	for frame in roundi(seconds * FPS):
		await process_frame


func _press(parent: Node, name: String) -> void:
	var button := parent.find_child(name, true, false) as BaseButton
	if not is_instance_valid(button) or button.disabled:
		_fail("Unavailable capture action " + name)
		return
	await _scroll_to(button)
	button.pressed.emit()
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


func _fail(message: String) -> void:
	_failed = true
	push_error(message)
	quit(1)
