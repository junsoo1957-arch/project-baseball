extends SceneTree
## PB-UI-006: the redesigned career home and story views drive the same store steps through the same button names,
## draw only flat styles, fit the 720 px portrait width and never change the save by being drawn.

const Main = preload("res://scenes/main/main.tscn")
const Store = preload("res://scripts/infrastructure/career_store.gd")
const Setup = preload("res://scripts/services/career_setup.gd")
const PRO_V4 := "res://tests/fixtures/pb_career_004/pro_home.json"
const PRO_V5 := "res://tests/fixtures/pb_career_005/completed_debut.json"
const PLAYER := {"name": "정하준", "number": 11, "position": "SS", "throws": "R", "bats": "R",
	"appearance": "navy", "talent": "balanced", "background": "unknown", "goal": "team"}
const PRESENTATION := "res://data/ui/career_presentation.json"
var _failures := 0
var _base: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(720, 1280)
	_base = "user://pb-ui-006-test-" + Crypto.new().generate_random_bytes(8).hex_encode()
	_presentation_data()
	await _amateur_flow()
	await _pitcher_home()
	await _pro_flow()
	await _mentor_flow()
	print("PB-UI-006 career home and story views: failures=%d" % _failures)
	quit(int(_failures > 0))


func _presentation_data() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PRESENTATION))
	_check(data is Dictionary, "presentation JSON parses")
	if not data is Dictionary:
		return
	for key in data["backgrounds"]:
		_check(ResourceLoader.exists(data["backgrounds"][key]), "background exists: " + key)
	for scene in ["joker", "phantom", "encore", "closing", "pro_plan", "mentor"]:
		var look: Dictionary = data["scenes"].get(scene, {})
		_check(not look.is_empty() and data["backgrounds"].has(look.get("background", "")), "scene look: " + scene)
		_check(load("res://scripts/ui/characters/character_skins.gd").has_skin(look.get("skin", "")),
			"scene skin exists: " + scene)


func _amateur_flow() -> void:
	var directory := _base.path_join("amateur")
	var store := Store.new(directory)
	store.open()
	_check(store.opening_step(true) and store.register_athlete(PLAYER), "fresh D0 profile")
	var main := await _open(directory)
	var career: Control = main._career_screen
	var saved: Dictionary = career._store.state()
	_check(_mode(career) == "home" and _has(career, "CareerHero") and _has(career, "LeaveCareer"), "D0 opens the new home")
	for action in ["contact", "power", "discipline", "balanced_training", "rest"]:
		_check(_has(career, "Training_" + action), "training tile " + action)
	_flat_and_fitting(career, "amateur home")
	career._render()
	_check(career._store.state() == saved, "drawing the home does not change the save")
	_press(career, "Training_contact")
	_check(career._store.state()["stage"] == "training_result" and not career._modern, "training result stays classic")
	_press(career, "PrepareMatch")
	await process_frame
	_check(career._store.pending_dialogue() == "joker" and _mode(career) == "story", "joker conversation opens full screen")
	_check(_has(career, "Speaker") and _has(career, "StoryDock") and _has(career, "LeaveCareer"), "story frame parts")
	for id in ["friend", "rival", "effort"]:
		_check(_has(career, "Story_" + id), "story choice " + id)
	_flat_and_fitting(career, "story")
	_check(_inside(career, "StoryDock"), "dialogue dock inside the screen")
	_press(career, "Story_friend")
	await process_frame
	_check(career._store.state()["tournament"]["choices"].get("joker") == "friend", "choice saved by the store")
	_check(_mode(career) == "home" and _has(career, "LaunchCareerDirect") and _has(career, "LaunchCareerMatch"),
		"match day home offers direct and auto")
	_flat_and_fitting(career, "match day home")
	_press(career, "LeaveCareer")
	await process_frame
	_check(main.get_node("%Lobby").is_visible_in_tree(), "back to the manager lobby")
	main.queue_free()
	await process_frame


func _pitcher_home() -> void:
	var directory := _base.path_join("pitcher")
	var store := Store.new(directory)
	store.open()
	var player := PLAYER.merged({"position": "SP"}, true)
	_check(store.opening_step(true) and store.register_athlete(player) and store.train("rest")
		and store.prepare_match() and store.choose_dialogue("joker", "rival"), "pitcher reaches D1 match day")
	var main := await _open(directory)
	var career: Control = main._career_screen
	_check(_mode(career) == "home" and _has(career, "LaunchCareerMatch") and not _has(career, "LaunchCareerDirect"),
		"starting pitcher has no direct batting")
	main.queue_free()
	await process_frame


