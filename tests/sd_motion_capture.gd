extends SceneTree
## Run this scene-tree script on a graphics display to export a fixture animation.

const Auto = preload("res://scripts/services/auto_match.gd")
const Practice = preload("res://scripts/domain/batting_practice.gd")
const FPS := 30
var _directory := ""
var _clock := 1000000


func _initialize() -> void:
	call_deferred("_capture")


func _capture() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			_directory = argument.trim_prefix("--capture-dir=")
	if _directory.is_empty() or DisplayServer.get_name() == "headless":
		printerr("A graphics display and --capture-dir are required.")
		quit(1)
		return
	var main_scene: PackedScene = load("res://scenes/main/main.tscn")
	var main := main_scene.instantiate()
	main.save_directory = "user://motion-capture-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(main)
	main.get_node("%Lobby").get_node("%BattingPractice").pressed.emit()
	var screen := main.get_node("BattingScreen")
	screen.clock = func() -> int: return _clock
	screen.get_node("%Pitch").select(1)
	screen.get_node("%Start").pressed.emit()
	var practice: Practice = screen._game
	practice.pitch["target"] = Vector2.ZERO
	practice._settings["contact_base"] = 1.0
	practice._settings["contact_skill_weight"] = 0.0
	practice._settings["foul_base"] = 0.0
	practice._settings["hit_base"] = 1.0
	practice._settings["extra_base"] = 0.0
	practice._settings["power_weight"] = 0.0
	practice._settings["timing_extra_bonus"] = 0.0
	var arrival := practice.preparation() + float(practice.pitch["flight"])
	var did_swing := false
	for frame in 82:
		var elapsed := float(frame) / FPS
		if not did_swing and elapsed >= arrival:
			_clock = screen._pitch_start + int(arrival * 1000000.0)
			screen._swing()
			did_swing = true
		_clock = screen._pitch_start + int(elapsed * 1000000.0)
		screen._process(0.0)
		if not await _frame(frame):
			quit(1)
			return
	if practice.result()["outcome"] != "single":
		printerr("Motion fixture did not produce its expected contact.")
		quit(1)
		return
	screen.get_node("%Back").pressed.emit()
	await process_frame
	main.get_node("%Lobby").get_node("%PlayMatch").pressed.emit()
	var play := main.get_node("PlayMatchScreen")
	play.get_node("%Mode").select(0)
	play.get_node("%Start").pressed.emit()
	var game: Auto = play._game
	for pitch in 3:
		game._apply("walk", false)
		play._refresh()
	game._apply("double", false)
	play._refresh()
	for frame in range(82, 112):
		if not await _frame(frame):
			quit(1)
			return
	play.get_node("%Back").pressed.emit()
	await process_frame
	main._on_effect_preview_pressed()
	screen = main.get_node("BattingScreen")
	screen._select_stadium(1)
	if not await _frame(112):
		quit(1)
		return
	screen._select_stadium(2)
	if not await _frame(113):
		quit(1)
		return
	var storage := ProjectSettings.globalize_path(main.save_directory)
	main.queue_free()
	await process_frame
	for filename in DirAccess.get_files_at(storage):
		DirAccess.remove_absolute(storage.path_join(filename))
	DirAccess.remove_absolute(storage)
	print("Captured 112 motion frames and 2 stadium previews.")
	quit()


func _frame(index: int) -> bool:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	return image != null and image.save_png(_directory.path_join("frame%03d.png" % index)) == OK
