extends SceneTree
## Records the real lobby, hero-only direct batting, a second automatic fixture and a fresh-process reload.

const Main = preload("res://scenes/main/main.tscn")
const Store = preload("res://scripts/infrastructure/career_store.gd")
const FPS := 30
const PLAYER := {"name": "정하준", "number": 11, "position": "SS", "throws": "R", "bats": "R",
	"appearance": "burgundy", "talent": "contact", "background": "unknown", "goal": "team"}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(360, 640)
	var main := Main.instantiate()
	main.save_directory = "user://career-progress-capture-manager"
	main.career_directory = "user://career-progress-capture"
	root.add_child(main)
	await _hold(0.9)
	var resume := "--resume" in OS.get_cmdline_user_args()
	if not resume:
		var store := Store.new(main.career_directory)
		store.open()
		if not (store.opening_step(true) and store.register_athlete(PLAYER) and store.train("contact")
				and store.prepare_match() and store.choose_dialogue("joker", "friend")):
			push_error("Capture preparation failed")
			quit(1)
			return
	await _press(main.get_node("%Lobby"), "Career")
	var career: Control = main._career_screen
	if resume:
		var saved: bool = career._store.state()["progress"]["games"] == 2
		print("Fresh process confirmed two settled fixtures: ", saved)
		await _hold(3.0)
		quit(int(not saved))
		return
	await _hold(1.7)
	await _press(career, "LaunchCareerDirect")
	var match_screen: Control = career._match_screen
	match_screen._set_speed(2)
	var batting: Control
	for frame in range(240):
		if is_instance_valid(match_screen._batting_screen):
			batting = match_screen._batting_screen
			break
		await process_frame
	var played := false
	if batting != null:
		var clock := {"time": batting._pitch_start}
		batting.clock = func(): return clock["time"]
		var count: int = match_screen._game.plate_appearances
		for frame in range(500):
			if not is_instance_valid(match_screen._batting_screen):
				break
			clock["time"] += roundi(1000000.0 / FPS)
			var target: int = batting._pitch_start + roundi((batting._game.preparation()
				+ float(batting._game.pitch["flight"])) * 1000000.0)
			if not batting._recorded and int(clock["time"]) >= target:
				batting.get_node("%Swing").pressed.emit()
			await process_frame
		played = match_screen._game.plate_appearances == count + 1 \
			and match_screen._game.recent_events()[0].get("source") == "direct"
	if not played:
		push_error("Hero swing did not settle through the live field")
		quit(1)
		return
	await _hold(0.65)
	await _finish_and_back(career)
	await _hold(2.2)
	await _press(career, "NextCareerTraining")
	await _hold(1.25)
	await _press(career, "Training_power")
	await _hold(1.25)
	await _press(career, "PrepareMatch")
	await _press(career, "Story_respect")
	await _hold(1.3)
	await _press(career, "LaunchCareerMatch")
	await _hold(1.6)
	await _finish_and_back(career)
	await _hold(3.0)
	var profile: Dictionary = career._store.state()
	print("Direct fixture settled: ", played, "; finalized games: ", profile["progress"]["games"],
		"; cumulative match XP: ", profile["progress"]["match_xp"], "; power: ", profile["skills"]["power"])
	quit(int(profile["progress"]["games"] != 2))


func _finish_and_back(career: Control) -> void:
	var match_screen: Control = career._match_screen
	if not match_screen._game.pending_offer().is_empty():
		await _press(match_screen, "OfferFinish")
	else:
		await _press(match_screen, "Finish")
	for frame in range(180):
		if career._store.state().get("stage") == "complete":
			break
		await process_frame
	await _hold(1.35)
	await _press(match_screen, "Back")


func _hold(seconds: float) -> void:
	for frame in roundi(seconds * FPS):
		await process_frame


func _press(parent: Node, id: String) -> void:
	var button := parent.find_child(id, true, false) as BaseButton
	if button == null:
		push_error("Capture could not find button " + id)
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
