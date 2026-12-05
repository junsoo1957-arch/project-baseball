extends SceneTree

const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Economy = preload("res://scripts/domain/gold_economy.gd")
const Season = preload("res://scripts/domain/league_season.gd")
const League = preload("res://scripts/services/league_session.gd")
const LeagueView = preload("res://scripts/ui/league_screen.gd")
const Recruit = preload("res://scenes/recruit/recruit_screen.tscn")
const Pack = preload("res://scripts/services/recruit_pack.gd")

class InterruptibleStore extends Store:
	var reject_primary := false
	func _rename(from: String, to: String) -> Error:
		if reject_primary and to.ends_with("/profile.json"):
			return ERR_CANT_CREATE
		return super._rename(from, to)

class SignatureDraw extends Pack:
	func draw(count: int, _rng: RandomNumberGenerator) -> PackedStringArray:
		var results := PackedStringArray()
		for i in count:
			results.append("signature-crimson-blade")
		return results

var failures := 0
var refreshes := 0
var capture := ""


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, case_name: String) -> void:
	if not ok:
		failures += 1
		printerr(case_name)


func run() -> void:
	capture = OS.get_environment("PB_SYSTEM_CAPTURE")
	var catalog := Catalog.new()
	var dir := "user://system-001-" + Crypto.new().generate_random_bytes(6).hex_encode()
	if not catalog.load_files() or not catalog.enable_signatures():
		quit(1)
		return
	var store := InterruptibleStore.new(catalog, dir)
	if not store.open_profile():
		printerr(store.status)
		quit(1)
		return
	await exercise_league(store, catalog)
	await exercise_recruitment(store, catalog, dir)
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
	print("PB-SYSTEM-001 failures: ", failures)
	quit(0 if failures == 0 else 1)


func exercise_league(store: Store, catalog: Catalog) -> void:
	var session := League.new()
	if not session.open(store, catalog):
		check(false, session.last_error)
		return
	var screen := LeagueView.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.bind_session(session, store.club.club_id, catalog)
	root.add_child(screen)
	screen.season_changed.connect(func(): refreshes += 1)
	for round_number in 2:
		var before := session.season.export_data()
		var day: int = session.season.next_fixture()["day"]
		var expected := 0
		for fixture in before["schedule"]:
			expected += int(fixture["day"] == day and not before["results"].has(fixture["id"]))
		var sync_season := Season.new()
		check(sync_season.restore(before), "Synchronous reference snapshot")
		var sync_runner := session._runner(sync_season)
		var sync_results: Array[Dictionary] = []
		var sync_peak_usec := 0
		for fixture_number in expected:
			var started := Time.get_ticks_usec()
			sync_results.append(sync_runner.play_next())
			sync_peak_usec = maxi(sync_peak_usec, Time.get_ticks_usec() - started)
		screen._day.pressed.emit()
		var taps := 0
		while screen._busy and taps < 64000:
			for n in 32:
				screen._day.pressed.emit()
				screen._next.pressed.emit()
				taps += 2
			await process_frame
		var persisted := store.league_snapshot()
		check(not screen._busy and persisted["results"].size() - before["results"].size() == expected,
			"Rapid input staged more than one day")
		check(refreshes == round_number + 1, "One committed refresh per requested day")
		for result in sync_results:
			if result.is_empty():
				check(false, "Synchronous reference match failed")
				continue
			var recorded: Dictionary = persisted["results"][result["fixture"]["id"]]
			check(recorded["home_score"] == result["home_score"] and recorded["away_score"] == result["away_score"],
				"Cooperative simulation kept the seeded score")
		print("League round ", day, " · rejected taps ", taps, " · sync peak fixture usec ",
			sync_peak_usec, " · ", screen.last_advance_metrics)
	await take_picture("league")
	screen.queue_free()
	await process_frame


