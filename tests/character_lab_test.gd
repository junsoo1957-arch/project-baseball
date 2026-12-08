extends SceneTree
## PB-DEV-001 developer character lab: the Encore link (original id -> catalog, recruit pool, card, skin), the menu
## built from the skin manifest (a newly mapped character appears without code), every scenario dressing the
## character without owning its card, the home-run demo reaching the direct batting cut-in, release gating and
## isolation from the save data (profile files, GOLD, cards, XP, records, recruit pool and skin manifest unchanged).

const Catalog := preload("res://scripts/infrastructure/player_catalog.gd")
const Skins := preload("res://scripts/ui/characters/character_skins.gd")
const Lab := preload("res://scripts/ui/dev/character_lab.gd")
const RecruitPack := preload("res://scripts/services/recruit_pack.gd")
const ENCORE := "signature-crimson-blade"
## Sandbox match seed for the home-run demo (the character's first at-bat has a strike in the zone).
const HOME_RUN_MATCH_SEED := 11

var _failures := 0
var _main: Control


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


func _run() -> void:
	Skins.reset()
	var catalog := Catalog.new()
	_check(catalog.load_files() and catalog.enable_signatures(), "Catalog with signatures must load")
	_test_link(catalog)
	_test_menu(catalog)
	_test_sandbox(catalog)
	await _test_release_gate()
	await _test_lab()
	Skins.reset()
	if _failures == 0:
		print("PB-DEV-001 character lab: Encore link, data-driven menu, eight scenarios (with the PB-ANIM-001 pitch and broadcast loops), home-run demo, release gate and save isolation passed.")
	quit(1 if _failures else 0)


## Encore: original id -> catalog entry -> signature recruit pool -> card instance -> skin on stage and close-up.
func _test_link(catalog: Catalog) -> void:
	var player := catalog.find_player(ENCORE)
	_check(player.get("role") == "batter" and player.get("position") == "1B", "Encore catalog entry: %s" % [player])
	_check(ENCORE in catalog.signature_ids() and not ENCORE in catalog.player_ids(),
		"Encore must be in the signature pool only (recruit pool, not ordinary players)")
	var pack := RecruitPack.new()
	_check(pack.configure(JSON.parse_string(FileAccess.get_file_as_string(RecruitPack.CONFIG)), catalog)
		and ENCORE in pack._signature_pool and pack._signature_rate > 0.0, "RecruitPack signature pool must hold Encore")
	var card = catalog.create_card(ENCORE)
	_check(card != null and card.player_id == ENCORE and card.card_instance_id != ENCORE,
		"A card keeps the original id apart from its instance id")
	_check(Skins.manifest()["players"].get(ENCORE) == "encore", "Manifest must map Encore's original id to her skin")
	for role in ["batter", "runner", "fielder", "pitcher", "catcher"]:
		_check(Skins.stage_skin(ENCORE, role) == "encore", "Stage %s must wear Encore" % role)
	_check(Skins.stage_skin(card.card_instance_id, "batter") != "encore", "A card instance id must never select a skin")


func _test_menu(catalog: Catalog) -> void:
	var list := Lab.characters(catalog)
	var ids := list.map(func(item: Dictionary) -> String: return item["player_id"])
	_check(ENCORE in ids, "Menu must list Encore: %s" % [ids])
	for item in list:
		if item["player_id"] == ENCORE:
			_check(item["skin"] == "encore" and item["final"] and item["in_catalog"] and item["name"] == "크림슨 블레이드",
				"Encore menu entry: %s" % [item])
	# A new character needs only a manifest mapping.
	Skins.register({"players": {"signature-frost-ace": "temp_sd", "test-rook": "temp_sd", "unknown-player": "temp_sd"}})
	list = Lab.characters(catalog)
	ids = list.map(func(item: Dictionary) -> String: return item["player_id"])
	_check("signature-frost-ace" in ids and "test-rook" in ids and "unknown-player" in ids,
		"Newly mapped characters must appear: %s" % [ids])
	for item in list:
		if item["player_id"] == "unknown-player":
			_check(not item["in_catalog"], "An id missing from the catalog must be flagged")
	Skins.reset()


func _test_sandbox(catalog: Catalog) -> void:
	var clubs := Lab.sandbox(catalog, ENCORE)
	_check(not clubs.has("error"), "Encore sandbox: %s" % [clubs.get("error", "")])
	if clubs.has("error"):
		return
	var home = clubs["home"]
	_check(home.club_id == Lab.LAB_CLUB and home.batting_order()[0] == "1B", "Encore must lead off: %s" % [home.batting_order()])
	_check(home.find_card(home.starter_id("1B")).player_id == ENCORE and home.starter_id("1B") == clubs["card_id"],
		"Encore's sandbox card must start at 1B")
	for id in ["signature-frost-ace", "signature-dark-raven"]:
		var pitching := Lab.sandbox(catalog, id)
		_check(not pitching.has("error") and pitching["home"].find_card(pitching["home"].starter_id(
			pitching["home"].pitcher_position)).player_id == id, "%s must start as pitcher: %s" % [id, pitching.get("error", "")])
	_check(Lab.sandbox(catalog, "unknown-player").has("error"), "An unknown id must be refused")


