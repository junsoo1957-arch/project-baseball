extends SceneTree
## Renders the real lobby, career and match scenes with an isolated Build 32 review profile.

const Main = preload("res://scenes/main/main.tscn")
const Store = preload("res://scripts/infrastructure/career_store.gd")
const BUILD32 := "res://tests/fixtures/pb_integration_012/draft_ready.json"
const FPS := 24

var _missing := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(360, 640)
	var args := OS.get_cmdline_user_args()
	var tryout := "--tryout" in args
	var resume := "--resume" in args
	var main := Main.instantiate()
	main.save_directory = "user://draft-video-manager"
	main.career_directory = "user://draft-video-tryout" if tryout else "user://draft-video-contract"
	if not resume:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(main.career_directory))
		var file := FileAccess.open(main.career_directory.path_join(Store.FILE), FileAccess.WRITE)
		file.store_string(FileAccess.get_file_as_string(BUILD32))
		file.close()
	root.add_child(main)
	await _hold(0.45)
	await _press(main.get_node("%Lobby"), "Career")
	var career: Control = main._career_screen
	var manager: Dictionary = main._store.snapshot()
	if resume:
		var restored: Dictionary = career._store.state()
		await _hold(2.0)
		print("Fresh process restored pro home: ", restored["stage"] == "pro_home")
		quit(int(_missing or restored["stage"] != "pro_home"))
		return
	await _hold(1.8)
	await _press(career, "ResolveCareerDraft")
	await _hold(2.5)
	if tryout:
		await _press(career, "WaitCareerOffer")
		await _hold(0.95)
		await _press(career, "WaitCareerOffer")
		await _hold(1.8)
		await _press(career, "ScheduleCareerTryout")
		await _hold(1.4)
		await _press(career, "LaunchCareerMatch")
		var match_screen: Control = career._match_screen
		await _hold(2.0)
		await _press(match_screen, "Finish")
		for frame in 160:
			if career._store.state()["stage"] != "tryout_ready":
				break
			await process_frame
		await _hold(1.0)
		await _press(match_screen, "Back")
		await _hold(1.6)
		var result: Dictionary = career._store.state()
		var receipt: Dictionary = result["draft"]["attempts"]["1"].get("receipt", {})
		print("Expired offer reopened no contract; actual tryout recorded: ", not receipt.is_empty())
		var manager_unchanged: bool = main._store.snapshot() == manager
		print("Manager snapshot unchanged: ", manager_unchanged)
		quit(int(_missing or receipt.is_empty() or result["draft"].has("contract") or not manager_unchanged))
		return
	await _press(career, "AcceptCareerOffer")
	await _hold(1.1)
	var popup: ConfirmationDialog = career.find_children("*", "ConfirmationDialog", true, false).front()
	popup.get_ok_button().pressed.emit()
	await _hold(1.6)
	await _press(career, "BeginCareerWelcome")
	for page in 3:
		await _hold(1.1)
		await _press(career, "AdvanceCareerWelcome")
	await _hold(2.2)
	var manager_unchanged: bool = main._store.snapshot() == manager
	print("Manager snapshot unchanged: ", manager_unchanged)
	quit(int(_missing or career._store.state()["stage"] != "pro_home" or not manager_unchanged))


func _hold(seconds: float) -> void:
	for frame in roundi(seconds * FPS):
		await process_frame


func _press(parent: Node, id: String) -> void:
	var button := parent.find_child(id, true, false) as BaseButton
	if button == null:
		_missing = true
		push_error("Missing button " + id)
		quit(1)
		return
	var ancestor := button.get_parent()
	while ancestor != null and ancestor is not ScrollContainer:
		ancestor = ancestor.get_parent()
	if ancestor != null:
		ancestor.ensure_control_visible(button)
	await process_frame
	button.pressed.emit()
	await process_frame