func _pro_flow() -> void:
	var directory := _base.path_join("pro")
	_copy(PRO_V4, directory)
	var main := await _open(directory)
	var career: Control = main._career_screen
	_check(_mode(career) == "story" and _has(career, "Speaker"), "EP.09 coach talk is a story view")
	for plan in ["strength", "balance", "recover"]:
		_check(_has(career, "ProPlan_" + plan), "plan choice " + plan)
	_press(career, "ProPlan_balance")
	await process_frame
	_check(career._store.state()["pro"]["plan"] == "balance" and _mode(career) == "home", "plan saved, pro home shown")
	for action in ["rest", "balanced_training", "contact", "power", "discipline"]:
		_check(_has(career, "ProTrain_" + action), "pro training tile " + action)
	_flat_and_fitting(career, "pro home")
	var day := int(career._store.state()["pro"]["day"])
	_press(career, "ProTrain_rest")
	await process_frame
	_check(int(career._store.state()["pro"]["day"]) == day + 1 and career._status.visible
		and career._status.text.begins_with("훈련 XP"), "pro training advances one day and shows the receipt")
	main.queue_free()
	await process_frame


func _mentor_flow() -> void:
	var directory := _base.path_join("mentor")
	_copy(PRO_V5, directory)
	var main := await _open(directory)
	var career: Control = main._career_screen
	var saved: Dictionary = career._store.state()
	_check(_mode(career) == "home" and _has(career, "ProDebut") and _has(career, "LaunchCareerMatch") == false,
		"pro home lists the seen debut on a training day")
	_flat_and_fitting(career, "pro home with story menu")
	_press(career, "ProDebut")
	await process_frame
	_check(not career._modern and _has(career, "BackToProHome"), "EP.11 record stays on the classic page")
	_press(career, "BackToProHome")
	await process_frame
	_check(_mode(career) == "home", "back to the new pro home")
	# EP.10 through the same call its tile makes (this save already answered it, so the tile is not offered).
	career._open_pro_story("public")
	await process_frame
	_check(_mode(career) == "story" and _has(career, "ProMentor_team") and _has(career, "BackToProHome"),
		"EP.10 opens as a story view")
	_flat_and_fitting(career, "EP.10 story")
	_press(career, "BackToProHome")
	await process_frame
	_check(_mode(career) == "home" and career._store.state() == saved, "visiting pages changes nothing")
	main.queue_free()
	await process_frame


func _open(directory: String) -> Node:
	var main := Main.instantiate()
	main.save_directory = _base.path_join("manager")
	main.career_directory = directory
	root.add_child(main)
	await process_frame
	(main.get_node("%Lobby").get_node("%Career") as Button).pressed.emit()
	for frame in 3:
		await process_frame
	return main


func _mode(career: Control) -> String:
	if not career._modern:
		return "classic"
	return "story" if career._shell.find_child("Speaker", true, false) != null else "home"


func _has(career: Control, id: String) -> bool:
	return is_instance_valid(career._shell) and career._shell.find_child(id, true, false) != null


func _press(career: Control, id: String) -> void:
	var button := career._shell.find_child(id, true, false) as Button
	_check(button != null, "button " + id)
	if button != null:
		button.pressed.emit()


func _inside(career: Control, id: String) -> bool:
	var node := career._shell.find_child(id, true, false) as Control
	var screen := Rect2(Vector2.ZERO, Vector2(root.size))
	return node != null and screen.grow(1.0).encloses(node.get_global_rect())


## No textured (glossy) styles, touch targets at least 58 px, nothing wider than the screen.
func _flat_and_fitting(career: Control, where: String) -> void:
	var textured := 0
	var small := 0
	var wide := 0
	for node in _all(career._shell):
		var control := node as Control
		if control == null or not control.is_visible_in_tree():
			continue
		for name in ["panel", "normal", "hover", "pressed"]:
			if control.has_theme_stylebox_override(name) and control.get_theme_stylebox(name) is StyleBoxTexture:
				textured += 1
		if control is Button and control.size.y < 58.0:
			small += 1
		if control.get_global_rect().end.x > root.size.x + 1.0 and not control is TextureRect \
				and control.get_parent() != career._shell:
			wide += 1
	_check(textured == 0, where + ": flat styles only (%d textured)" % textured)
	_check(small == 0, where + ": buttons at least 58 px tall (%d smaller)" % small)
	_check(wide == 0, where + ": nothing wider than 720 px (%d)" % wide)


func _all(node: Node) -> Array:
	var found := [node]
	for child in node.get_children():
		found.append_array(_all(child))
	return found


func _copy(source: String, directory: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var file := FileAccess.open(directory.path_join(Store.FILE), FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(source))
	file.close()


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: " + message)
		_failures += 1
