extends SceneTree

const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Session = preload("res://scripts/services/league_session.gd")
const Season = preload("res://scripts/domain/league_season.gd")
const Screen = preload("res://scripts/ui/league_screen.gd")

class FailingStore extends Store:
	var fail_save := false
	func _rename(from: String, to: String) -> Error:
		if fail_save and to.ends_with("/profile.json"):
			return ERR_CANT_CREATE
		return super._rename(from, to)

var failures := 0
var capture_dir := ""


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr(description)


func run() -> void:
	capture_dir = OS.get_environment("PB_R1_CAPTURE")
	var catalog := Catalog.new()
	if not catalog.load_files():
		quit(1)
		return
	await manual_and_stop(catalog)
	await ranges_and_season(catalog)
	print("R1 failures: ", failures)
	quit(int(failures > 0))


func manual_and_stop(catalog: Catalog) -> void:
	var store := FailingStore.new(catalog, "user://r1-stop-" + Crypto.new().generate_random_bytes(6).hex_encode())
	var session := Session.new()
	if not store.open_profile() or not session.open(store, catalog):
		check(false, "Open league fixture")
		return
	var screen := make_screen(session, store, catalog)
	screen._next.pressed.emit()
	check(screen._busy and screen._next.disabled and screen._status.text.contains("진행 중"), "Immediate visual feedback")
	for n in 400:
		screen._day.pressed.emit()
		screen._next.pressed.emit()
	await until_idle(screen)
	var timing: Dictionary = screen.last_advance_metrics
	check(not screen._next.disabled and store.league_snapshot()["results"].size() == 1, "Busy burst saves one fixture and unwinds")
	screen._next.pressed.emit()
	check(screen._busy, "Immediately accept the next distinct input")
	await until_idle(screen)
	print("Manual first game metrics (us): ", timing, "; R0 required an additional 220000 us timer")
	screen._ranges.select(2)
	screen._speed.select(1)
	var before: int = store.league_snapshot()["results"].size()
	screen._auto.pressed.emit()
	while session.active_fixture.is_empty() and screen._busy:
		await process_frame
	check(screen._busy and not session.active_fixture.is_empty(), "Stop test reached an in-flight fixture")
	var active_id: String = session.active_fixture.get("id", "")
	if not capture_dir.is_empty():
		await capture("automatic-running", false)
	screen._stop.pressed.emit()
	await until_idle(screen)
	var stopped: Dictionary = store.league_snapshot()["results"]
	check(stopped.size() == before + 1 and stopped.has(active_id), "Stop saved only the in-flight fixture")
	await capture("automatic-stopped")
	var snapshot := JSON.stringify(store.snapshot())
	store.fail_save = true
	screen._auto.pressed.emit()
	await until_idle(screen)
	check(JSON.stringify(store.snapshot()) == snapshot and not session.last_error.is_empty(),
		"Failed automatic save rolled back league, XP and wallet together")
	store.fail_save = false
	screen.queue_free()
	await process_frame


func ranges_and_season(catalog: Catalog) -> void:
	var folder := "user://r1-season-" + Crypto.new().generate_random_bytes(6).hex_encode()
	var store := Store.new(catalog, folder)
	if not store.open_profile():
		check(false, "Open short season fixture")
		return
	var season := Season.new()
	var clubs := {store.club.club_id: "Foxes"}
	for index in 5:
		clubs["r1-rival-%d" % index] = "Rival %d" % (index + 1)
	if not season.setup("r1-season", clubs, 2) or not store.save_league(season):
		check(false, "Set short season fixture: " + store.status)
		return
	var session := Session.new()
	if not session.open(store, catalog):
		check(false, "Start range test: " + session.last_error)
		return
	var screen := make_screen(session, store, catalog)
	for index in 4:
		screen._ranges.select(index)
		screen._speed.select(index % 2)
		screen._auto.pressed.emit()
		await until_idle(screen)
		check(store.league_snapshot()["results"].size() == [3, 18, 48, 60][index], "Round selection %d persisted correctly" % index)
	check(session.season.is_complete() and screen._auto.disabled, "Season ended automatically")
	var snapshot := store.snapshot()
	check(snapshot["matches"]["completed"] == 20, "Every user game recorded once")
	check(not store.league_reward().is_empty() and store.gold() > 1000, "Season and fixture rewards committed")
	var xp := 0
	for card in snapshot["club"]["cards"]:
		xp += int(card["experience"])
	check(xp > 0 and not session.season.player_records().is_empty(), "Participant XP and season records saved")
	var gold := store.gold()
	check(store.save_league(session.season, true) and store.gold() == gold, "Repeated final save does not award again")
	var reopened := Store.new(catalog, folder)
	check(reopened.open_profile() and reopened.gold() == gold and reopened.snapshot()["matches"]["completed"] == 20,
		"Relaunch preserved the committed ledger")
	await capture("season-complete")
	screen.queue_free()
	await process_frame


func make_screen(session: Session, store: Store, catalog: Catalog) -> Control:
	var screen := Screen.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.bind_session(session, store.club.club_id, catalog)
	root.add_child(screen)
	return screen


func until_idle(screen: Control) -> void:
	while screen._busy:
		await process_frame


func capture(name: String, hold := true) -> void:
	if capture_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_jpg(capture_dir.path_join(name + ".jpg"), .85) == OK, "Saved " + name)
	if hold:
		await create_timer(1.1).timeout
