extends SceneTree
## PB-DEV-001 character lab stills: opens the lab from the developer panel of the main scene (separate test save
## folder) and saves one PNG per scenario. Display only; run under xvfb with the OpenGL renderer:
##   xvfb-run -a godot --path . --rendering-driver opengl3 --fixed-fps 30 --script res://tests/character_lab_capture.gd -- <dir> [player_id]

const SHOTS := [["menu", "", 10], ["running", "running", 150], ["fielding", "fielding", 120], ["effects-contact", "effects", 37],
	["effects-home-run", "effects", 120], ["pitch-bat", "pitch_bat", 34], ["broadcast", "broadcast", 24], ["auto", "auto", 140],
	["home-run", "home_run", 0]]

var _dir := ""
var _player := "signature-crimson-blade"
var _main: Control


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_dir = args[0] if args.size() > 0 else "user://character-lab-capture"
	if args.size() > 1:
		_player = args[1]
	_run.call_deferred()


func _run() -> void:
	TranslationServer.set_locale("ko")
	DisplayServer.window_set_size(Vector2i(720, 1280))
	root.size = Vector2i(720, 1280)
	DirAccess.make_dir_recursive_absolute(_dir)
	_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	_main.save_directory = "user://profile-dev/test-lab-capture-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(_main)
	await process_frame
	_main._toggle_settings()
	_main._toggle_developer()
	_main._open_character_lab()
	var lab: Control = _main._character_lab
	lab.select_character(_player)
	for shot in SHOTS:
		var scenario: String = shot[1]
		if scenario.is_empty():
			lab.close_scenario()
		elif lab.scenario != scenario:
			lab.open_scenario(scenario)
		if scenario == "home_run":
			await _until_cut_in(lab)
		else:
			for frame in int(shot[2]):
				await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_dir.path_join("lab-%s.png" % shot[0]))
		print("SHOT ", shot[0], " status=", lab._status.text)
	lab.close_scenario()
	var folder := ProjectSettings.globalize_path(_main.save_directory)
	_main.queue_free()
	await process_frame
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)
	quit()


func _until_cut_in(lab: Control) -> void:
	for frame in 30 * 120:
		await process_frame
		var screen: Control = lab.match_screen()
		if screen == null or not is_instance_valid(screen._batting_screen):
			continue
		var cut_in: Control = screen._batting_screen._cut_in
		if cut_in != null and cut_in.is_showing_cut_in():
			for wait in 12:
				await process_frame
			return
	printerr("No home-run cut-in within the frame budget")