func _open_main(enabled: bool) -> Control:
	var main: Control = load("res://scenes/main/main.tscn").instantiate()
	main.save_directory = "user://profile-dev/test-lab-" + Crypto.new().generate_random_bytes(8).hex_encode()
	main.developer_enabled = enabled
	root.add_child(main)
	await process_frame
	main._toggle_settings()
	main._toggle_developer()
	return main


func _close_main(main: Control) -> void:
	var folder := ProjectSettings.globalize_path(main.save_directory)
	main.queue_free()
	await process_frame
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _test_release_gate() -> void:
	var main := await _open_main(false)
	_check(not main.get_node("%Developer").visible and not main.get_node("%DeveloperPanel").visible,
		"Release builds must hide the developer menu")
	main._open_character_lab()
	_check(not is_instance_valid(main._character_lab), "Release builds must refuse the character lab")
	await _close_main(main)


func _profile_snapshot(main: Control) -> Dictionary:
	var folder := ProjectSettings.globalize_path(main.save_directory)
	var files := {}
	for name in DirAccess.get_files_at(folder):
		files[name] = FileAccess.get_sha256(folder.path_join(name))
	var store = main._store
	return {"files": files, "data": JSON.stringify(store._data), "gold": store.gold(),
		"cards": store.club.card_ids(), "signatures": main._catalog.signature_ids(),
		"manifest": JSON.stringify(Skins.manifest().get("players", {}))}


func _test_lab() -> void:
	# A second character, mapped only in the manifest (as a new character would be), for the pitcher checks.
	Skins.register({"players": {"signature-frost-ace": "temp_sd"}})
	_main = await _open_main(true)
	var before := _profile_snapshot(_main)
	_main._open_character_lab()
	var lab: Control = _main._character_lab
	_check(is_instance_valid(lab) and not _main.get_node("Margins").visible, "Debug builds must open the lab")
	if not is_instance_valid(lab):
		return
	lab.select_character(ENCORE)
	for id in Lab.SCENARIOS:
		_check(lab.available(id), "Encore must offer %s" % id)
	await _test_stage(lab)
	await _test_effects(lab)
	await _test_motion_loops(lab)
	await _test_matches(lab)
	lab.select_character("signature-frost-ace")
	_check(not lab.available("direct") and not lab.open_scenario("direct") and lab.available("fielding"),
		"A pitcher must offer pitching scenarios only")
	_check(lab.open_scenario("fielding"), "Pitcher fielding must open")
	await _frames(40)
	_check(lab.stage_field()._actors["P"].skin_id == Skins.stage_skin("signature-frost-ace", "pitcher"),
		"Pitcher must take the mound in her own skin")
	lab.close_scenario()
	var after := _profile_snapshot(_main)
	for key in before:
		_check(str(before[key]) == str(after[key]), "Lab changed the save or shared data: %s" % key)
	lab._back()
	await process_frame
	_check(_main.get_node("Margins").visible and not is_instance_valid(_main._character_lab), "Back must return to the menu")
	await _close_main(_main)


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _test_stage(lab: Control) -> void:
	_check(lab.open_scenario("running"), "Running must open")
	await _frames(3)
	var field: Control = lab.stage_field()
	_check(field.size.y > 100.0, "Stage must have room: %s" % field.size)
	var seen := {"batter": false, "runner": false, "scored": false}
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if not field.is_replaying():
			continue
		if field._event["batter_id"] == Lab.HERO and field._actors["batter"].skin_id == "encore":
			seen["batter"] = true
		for index in 4:
			var rig: Node2D = field._actors["runner%d" % index]
			if rig.visible and rig.skin_id == "encore":
				seen["runner"] = true
		if Lab.HERO in field._event["scorers"]:
			seen["scored"] = true
		if seen.values().all(func(value: bool) -> bool: return value):
			break
	_check(seen.values().all(func(value: bool) -> bool: return value), "Running scenario must show Encore bat, run and score: %s" % [seen])
	_check(lab.open_scenario("fielding"), "Fielding must open")
	await _frames(3)
	field = lab.stage_field()
	var chased := 0
	var deadline_field := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline_field:
		await process_frame
		if field.is_replaying() and field._chaser() == "1B" and field._actors["1B"].skin_id == "encore":
			chased += 1
			if chased > 30:
				break
	_check(chased > 30, "Fielding replays must send the ball to Encore at 1B")