func exercise_recruitment(store: InterruptibleStore, catalog: Catalog, dir: String) -> void:
	var presentation := root.get_node("Presentation")
	presentation.options["effects"] = false
	var screen := Recruit.instantiate()
	root.add_child(screen)
	screen.setup(store, catalog)
	check(screen.get_node("%OpenTen").disabled, "Ten pack allowed with insufficient funds")
	check(Economy.post(store._data["extensions"]["currency"], 8000, "test", "seed-funds"), "Credit test wallet")
	screen._render()
	var starting := store.gold()
	var cards := store.club.card_ids().size()
	var cost := store.facility_recruit_cost(10)
	screen.get_node("%OpenTen").pressed.emit()
	screen.get_node("%OpenTen").pressed.emit()
	check(store.gold() == starting - cost and store.club.card_ids().size() == cards + 10
		and screen.get_node("%Results").get_child_count() == 10, "Ten cards and one payment")
	await take_picture("ten-pack")
	var one := store.facility_recruit_cost(1)
	screen._auto_action()
	check(not screen._auto_active, "Open confirmation did not charge")
	await take_picture("auto-setup")
	screen._auto_confirm.hide()
	screen._auto_budget_limit.value = one * 2
	screen._auto_confirm.confirmed.emit()
	check(screen._auto_active and screen._auto_count == 0, "Confirmation started automation")
	screen._auto_step()
	screen.get_node("%AutoRecruit").pressed.emit()
	screen._auto_step()
	check(screen._auto_count == 1 and store.gold() == starting - cost - one and screen._auto_timer.is_stopped(),
		"User stop blocked later draw")
	screen._pack = SignatureDraw.new()
	screen._auto_target.select(2)
	screen._start_auto()
	screen._auto_step()
	check(not screen._auto_active and screen._auto_count == 1 and screen._auto_grades.get("SIG") == 1,
		"High-tier acquisition stops")
	await take_picture("auto-result")

	screen._auto_target.select(0)
	screen._auto_budget_limit.value = one
	screen._start_auto()
	screen._auto_step()
	screen._auto_step()
	check(not screen._auto_active and screen._auto_count == 1, "Budget caps automatic draw")

	var before_fault := store.gold()
	var cards_before_fault := store.club.card_ids().size()
	store.reject_primary = true
	screen._open(10)
	check(store.has_pending_recruitment() and store.gold() == before_fault, "Failure preserved pending draw and wallet")
	store.reject_primary = false
	screen._busy = false
	screen._again()
	check(store.gold() == before_fault - cost and store.club.card_ids().size() == cards_before_fault + 10,
		"Retry settled the same operation exactly once")
	await process_frame
	var balance_before_auto_failure := store.gold()
	store.reject_primary = true
	screen._start_auto()
	screen._auto_step()
	check(not screen._auto_active and screen._auto_count == 0 and store.has_pending_recruitment()
		and store.gold() == balance_before_auto_failure, "Automatic failure stopped before accounting")
	store.reject_primary = false
	screen._again()
	await process_frame
	check(not store.has_pending_recruitment() and store.gold() == balance_before_auto_failure - one,
		"Interrupted automatic purchase can settle once through manual retry")
	store.economy.recruitment_card_limit = store.club.card_ids().size() + 1
	screen._auto_budget_limit.value = one * 2
	screen._start_auto()
	screen._auto_step()
	screen._auto_step()
	check(not screen._auto_active and screen._auto_count == 1, "Automatic purchase stopped at wallet capacity")
	store.economy.recruitment_card_limit = store.club.card_ids().size()
	check(not store.recruit("capacity-test", PackedStringArray(["signature-crimson-blade"])),
		"Storage prevented an over-capacity purchase")
	var reloaded := Store.new(catalog, dir)
	check(reloaded.open_profile() and reloaded.gold() == store.gold()
		and reloaded.club.card_ids() == store.club.card_ids(), "Restart retained all committed operations")
	screen.queue_free()
	await process_frame


func take_picture(name: String) -> void:
	if capture.is_empty():
		await process_frame
		return
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_jpg(capture.path_join(name + ".jpg"), .85) == OK, "Capture " + name)
