extends SceneTree
## Renders the real league screen through the main scene for before/after comparison and video frames.
## Usage: xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/league_capture.gd -- \
##   --capture-dir=/abs/dir [--prefix=after] [--mode=shots|video]
## Video mode should run with --fixed-fps 30 --write-movie /abs/dir/frame.png so every animation frame is kept.
## Seasons are simulated by the real league session. A new profile gets a new club id and so a different season;
## --mode=ceremony looks for a season the club wins (and one it does not) by playing a copy of the profile first,
## then plays the untouched profile through the screen.

const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Session = preload("res://scripts/services/league_session.gd")

const WINDOWS := {
	"720x1280": Vector2i(720, 1280),
	"fold-cover-720x1840": Vector2i(720, 1840),
	"fold-open-1068x1280": Vector2i(1068, 1280),
	"360x800": Vector2i(360, 800),
}

var _capture_dir := ""
var _prefix := "league"
var _mode := "shots"
var _main: Control
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		for key in ["capture-dir", "prefix", "mode"]:
			if argument.begins_with("--%s=" % key):
				set("_" + key.replace("-", "_"), argument.trim_prefix("--%s=" % key))
	if _capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		printerr("League capture needs --capture-dir and a display (for example xvfb-run).")
		quit(1)
		return
	TranslationServer.set_locale("ko")
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	if _mode == "ceremony":
		await _ceremonies()
		quit(1 if _failures else 0)
		return
	var folder := ""
	if _mode == "video":
		folder = _season_folder(true)
	_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	_main.save_directory = folder if not folder.is_empty() else "user://test-league-capture-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(_main)
	await process_frame
	if _mode == "video":
		await _video()
	else:
		await _shots()
	_main.queue_free()
	await process_frame
	quit(1 if _failures else 0)


func _open() -> Control:
	_main.get_node("%Lobby").get_node("%LeagueTab").pressed.emit()
	await _settle()
	return _main.get_node("LeagueScreen")


func _close(screen: Control) -> void:
	screen.back_requested.emit()
	await _settle()


func _shots() -> void:
	_resize(WINDOWS["720x1280"])
	var screen := await _open()
	await _shot("start-720x1280")
	_close_overlays(screen)
	# Ten rounds at high speed, then the same mid-season screen on every window.
	await _automatic(screen, 2, 1)
	await _close(screen)
	for id in WINDOWS:
		_resize(WINDOWS[id])
		screen = await _open()
		await _shot("standings-" + id)
		if id == "720x1280":
			for tab in [1, 2, 3]:
				screen._select_tab(tab)
				await _settle()
				await _shot("tab%d-%s" % [tab, id])
			screen._select_tab(0)
			await _settle()
		await _close(screen)
	_resize(WINDOWS["720x1280"])
	screen = await _open()
	# Normal-speed automatic run, caught while it is still playing.
	screen._ranges.select(1)
	screen._speed.select(0)
	screen._auto.pressed.emit()
	await _frames(40)
	await _shot("auto-normal-720x1280")
	await _idle(screen)
	await _settle()
	screen._ranges.select(3)
	screen._speed.select(1)
	screen._auto.pressed.emit()
	await _frames(25)
	await _shot("auto-fast-720x1280")
	await _idle(screen)
	await _frames(45)
	await _shot("season-end-720x1280")
	_close_overlays(screen)
	await _settle()
	await _shot("season-complete-720x1280")
	for id in ["fold-cover-720x1840", "fold-open-1068x1280", "360x800"]:
		_resize(WINDOWS[id])
		await _settle()
		await _shot("season-complete-" + id)
	_resize(WINDOWS["720x1280"])
	await _settle()
	screen._restart.pressed.emit()
	await _settle()
	await _shot("next-season-720x1280")


func _video() -> void:
	_resize(WINDOWS["720x1280"])
	var screen := await _open()
	await _frames(40)
	_close_overlays(screen)
	screen._next.pressed.emit()
	await _idle(screen)
	await _frames(30)
	screen._ranges.select(1)
	screen._speed.select(0)
	screen._auto.pressed.emit()
	await _idle(screen)
	await _frames(40)
	screen._select_tab(1)
	await _frames(40)
	screen._select_tab(0)
	await _frames(20)
	screen._ranges.select(3)
	screen._speed.select(1)
	screen._auto.pressed.emit()
	await _idle(screen)
	await _frames(150)
	_close_overlays(screen)
	await _frames(40)
	screen._restart.pressed.emit()
	await _frames(60)


## A saved profile whose first season ends with the club first (or not), found by playing a copy to the end.
## Returns "" when the build has no league session or no such season turned up.
func _season_folder(champion: bool) -> String:
	var catalog := preload("res://scripts/infrastructure/player_catalog.gd").new()
	if not catalog.load_files():
		return ""
	for attempt in 16:
		var folder := "user://test-league-capture-" + Crypto.new().generate_random_bytes(8).hex_encode()
		var store := Store.new(catalog, folder)
		var session := Session.new()
		if not store.open_profile() or not session.open(store, catalog):
			return ""
		var probe := folder + "-probe"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(probe))
		for file in DirAccess.get_files_at(folder):
			DirAccess.copy_absolute(ProjectSettings.globalize_path(folder.path_join(file)), ProjectSettings.globalize_path(probe.path_join(file)))
		var copy := Store.new(catalog, probe)
		var trial := Session.new()
		if not copy.open_profile() or not trial.open(copy, catalog):
			return ""
		while not trial.season.is_complete():
			if trial.advance(true).is_empty():
				return ""
		var first := false
		for row in trial.season.standings():
			if row["club_id"] == copy.club.club_id:
				first = row["rank"] == 1
		print("Season probe %d: champion=%s" % [attempt, first])
		if first == champion:
			return folder
	return ""


func _ceremonies() -> void:
	_resize(WINDOWS["720x1280"])
	for kind in ["champion", "rank"]:
		var folder := _season_folder(kind == "champion")
		if folder.is_empty():
			printerr("No %s season found" % kind)
			continue
		_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
		_main.save_directory = folder
		root.add_child(_main)
		await process_frame
		var screen := await _open()
		await _automatic(screen, 3, 1)
		await _frames(12)
		await _shot("ceremony-%s-early-720x1280" % kind)
		await _frames(50)
		await _shot("ceremony-%s-720x1280" % kind)
		_close_overlays(screen)
		await _settle()
		await _shot("ceremony-%s-closed-720x1280" % kind)
		_main.queue_free()
		await process_frame


## The redesigned screen shows a season result layer; the old screen has none.
func _close_overlays(screen: Control) -> void:
	if screen.has_method("close_ceremony"):
		screen.close_ceremony()


func _automatic(screen: Control, range_index: int, speed: int) -> void:
	screen._ranges.select(range_index)
	screen._speed.select(speed)
	screen._auto.pressed.emit()
	await _idle(screen)
	await _settle()


func _idle(screen: Control) -> void:
	var guard := 0
	while screen._busy and guard < 20000:
		await process_frame
		guard += 1


func _resize(size: Vector2i) -> void:
	DisplayServer.window_set_size(size)
	root.size = size


func _frames(count: int) -> void:
	for index in count:
		await process_frame


func _settle() -> void:
	await _frames(4)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := _capture_dir.path_join("%s-%s.png" % [_prefix, name])
	if root.get_texture().get_image().save_png(path) != OK:
		printerr("Capture failed: " + path)
		_failures += 1
	else:
		print("Captured ", path)