func _test_effects(lab: Control) -> void:
	lab.set_speed(1.0)
	_check(lab.open_scenario("effects"), "Effects must open")
	await process_frame
	var batter: Node2D = lab.close_up()
	_check(batter.skin_id == "encore" and not batter.cut_in_art().is_empty(), "Close-up must wear Encore with her cut-in art")
	var cut_in := false
	for step in 360:
		lab._update_effects(1.0 / 30.0)
		if lab._cut_in.is_showing_cut_in() and not lab._cut_in._info.get("cut_in_art", {}).is_empty():
			cut_in = true
	_check(cut_in, "Close-up home run must play the cut-in")
	_check(lab._step >= 2, "Close-up must loop through contact, home run and whiff: step %d" % lab._step)


## PB-ANIM-001 repeat checks: the direct view pitches again and again with the windup lead-in, swings on time
## and takes (in memory only); the broadcast loop carries each windup into the next play.
func _test_motion_loops(lab: Control) -> void:
	lab.set_speed(1.0)
	_check(lab.open_scenario("pitch_bat"), "Pitch and swing loop must open")
	await _frames(3)
	var field: Control = lab.stage_field()
	_check(field.batter().skin_id == "encore", "Pitch loop batter must wear Encore")
	var kinds := {}
	var leads := 0
	var span := 0.0
	for step in 900:
		lab._update_pitch_loop(1.0 / 30.0)
		if lab._pitching != null:
			kinds[lab._pitching.last.get("kind", "")] = true
		if lab._elapsed < .05 and field._windup_span > 0.0 and field._windup_span != span:
			span = field._windup_span
			leads += 1
	_check(lab._step >= 6, "Pitch loop must keep pitching: %d" % lab._step)
	_check(leads >= 4, "Each next pitch must start from the lead-in windup: %d" % leads)
	_check(kinds.has("ball_in_play") or kinds.has("foul"), "Pitch loop must swing on time: %s" % [kinds.keys()])
	_check(kinds.has("ball") or kinds.has("called_strike"), "Pitch loop must take pitches: %s" % [kinds.keys()])
	_check(lab.open_scenario("broadcast"), "Broadcast loop must open")
	await _frames(3)
	var stage: Control = lab.stage_field()
	var carried := 0
	var plays := 0
	var last_play := -1
	var deadline := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < deadline and plays < 6:
		await process_frame
		if stage._play != last_play and stage.is_replaying():
			last_play = stage._play
			plays += 1
			carried += int(stage._lead_from > 0.0)
	_check(plays >= 4 and carried >= plays - 1, "Broadcast loop must carry the windup into each play: %d of %d" % [carried, plays])
	_check(stage._event.get("batter_id", "") == Lab.HERO and stage._actors["batter"].skin_id == "encore",
		"Broadcast loop must bat Encore")
	lab.close_scenario()


func _test_matches(lab: Control) -> void:
	_check(lab.open_scenario("auto"), "Auto match must open")
	var screen: Control = lab.match_screen()
	await _frames(3)
	var roster: Dictionary = screen._director.roster(screen._game)
	_check(roster["home"]["players"].values().has(ENCORE) and screen._game.phase != 0,
		"Auto sandbox must field Encore: %s" % [roster["home"]["players"].values()])
	_check(screen.match_completed.get_connections().is_empty(), "Lab matches must not report results")
	screen._finish()
	for frame in 600:
		await process_frame
		if not screen._game.is_active():
			break
	_check(not screen._game.is_active(), "Sandbox match must finish")
	screen._back()
	await process_frame
	_check(lab.scenario.is_empty() and lab._layout.visible, "Closing the match must return to the lab")
	_check(lab.open_scenario("home_run"), "Home-run demo must open")
	screen = lab.match_screen()
	# The sandbox match draws a fresh seed. Fix it, as direct_batting_capture.gd does, so the character's first
	# at-bat always sees a strike to swing at (with a fresh seed it can walk on four balls and miss the window).
	screen._game.match_seed = HOME_RUN_MATCH_SEED
	screen._game._rng.seed = HOME_RUN_MATCH_SEED
	var shown := false
	var direct_skin := ""
	for frame in 30 * 60:
		await process_frame
		var batting: Control = screen._batting_screen if is_instance_valid(screen) else null
		if is_instance_valid(batting) and batting.batter_card_id() == lab._hero_card:
			direct_skin = batting.get_node("%Field")._batter.skin_id
			if batting._cut_in.is_showing_cut_in() and not batting._cut_in._info.get("cut_in_art", {}).is_empty():
				shown = true
				break
	_check(direct_skin == "encore", "Direct batting must dress Encore: %s" % direct_skin)
	_check(lab._home_runs >= 1 and shown, "Home-run demo must reach the direct batting cut-in (home runs %d)" % lab._home_runs)
	lab.close_scenario()
	await process_frame
