extends SceneTree
## Captures the regular lobby route from D0 through the post-evaluation checkpoint.

const Main = preload("res://scenes/main/main.tscn")
const Store = preload("res://scripts/infrastructure/career_store.gd")
const FPS := 30
const PLAYER := {"name": "정하준", "number": 11, "position": "SS", "throws": "R", "bats": "R",
	"appearance": "burgundy", "talent": "balanced", "background": "unknown", "goal": "team"}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(360, 640)
	var main := Main.instantiate()
	main.save_directory = "user://tournament-capture-manager"
	main.career_directory = "user://tournament-capture"
	root.add_child(main)
	await _hold(0.9)
	var resume := "--resume" in OS.get_cmdline_user_args()
	if not resume:
		var store := Store.new(main.career_directory)
		store.open()
		if not (store.opening_step(true) and store.register_athlete(PLAYER)):
			_abort("Could not prepare a fresh D0 profile")
			return
	await _press(main.get_node("%Lobby"), "Career")
	var career: Control = main._career_screen
	if resume:
		var profile: Dictionary = career._store.state()
		var saved: bool = profile.get("stage") == "draft_wait" and profile["tournament"]["matches"].size() == 3
		print("Fresh process restored D7 with three fixture records: ", saved)
		await _hold(2.0)
		await _scroll_to(_text(career, "스토리 진행 기록"))
		await _hold(2.8)
		quit(int(not saved))
		return
	await _training(career, "contact")
	await _hold(2.2)
	await _press(career, "Story_rival")
	await _match(career)
	await _hold(1.25)
	await _press(career, "NextCareerTraining")
	await _training(career, "rest")
	await _hold(2.2)
	await _press(career, "Story_respect")
	await _match(career)
	await _hold(1.3)
	await _press(career, "NextCareerTraining")
	await _hold(2.2)
	await _press(career, "Story_identity")
	await _training(career, "rest")
	await _training(career, "power")
	await _match(career)
	await _scroll_to(_text(career, "최종 평가 ·"))
	await _hold(2.0)
	await _scroll_to(career.find_child("Story_accept", true, false))
	await _hold(1.3)
	await _press(career, "Story_accept")
	await _press(career, "EnterDraftWait")
	await _hold(2.3)
	var profile: Dictionary = career._store.state()
	var saved: bool = profile.get("stage") == "draft_wait"
	print("D0–D7: ", saved, "; match days: ", profile["tournament"]["matches"].keys(),
		"; choices: ", profile["tournament"]["choices"].keys(), "; report: ", profile["tournament"]["evaluation"])
	quit(int(not saved))


func _training(career: Control, action: String) -> void:
	await _hold(1.05)
	await _press(career, "Training_" + action)
	await _hold(0.85)
	await _press(career, "PrepareMatch")


func _match(career: Control) -> void:
	await _hold(1.2)
	await _press(career, "LaunchCareerMatch")
	var match_screen: Control = career._match_screen
	if not is_instance_valid(match_screen):
		_abort("Match scene did not open")
		return
	await _hold(1.4)
	await _press(match_screen, "Finish")
	for frame in range(180):
		if career._store.state().get("stage") == "complete":
			break
		await process_frame
	await _hold(0.85)
	await _press(match_screen, "Back")


func _hold(seconds: float) -> void:
	for frame in roundi(seconds * FPS):
		await process_frame


func _press(parent: Node, id: String) -> void:
	var button := parent.find_child(id, true, false) as BaseButton
	if button == null:
		_abort("Missing button " + id)
		return
	await _scroll_to(button)
	button.pressed.emit()
	await process_frame


func _text(parent: Node, prefix: String) -> Control:
	for node in parent.find_children("*", "Label", true, false):
		if node.text.begins_with(prefix):
			return node
	return null


func _scroll_to(node: Control) -> void:
	if node == null:
		return
	var ancestor := node.get_parent()
	while ancestor != null and ancestor is not ScrollContainer:
		ancestor = ancestor.get_parent()
	if ancestor != null:
		ancestor.ensure_control_visible(node)
	await process_frame


func _abort(message: String) -> void:
	push_error(message)
	quit(1)
