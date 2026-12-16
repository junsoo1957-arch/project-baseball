extends SceneTree

const Main = preload("res://scenes/main/main.tscn")
const Store = preload("res://scripts/infrastructure/career_store.gd")
const DraftFixture := "res://tests/fixtures/pb_integration_012/draft_ready.json"
const DebutFixture := "res://tests/fixtures/pb_career_005/completed_debut.json"
const ATHLETE := {"name": "정하준", "number": 11, "position": "SS", "throws": "R", "bats": "R",
	"appearance": "navy", "talent": "balanced", "background": "unknown", "goal": "team"}

var _base := "user://career-story-" + Crypto.new().generate_random_bytes(8).hex_encode()
var _main: Control
var _career: Control
var _failures := 0


class FaultStore extends Store:
	var fail_primary := false

	func _rename(from: String, to: String) -> Error:
		return ERR_CANT_CREATE if fail_primary and to.ends_with(Store.FILE) else super._rename(from, to)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(360, 800)
	await _amateur()
	await _welcome()
	await _debut()
	print("PB-STORY-PRESENT-001 failures=%d" % _failures)
	quit(int(_failures > 0))


func _amateur() -> void:
	var directory := _base.path_join("amateur")
	var store := Store.new(directory)
	store.open()
	_check(store.opening_step(true) and store.register_athlete(ATHLETE) and store.train("contact")
		and store.prepare_match(), "D1 dialogue ready")
	await _open(directory)
	var manager_before: Dictionary = _main._store.snapshot()
	_check(_node("StoryTitleCard").visible and not _career._body.visible, "title opens before choices")
	_tap(InputEventScreenTouch.new())
	_check(not _node("StoryTitleCard").visible, "touch skips title")
	var emulated := InputEventMouseButton.new()
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	_tap(emulated)
	_check(not _career._body.visible, "mouse copy of a touch does not reveal another step")
	_tap()
	_check(_career._body.visible, "next touch reveals the line and choices")
	_press("Story_friend")
	_check(_career._store.state()["tournament"]["choices"].get("joker") == "friend"
		and _node("StoryContinue") != null, "answer is saved before its authored reply")
	_press("StoryContinue")
	_press("LaunchCareerMatch")
	var match_screen: Control = _career._match_screen
	match_screen.get_node("%Finish").pressed.emit()
	for frame in 240:
		if not match_screen._finishing:
			break
		await process_frame
	match_screen.get_node("%Back").pressed.emit()
	await process_frame
	var settled: Dictionary = _career._store.state()
	var receipt: Dictionary = settled["result"]
	var match_id: String = receipt["match_id"]
	_check(settled["stage"] == "complete" and int(settled["progress"]["games"]) == 1
		and _node("SpeakerPlate").get_child(0).text.begins_with("카일 베넷"), "actual result starts D1 postgame")
	var fault := FaultStore.new(directory)
	fault.open()
	fault.fail_primary = true
	_career._store = fault
	_reveal_line()
	_tap()
	_check(_career._story.beat == 0 and fault.story_position("postgame", match_id).is_empty()
		and _career._status.visible, "failed write keeps the current conversation beat")
	fault.fail_primary = false
	_tap()
	_check(_career._story.beat == 1 and int(fault.story_position("postgame", match_id)["beat"]) == 1,
		"the next beat is only shown after saving")
	_check(_main._store.snapshot() == manager_before, "the match and story leave the manager profile intact")
	await _close()
	await _open(directory)
	manager_before = _main._store.snapshot()
	_check(_career._story.beat == 1 and _node("SpeakerPlate").get_child(0).text == "감독", "reopens at saved speaker")
	_press("StoryContinue")
	_check(_node("NextCareerTraining") != null and _career._store.story_position("postgame", match_id)["seen"],
		"leaving the scene goes directly to the original result")
	_check(not _career._store.complete_match(receipt)
		and _career._store.state()["progress"] == settled["progress"], "viewing the scene cannot award the match twice")
	_check(_main._store.snapshot() == manager_before, "resuming the story leaves the manager profile intact")
	await _close()
	await _open(directory)
	_check(_node("NextCareerTraining") != null and _node("StoryBox") == null, "completed postgame does not replay on launch")
	await _close()


func _welcome() -> void:
	var directory := _base.path_join("welcome")
	_copy(DraftFixture, directory)
	var store := Store.new(directory)
	store.open()
	_check(store.resolve_draft() and store.answer_offer("%s:offer:0" % store.state()["athlete"]["id"], true)
		and store.begin_pro_welcome(), "previous v6 contract opens the existing entrance")
	await _open(directory)
	var contract: Dictionary = _career._store.state()["draft"]["contract"]
	_press("AdvanceCareerWelcome")
	await _close()
	await _open(directory)
	_check(_career._store.state()["draft"]["welcome_page"] == 1 and _node("StoryBox") != null,
		"restart resumes the second, already stored entrance page")
	_press("AdvanceCareerWelcome")
	_press("AdvanceCareerWelcome")
	_check(_career._store.state()["stage"] == "pro_home" and _node("ProPlan_balance") != null
		and _career._store.state()["draft"]["contract"] == contract, "entrance goes directly to the coach; contract unchanged")
	await _close()


func _debut() -> void:
	var directory := _base.path_join("debut")
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DebutFixture))
	fixture["pro"]["debut"]["seen"] = false
	_copy(DebutFixture, directory, JSON.stringify(fixture))
	await _open(directory)
	var saved: Dictionary = _career._store.state()["pro"]
	_check(_node("StoryContinue") != null and _node("StoryTitleCard").visible, "unseen debut opens from old save")
	_press("StoryContinue")
	_check(_node("ConfirmProDebut") != null and _career._store.state()["pro"] == saved,
		"debut presentation leaves the official record intact")
	_press("ConfirmProDebut")
	await _close()
	await _open(directory)
	_check(_career._store.state()["pro"]["debut"]["seen"] and _node("StoryBox") == null
		and _career._store.state()["pro"]["book"] == saved["book"], "debut confirmation resumes without changing stats")
	await _close()


func _open(directory: String) -> void:
	_main = Main.instantiate()
	_main.save_directory = _base.path_join("manager")
	_main.career_directory = directory
	root.add_child(_main)
	await process_frame
	_main.get_node("%Lobby").get_node("%Career").pressed.emit()
	_career = _main._career_screen
	await process_frame


func _close() -> void:
	_main.queue_free()
	await process_frame


func _node(id: String) -> Control:
	return _career.find_child(id, true, false) as Control


func _tap(event: InputEvent = null) -> void:
	if event == null:
		event = InputEventMouseButton.new()
	if event is InputEventMouseButton:
		event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	_node("StoryBox").gui_input.emit(event)


func _reveal_line() -> void:
	if _node("StoryTitleCard").visible:
		_tap()
	if _node("StoryLine").visible_ratio < 1.0:
		_tap()


func _press(id: String) -> void:
	var button := _node(id) as Button
	if not _check(button != null, "action " + id):
		return
	for tap in 8:
		if button.is_visible_in_tree() or _node("StoryBox") == null:
			break
		_tap()
	if _check(button.is_visible_in_tree(), "visible action " + id):
		button.pressed.emit()


func _copy(source: String, directory: String, override_text := "") -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var file := FileAccess.open(directory.path_join(Store.FILE), FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(source) if override_text.is_empty() else override_text)
	file.close()


func _check(ok: bool, description: String) -> bool:
	if not ok:
		printerr("FAIL: " + description)
		_failures += 1
	return ok
