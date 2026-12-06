extends SceneTree
## Renders the real recruitment screen with fixed draws for before/after comparison and video frames.
## Usage: xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/recruit_capture.gd -- \
##   --capture-dir=/abs/dir [--prefix=after] [--mode=shots|video]
## Video mode should run with --fixed-fps 30 --write-movie /abs/dir/frame.png so every animation frame is kept.

const Economy = preload("res://scripts/domain/gold_economy.gd")
const WINDOWS := {
	"720x1280": Vector2i(720, 1280),
	"fold-cover-720x1840": Vector2i(720, 1840),
	"fold-open-1068x1280": Vector2i(1068, 1280),
	"360x800": Vector2i(360, 800),
}


## Same cards on every run: grade order and duplicates are chosen, not random.
class FixedDraw extends "res://scripts/services/recruit_pack.gd":
	var _plan: Dictionary = {}

	func _init(catalog, owned: Array) -> void:
		var by_grade := {"C": [], "B": [], "A": []}
		for id in catalog.player_ids():
			var grade: String = catalog.find_player(id)["grade"]
			if by_grade.has(grade) and not str(id).begins_with("test-"):
				by_grade[grade].append(id)
		var signature: String = catalog.signature_ids()[0]
		_plan[1] = [by_grade["A"][0]]
		_plan[5] = [by_grade["C"][1], by_grade["B"][0], owned[0], by_grade["C"][2], by_grade["B"][1]]
		_plan[10] = [by_grade["C"][3], by_grade["B"][2], by_grade["C"][4], signature, by_grade["A"][1],
			owned[1], by_grade["C"][5], by_grade["B"][3], by_grade["C"][6], owned[2]]

	func draw(count: int, _rng: RandomNumberGenerator) -> PackedStringArray:
		return PackedStringArray(_plan.get(count, []))


var _capture_dir := ""
var _prefix := "recruit"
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
		printerr("Recruit capture needs --capture-dir and a display (for example xvfb-run).")
		quit(1)
		return
	TranslationServer.set_locale("ko")
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	_main.save_directory = "user://test-recruit-capture-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(_main)
	await process_frame
	var store = _main._store
	Economy.post(store._data["extensions"]["currency"], 60000, "test", "capture-funds")
	if _mode == "video":
		await _video()
	else:
		await _shots()
	_main.queue_free()
	await process_frame
	quit(1 if _failures else 0)


func _open_recruit() -> Control:
	_main.get_node("%Lobby").get_node("%RecruitPlayers").pressed.emit()
	await _settle()
	var screen: Control = _main.get_node("RecruitScreen")
	screen._pack = FixedDraw.new(_main._catalog, _owned())
	return screen


func _owned() -> Array:
	var ids: Array = []
	for card_id in _main._store.club.card_ids():
		ids.append(_main._store.club.find_card(card_id).player_id)
	return ids


func _shots() -> void:
	var presentation := root.get_node("Presentation")
	for id in WINDOWS:
		_resize(WINDOWS[id])
		var screen := await _open_recruit()
		await _shot("main-" + id)
		presentation.options["effects"] = false
		screen.get_node("%OpenTen").pressed.emit()
		await _settle()
		await _shot("ten-" + id)
		if id == "720x1280":
			await _reveal_frames(screen, presentation)
			_close_results(screen)
			await _settle()
			screen._auto_action()
			await _settle()
			await _shot("auto-setup-" + id)
			screen._auto_confirm.hide()
			screen._auto_draw_limit.value = 12
			screen._auto_budget_limit.value = 3600
			screen._auto_confirm.confirmed.emit()
			screen._auto_timer.stop()
			for step in 6:
				screen._auto_step()
				screen._auto_timer.stop()
			await _settle()
			await _shot("auto-running-" + id)
			for step in 7:
				screen._auto_step()
				screen._auto_timer.stop()
			await _settle()
			await _shot("auto-result-" + id)
		presentation.options["effects"] = true
		screen.get_node("%Back").pressed.emit()
		await _settle()


## Mid-animation stills of the one-card and ten-card openings.
func _reveal_frames(screen: Control, presentation: Node) -> void:
	presentation.options["effects"] = true
	for count in [1, 10]:
		_close_results(screen)
		await _settle()
		screen.get_node("%Open" + ("One" if count == 1 else "Ten")).pressed.emit()
		var marks := [6, 20, 40, 75, 120] if count == 10 else [6, 20, 40, 70]
		var frame := 0
		for mark in marks:
			while frame < mark:
				await process_frame
				frame += 1
			await _shot("reveal-%d-f%03d" % [count, mark])
		while screen.get_node("%Skip").visible and frame < 600:
			await process_frame
			frame += 1
		await _settle()
		await _shot("reveal-%d-done" % count)
	presentation.options["effects"] = false


## The before build shows results inline; the after build has a result view to close.
func _close_results(screen: Control) -> void:
	if screen.has_method("close_results"):
		screen.close_results()


func _video() -> void:
	_resize(Vector2i(720, 1280))
	var screen := await _open_recruit()
	await _wait(45)
	screen.get_node("%OpenTen").pressed.emit()
	var frame := 0
	while screen.get_node("%Skip").visible and frame < 900:
		await process_frame
		frame += 1
	await _wait(75)
	_close_results(screen)
	await _wait(20)
	screen.get_node("%OpenOne").pressed.emit()
	frame = 0
	while screen.get_node("%Skip").visible and frame < 600:
		await process_frame
		frame += 1
	await _wait(60)
	_close_results(screen)
	await _wait(20)
	screen.get_node("%OpenFive").pressed.emit()
	await _wait(30)
	if screen.get_node("%Skip").visible:
		screen.get_node("%Skip").pressed.emit()
	await _wait(60)


func _resize(size: Vector2i) -> void:
	DisplayServer.window_set_size(size)
	root.size = size


func _wait(frames: int) -> void:
	for index in frames:
		await process_frame


func _settle() -> void:
	for index in 4:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := _capture_dir.path_join("%s-%s.png" % [_prefix, name])
	if root.get_texture().get_image().save_png(path) != OK:
		printerr("Capture failed: " + path)
		_failures += 1
	else:
		print("Captured ", path)
