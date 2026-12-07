extends SceneTree
## Captures the current match screens (spectator and direct batting) through the real main scene.
## Design reference only: it drives the screens the way a player does and changes no game state rules.
## Usage: xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/match_capture.gd -- \
##   --capture-dir=/abs/dir [--prefix=before] [--seed=11]
## Clip: add --write-movie out.avi and --fixed-fps 30, then pass -- --clip=40 [--speed=1] [--seed=11]

const Skins := preload("res://scripts/ui/characters/character_skins.gd")
const WINDOWS := {
	"720x1280": Vector2i(720, 1280),
	"360x800": Vector2i(360, 800),
	"fold-open-1068x1280": Vector2i(1068, 1280),
	"fold-cover-720x1840": Vector2i(720, 1840),
	"small-340x400": Vector2i(340, 400),
}

var _capture_dir := ""
var _prefix := "match"
var _seed := 0
var _clip := 0.0
var _speed := 1
var _main: Control
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--clip="):
			_clip = float(argument.trim_prefix("--clip="))
		if argument.begins_with("--speed="):
			_speed = int(argument.trim_prefix("--speed="))
		if argument.begins_with("--seed="):
			_seed = int(argument.trim_prefix("--seed="))
		if argument == "--demo-skins":
			# PB-CHAR-002: per-player demo skins (cellist, dice pitcher, chef, fox) for the test club.
			Skins.register(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/character_demo/skins.json")))
		if argument.begins_with("--player-skin="):
			# PB-CHAR-ASSET-001: dress one test-club player (original id) in a skin, e.g. test-ash:encore.
			var pair := argument.trim_prefix("--player-skin=").split(":")
			Skins.register({"players": {pair[0]: pair[1]}})
		for key in ["capture-dir", "prefix"]:
			if argument.begins_with("--%s=" % key):
				set("_" + key.replace("-", "_"), argument.trim_prefix("--%s=" % key))
	if _clip > 0.0:
		await _record_clip()
		return
	if _capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		printerr("Match capture needs --capture-dir and a display (for example xvfb-run).")
		quit(1)
		return
	TranslationServer.set_locale("ko")
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	_main.save_directory = "user://test-match-capture-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(_main)
	await process_frame
	await _spectator()
	await _direct()
	_main.queue_free()
	await process_frame
	quit(1 if _failures else 0)


## Plays an automatic match for --clip seconds at --speed (run with --write-movie to record it).
func _record_clip() -> void:
	TranslationServer.set_locale("ko")
	_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	_main.save_directory = "user://test-match-clip-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(_main)
	await process_frame
	_main._on_lobby_route(&"auto")
	var screen: Control = _main._play_screen
	if _seed > 0:
		screen._game._rng.seed = _seed
	screen._set_speed([1, 2, 4].find(_speed))
	await create_timer(_clip).timeout
	_main.queue_free()
	await process_frame
	quit()


func _spectator() -> void:
	_resize(WINDOWS["720x1280"])
	_main._on_lobby_route(&"auto")
	var screen: Control = _main._play_screen
	if _seed > 0:
		screen._game._rng.seed = _seed
	await _frames(6)
	await _shot("auto-start-720x1280")
	if screen.get_node_or_null("%MatchDirector") == null:
		await _legacy_hit(screen)
	else:
		await _key_moments(screen)
	for id in ["360x800", "fold-open-1068x1280", "fold-cover-720x1840", "small-340x400"]:
		_resize(WINDOWS[id])
		await _frames(4)
		await _shot("auto-" + id)
	_resize(WINDOWS["720x1280"])
	await _frames(4)
	screen._view.get_node("%LogToggle").button_pressed = true
	await _frames(4)
	await _shot("auto-log-720x1280")
	screen._view.get_node("%LogToggle").button_pressed = false
	screen._finish()
	for guard in 600:
		await process_frame
		if screen._game.phase == screen.AutoMatch.Phase.FINAL and not screen._finishing:
			break
	await _frames(6)
	await _shot("auto-final-720x1280")
	screen._back()
	await _frames(4)


## Before PB-ART-003: catch the first extra-base hit a few frames after it is committed.
func _legacy_hit(screen: Control) -> void:
	var seen := -1
	for guard in 2400:
		await process_frame
		var events: Array = screen._game.recent_events()
		if events.is_empty() or screen._game.plate_appearances == seen:
			continue
		seen = screen._game.plate_appearances
		var latest: Dictionary = events[0]
		if latest.get("outcome", "") in ["double", "triple", "home_run"] and screen._game.plate_appearances > 6:
			await _frames(5)
			await _shot("auto-hit-720x1280")
			break


## PB-ART-003: follow the MatchDirector's cues and shoot each kind of moment once at a fixed share of it.
func _key_moments(screen: Control) -> void:
	var director: Node = screen.get_node("%MatchDirector")
	var overlay: Control = screen._view.get_node("%Highlight")
	var wanted := {"pitch": true, "hit": true, "strikeout": true, "homerun": true, "inning": true, "scoring": true}
	var seen := -1
	for guard in 60 * 200:
		if wanted.is_empty() or not screen._game.is_active():
			break
		await process_frame
		if screen._game.plate_appearances == seen or not director.is_playing():
			continue
		seen = screen._game.plate_appearances
		var cue: Dictionary = director.current()
		var motion := float(cue.get("motion", 0.0))
		if motion <= 0.0:
			continue
		var shot := ""
		var wait := 0.0
		if cue["kind"] == "home_run" and wanted.has("homerun"):
			shot = "homerun"
			wait = -1.0
		elif cue["kind"] == "scoring" and wanted.has("scoring"):
			shot = "scoring"
			wait = motion * 0.5
		elif cue["kind"] in ["hit", "extra_base"] and wanted.has("hit"):
			shot = "hit"
			wait = motion * 0.42
		elif cue["outcome"] == "strikeout" and wanted.has("strikeout"):
			shot = "strikeout"
			wait = motion * 0.5
		elif cue.get("half_ended", false) and wanted.has("inning"):
			shot = "inning"
			wait = float(cue["hold"]) - 0.22 / screen._game.speed
		elif wanted.has("pitch") and seen > 2:
			shot = "pitch"
			wait = motion * 0.14
		if shot.is_empty():
			continue
		if wait < 0.0:
			for frame in 240:
				await process_frame
				if overlay.is_showing_cut_in():
					break
			await create_timer(0.35).timeout
		else:
			await create_timer(wait).timeout
		await _shot("auto-%s-720x1280" % shot)
		wanted.erase(shot)
	if not wanted.is_empty():
		print("Moments not seen in this match: ", ", ".join(PackedStringArray(wanted.keys())))


func _direct() -> void:
	_resize(WINDOWS["720x1280"])
	_main._on_lobby_route(&"manual")
	var screen: Control = _main._play_screen
	var batting: Control
	for guard in 900:
		await process_frame
		if is_instance_valid(screen._batting_screen):
			batting = screen._batting_screen
			break
	if batting == null:
		printerr("Direct batting did not open")
		_failures += 1
		return
	await _frames(8)
	await _shot("direct-prepare-720x1280")
	# Catch the ball in flight, then swing near the plate so the contact effect shows.
	var swung := false
	for guard in 600:
		await process_frame
		var game = batting._game
		if game == null or game.phase != game.Phase.FLIGHT:
			continue
		var flight := float(game.pitch["flight"])
		var time: float = batting._seconds(int(batting.clock.call()) - batting._pitch_start) - game.preparation()
		if time > flight * .5 and not swung:
			await _shot("direct-flight-720x1280")
			swung = true
		if swung and time >= flight - .02:
			batting._swing()
			break
	await _frames(4)
	await _shot("direct-contact-720x1280")
	await _frames(14)
	await _shot("direct-result-720x1280")
	for id in ["360x800", "fold-open-1068x1280"]:
		_resize(WINDOWS[id])
		await _frames(4)
		await _shot("direct-" + id)
	_resize(WINDOWS["720x1280"])


func _resize(size: Vector2i) -> void:
	DisplayServer.window_set_size(size)
	root.size = size


func _frames(count: int) -> void:
	for index in count:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := _capture_dir.path_join("%s-%s.png" % [_prefix, name])
	if root.get_texture().get_image().save_png(path) != OK:
		printerr("Capture failed: " + path)
		_failures += 1
	else:
		print("Captured ", path)
