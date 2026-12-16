extends SceneTree

const Presentation = preload("res://scripts/ui/presentation.gd")

const Auto = preload("res://scripts/services/auto_match.gd")
const Effect = preload("res://scripts/ui/batting_effect.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Codec = preload("res://scripts/infrastructure/profile_codec.gd")
const Practice = preload("res://scripts/domain/batting_practice.gd")
const Frontend = preload("res://scripts/ui/presentation.gd")

var _failures := 0
var _capture_dir := ""
var _tick := 1000000


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			_capture_dir = argument.trim_prefix("--capture-dir=")
	TranslationServer.set_locale("ko")
	var scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	var standalone := preload("res://scenes/lobby/lobby.tscn").instantiate()
	root.add_child(standalone)
	var intents: Array[StringName] = []
	standalone.route_requested.connect(func(route: StringName) -> void: intents.append(route))
	standalone.present("독립 화면", "0승", "62.1", 219, 37)
	_check(standalone.get_node("%Wallet").text.contains("219")
		and standalone.get_node("%OfflineRewards").accessibility_name.contains("37"),
		"Standalone lobby did not display supplied wallet and reward values")
	standalone.get_node("%PlayMatch").pressed.emit()
	standalone.get_node("%AutoMatch").pressed.emit()
	standalone.get_node("%OfflineRewards").pressed.emit()
	_check(intents == [&"manual", &"auto", &"rewards"], "Lobby did not route independent button intents")
	_check(standalone.get_node("%OfflineRewards").get_node("Alert").text == "+37",
		"Claimable offline reward is not flagged on the lobby")
	standalone.present("독립 화면", "0승", "62.1", 1234567, 0)
	_check(standalone.get_node("%Wallet").text == "1,234,567"
		and not standalone.get_node("%OfflineRewards").get_node("Alert").visible,
		"Wallet grouping or empty reward state is wrong")
	for id in ["%MyTeam", "%RecruitPlayers", "%PlayerGrowth", "%LeagueTab"]:
		standalone.get_node(id).pressed.emit()
	_check(intents.slice(3) == [&"team", &"recruit", &"growth", &"league"], "Bottom navigation lost its destination")
	for id in ["%EquipmentShortcut", "%FacilitiesShortcut", "%MissionsShortcut", "%TutorialShortcut"]:
		standalone.get_node(id).pressed.emit()
	_check(intents.slice(7) == [&"equipment", &"facilities", &"missions", &"tutorial"], "Management menu lost its destination")
	# Each destination is reachable from exactly one visible lobby control.
	var routes := {}
	for id in standalone.BUTTON_ROUTES:
		var route: StringName = standalone.BUTTON_ROUTES[id]
		_check(standalone.get_node("%" + id).is_visible_in_tree() and not routes.has(route), "Hidden or repeated lobby route: " + id)
		routes[route] = id
	for removed in ["RosterTile", "RecruitTile", "GrowthTile", "LeagueSeason", "ManagementGrid"]:
		_check(standalone.find_child(removed, true, false) == null, "Retired lobby control remains: " + removed)
	standalone.free()
	var main := scene.instantiate()
	main.save_directory = "user://test-presentation-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(main)
	await process_frame
	var font: Font = main.get_node("%Lobby").get_node("%ClubName").get_theme_default_font()
	_check(font.has_char("한".unicode_at(0)) and font.has_char("글".unicode_at(0)), "Bundled font is missing Hangul")
	_check(main.get_node("%Lobby").get_node("%ClubName").text.contains("폭스")
		and main.get_node("%Lobby").get_node("%WalletPanel").accessibility_name.contains("골드")
		and main.get_node("%Lobby").get_node("%LeagueTab").accessibility_name == "리그",
		"Lobby labels were not localized")
	_check(not main.get_node("%SystemCheck").is_visible_in_tree(), "Developer action leaked onto the lobby")
	_check(Frontend.insets_for_rect(Rect2(0, 0, 720, 1280), Rect2(6, 42, 702, 1188)) == Vector4(6, 42, 12, 50),
		"Safe area logical inset conversion failed")
	if _capture_dir.is_empty():
		for resolution in [Vector2i(360, 640), Vector2i(393, 852), Vector2i(540, 720), Vector2i(340, 400)]:
			root.size = resolution
			await process_frame
			await process_frame
			_check_buttons(main.get_node("%Lobby"), ["%HomeTab", "%MatchTab", "%MyTeam", "%RecruitPlayers", "%PlayerGrowth", "%LeagueTab"])
			for id in main.get_node("%Lobby").BUTTON_ROUTES:
				var target: Control = main.get_node("%Lobby").get_node("%" + id)
				_check(target.size.x >= 56.0 and target.size.y >= 56.0, "Lobby touch target is too small: " + id)
	var lobby: Control = main.get_node("%Lobby")
	_check(lobby.get_node("%PlayMatch").accessibility_name.contains("직접 경기")
		and lobby.get_node("%OfflineRewards").accessibility_name.contains("수령 가능 보상 없음"),
		"Custom lobby controls lost accessible labels or actual reward status")
	await _capture("01-lobby")

	main.get_node("%Lobby").get_node("%Settings").pressed.emit()
	var identity: Label = main.get_node("%BuildInfo")
	var android := ConfigFile.new()
	var version := str(ProjectSettings.get_setting("application/config/version"))
	_check(android.load("res://export_presets.cfg") == OK, "Android build version must be available")
	var code := str(android.get_value("preset.0.options", "version/code", ""))
	_check(not code.is_empty() and identity.is_visible_in_tree() and identity.text.contains(version)
		and identity.text.contains(code), "Current development version and Android build must be visible")
	main.get_node("%Developer").pressed.emit()
	_check(main.get_node("%SystemCheck").is_visible_in_tree(), "Developer menu is unavailable")
	var before_preview := _profile(main)
	main.get_node("%ArtPreview").pressed.emit()
	var art := main.get_node("R3ArtPreview")
	_check(art._tracks.size() == 3 and art._tracks[0].size() == 9
		and art._tracks[1].size() == 4 and art._tracks[2].size() == 4,
		"Current and candidate art tracks did not load")
	await _capture("11-art-preview")
	if not _capture_dir.is_empty():
		art.set_process(false)
		await _capture_motion(art, "normal", 1.0, 30)
		await _capture_motion(art, "slow", 0.25, 96)
	art._back()
	await process_frame
	_check(_profile(main) == before_preview, "Development art preview changed the active profile")

	for key in Presentation.current().options:
		var value: bool = Presentation.current().options[key]
		if key == "vibration":
			# PB-GAMEPLAY-002-R1: the Vibration control has four levels (off, weak, normal, strong); every level and
			# the on/off flag persist, and selecting the starting level restores the start.
			var levels: OptionButton = main.get_node("%Vibration")
			var start := levels.selected
			_check(levels.item_count == 4 and start == (Presentation.current().vibration_level if value else 0),
				"Vibration levels did not show the saved level")
			for level in [0, 1, 3, 2, 0]:
				levels.select(level)
				levels.item_selected.emit(level)
				Presentation.current().load_options()
				_check(Presentation.current().vibration_level == level
					and Presentation.current().options["vibration"] == (level > 0), "Vibration level did not persist: %d" % level)
			levels.select(start)
			levels.item_selected.emit(start)
			continue
		var control: CheckButton = main.get_node("%" + key.capitalize())
		control.button_pressed = not value
		Presentation.current().load_options()
		_check(Presentation.current().options[key] == not value, "Setting did not persist: " + key)
		control.button_pressed = value
	main.get_node("%SaveData").pressed.emit()
	var saved := main.get_node("SaveScreen")
	_check(saved.get_node("%Details").text.contains("완료 경기"), "Save data was not localized")
	saved.get_node("%Back").pressed.emit()
	await process_frame
	main.get_node("%Lobby").get_node("%HomeTab").pressed.emit()

	main.get_node("%Lobby").get_node("%MyTeam").pressed.emit()
	var team := main.get_node("TeamScreen")
	var first_slot: Control = team.get_node("%LineupRows").get_child(0)
	_check(team.get_node("%LineupRows").get_child_count() == 10 and first_slot.get_node("Portrait").texture != null,
		"Lineup portraits or slots are missing")
	_check(team.get_node("%LineupRows").columns == 5 and team.get_node("%CardRows").get_child_count() > 0,
		"Starter grid or bench cards missing")
	await _check_clubhouse_layout(team, ["%Back", "%MoveUp", "%MoveDown", "%Inspect", "%AutoLineup"])
	await _capture("02-team")
	team.get_node("%Back").pressed.emit()

	main.get_node("%Lobby").get_node("%PlayerCollection").pressed.emit()
	var collection := main.get_node("CollectionScreen")
	var cards: Node = collection.get_node("%Cards")
	_check(cards.get_child_count() > 0 and cards.get_child(0).get_node("Portrait").texture != null,
		"Collection card artwork did not load")
	await _check_clubhouse_layout(collection, ["%Back", "%Position", "%Sort", "%Duplicates"])
	await _capture("03-player-card")
	collection.get_node("%Back").pressed.emit()
	await process_frame

	main.get_node("%Lobby").get_node("%PlayerGrowth").pressed.emit()
	var growth := main.get_node("GrowthScreen")
	_check(growth.get_node("%Train").accessibility_name.contains("골드"), "Training cost not shown in Korean")
	var progress: TextureProgressBar = growth.get_node("%Progress")
	_check(growth.find_child("Frame", true, false) != null and progress.texture_under != null and progress.texture_progress != null,
		"Approved frame or XP gauge is missing")
	_check(growth.get_node("%Train").tone == "Active" and growth.get_node("%Train").artwork != null,
		"Growth screen did not pick up the shared lobby action style and icon")
	var trained_card_id: String = growth._ids[growth._selected]
	var cost_before: int = main._store.gold()
	var xp_before: int = main._store.club.find_card(trained_card_id).experience
	growth.get_node("%Train").pressed.emit()
	_check(main._store.gold() == cost_before - main._store.economy.training_cost
		and main._store.club.find_card(trained_card_id).experience > xp_before,
		"Growth UI action was not reflected in actual economy and XP")
	var trained_card = main._store.club.find_card(trained_card_id)
	var fraction: float = main._store.growth.progress(trained_card.level, trained_card.experience)["fraction"]
	_check(is_equal_approx(progress.value, fraction * 100.0), "XP gauge did not update after training")
	await _check_clubhouse_layout(growth, ["%Train", "%Back"])
	await _capture("12-growth")
	growth.get_node("%Back").pressed.emit()
	await process_frame

	main.get_node("%Lobby").get_node("%TeamTactics").pressed.emit()
	var tactics := main.get_node("TacticsScreen")
	_check(tactics.get_node("%Current").text.contains("균형형"), "Tactics were not localized")
	tactics.get_node("%Back").pressed.emit()
	await process_frame

	main.get_node("%Lobby").get_node("%OfflineRewards").pressed.emit()
	var offline := main.get_node("OfflineScreen")
	_check(offline.get_node("%RewardProgress").value == 0 and offline.get_node("%Claim").disabled,
		"Offline screen did not preserve new-profile reward eligibility")
	offline.get_node("%Back").pressed.emit()
	await process_frame

	main.get_node("%Lobby").get_node("%RecruitPlayers").pressed.emit()
	var recruit := main.get_node("RecruitScreen")
	_check(recruit.get_node("%OpenFive").disabled, "New account should not afford five cards")
	recruit.get_node("%OpenOne").pressed.emit()
	var before := _profile(main)
	_check(recruit.get_node("%Skip").visible and recruit.get_node("%Results").get_child_count() == 1,
		"Successful saved pack did not start reveal")
	recruit.get_node("%Skip").pressed.emit()
	_check(not recruit.get_node("%Skip").visible and recruit.get_node("%Results").get_child(0).scale == Vector2.ONE
		and _profile(main) == before, "Pack skip mutated saved balances or cards")

	for index in 7:
		_check(main._store.record_result({"match_id": "fixture-pack-%d" % index, "opponent": "Fixture",
			"result": "WIN", "runs_for": 3, "runs_against": 0}), "Could not seed pack budget")
	recruit._render()
	recruit.get_node("%OpenFive").pressed.emit()
	before = _profile(main)
	_check(recruit.get_node("%Results").get_child_count() == 5 and recruit.get_node("%Skip").visible,
		"Five-card reveal did not start")
	# Closing the screen in the middle of the flip cannot discard persisted cards.
	recruit.get_node("%Back").pressed.emit()
	await process_frame
	var reopened := Store.new(main._catalog, main.save_directory)
	_check(reopened.open_profile() and Codec.encode_club(reopened.club) == before["club"]
		and reopened.gold() == main._store.gold(), "Closing a reveal lost cards or duplicated spending")
	main.get_node("%Lobby").get_node("%RecruitPlayers").pressed.emit()
	recruit = main.get_node("RecruitScreen")
	# Opening a fresh screen does not replay the previous completed draw.
	_check(not recruit.get_node("%Skip").visible, "The finished draw restarted on reopen")
	# Showcase the already-committed batch returned by the same resident profile.
	_check(recruit.get_node("%Results").get_child_count() == 5 and recruit.get_node("%Results").get_child(0).face_up
		and recruit.get_node("%RecentCards").get_child_count() == 5 and not recruit.get_node("%ResultLayer").visible,
		"Recruit card frame or grid missing")
	await _check_clubhouse_layout(recruit, ["%OpenOne", "%OpenFive", "%Collection", "%Back"])
	await _capture("04-recruit-pack")
	recruit.get_node("%Back").pressed.emit()
	await process_frame

	main.get_node("%Lobby").get_node("%BattingPractice").pressed.emit()
	var batting := main.get_node("BattingScreen")
	batting.clock = func() -> int: return _tick
	batting.get_node("%Start").pressed.emit()
	var practice: Practice = batting._game
	_check_buttons(batting, ["%Swing", "%Next", "%Pause", "%Back"])
	_tick += int((practice.preparation() + float(practice.pitch["flight"]) * 0.69) * 1000000.0)
	batting._process(0.0)
	await _capture("05-batting")
	var origin := Vector2(0.52, 0.65)
	for id in Effect.IDS:
		batting._effect.preset_id = id
		batting._effect.show_contact({"kind": "ball_in_play", "timing": "perfect", "outcome": "single"}, origin)
		_check(not batting._effect._home_run and not batting._effect._profile.is_empty(),
			"Invalid preset or perfect incorrectly counted as home run")
	batting._effect.preset_id = "DEFAULT"
	_scripted_contact(batting, false)
	_check(batting._effect._grade == "perfect" and not batting._effect._home_run,
		"Resolved perfect hit was confused with a home run")
	await _capture("06-perfect", 0.13)
	batting.get_node("%Next").pressed.emit()
	_scripted_contact(batting, true)
	_check(batting._effect._home_run, "True home run did not trigger celebration")
	await _capture("07-home-run", 0.17)
	practice = batting._game
	var prior := practice.result()
	var vivid: bool = Presentation.current().options["effects"]
	Presentation.current().options["effects"] = false
	_check(batting._effect.shake() == Vector2.ZERO and practice.result() == prior and _profile(main) == before,
		"Effects toggle or cosmetic replay changed a sporting result")
	Presentation.current().options["effects"] = vivid
	batting.get_node("%Back").pressed.emit()
	await process_frame

	main.get_node("%Lobby").get_node("%AutoMatch").pressed.emit()
	var play := main.get_node("PlayMatchScreen")
	_check(play.get_node("%Mode").selected == Auto.MODES.find("auto"), "Auto lobby shortcut opened the wrong mode")
	play.get_node("%Start").pressed.emit()
	_check(play.get_node("%Innings").get_child_count() == 33 and play.get_node("%Spectator").get_node("%RunnerField").stadium_view,
		"Live scoreboard or stadium artwork missing")
	var spectator: Control = play.get_node("%Spectator")
	var log_toggle: Button = spectator.get_node("%LogToggle")
	var log_panel: Control = spectator.get_node("%LogPanel")
	_check(not log_panel.visible, "Spectator log was expanded by default")
	log_toggle.button_pressed = true
	_check(log_panel.visible and log_toggle.text.contains("접기"), "Spectator log did not expand")
	log_toggle.button_pressed = false
	_check(not log_panel.visible, "Spectator log did not collapse")
	var field: Control = spectator.get_node("%RunnerField")
	_check(field._base_points.size() == 4 and field._fielders.size() == 9, "Wide dome field anchors missing")
	for expected_speed in [2, 4, 1]:
		var before_pa: int = play._game.plate_appearances
		play.get_node("%Speed").pressed.emit()
		_check(play._game.speed == expected_speed, "One-tap speed did not cycle 1/2/4")
		_check(play.get_node("%Speed").text.contains(str(expected_speed)), "Speed label is stale")
		play._on_timeout()
		_check(play._game.plate_appearances == before_pa + 1, "Automatic timer failed to advance one plate appearance")
		var state: Dictionary = play._game.state()
		_check(field._bases == state["bases"], "Displayed occupancy differs from the match state")
		if not play._game.is_active():
			break
	if _capture_dir.is_empty() and play._game.is_active():
		for resolution in [Vector2i(720, 1280), Vector2i(360, 800), Vector2i(340, 400)]:
			root.size = resolution
			await process_frame
			await process_frame
			_check_buttons(play, ["%PauseResume", "%Finish", "%Speed", "%Back"])
			# PB-VISUAL-002-R2: the batter and pitcher cards open with the play log over the full-screen stage.
			var card: Control = play.get_node("%Spectator").get_node("%BatterCard")
			var body: Control = play.get_node("%Spectator")
			log_toggle.button_pressed = true
			await process_frame
			await process_frame
			_check(card.is_visible_in_tree() and body.get_global_rect().encloses(card.get_global_rect()),
				"Active card clipped in auto layout")
			log_toggle.button_pressed = false

	if not _capture_dir.is_empty():
		for turn in 80:
			var bases: PackedStringArray = play._game.state()["bases"]
			if bases != PackedStringArray(["", "", ""]):
				break
			play._on_timeout()
	await _capture("09-auto-match")
	play.get_node("%Finish").pressed.emit()
	for repeat in 10:
		play.get_node("%Finish").pressed.emit()
	_check(play._finishing and play.get_node("%Finish").disabled, "Fast finish input was not locked")
	for index in 150:
		if not play.is_processing():
			break
		await process_frame
	_check(play._game.phase == Auto.Phase.FINAL and play.get_node("%MatchGold").text.contains("골드"),
		"Full match or localized rewards did not complete")
	_check(play.get_node("%ResultRibbon").has_theme_stylebox_override("panel") and not play.get_node("%FinalScore").text.is_empty(),
		"Actual result card or score missing")
	var settled_profile := _profile(main)
	play._refresh()
	_check(_profile(main) == settled_profile, "Refreshing the result duplicated saved rewards")
	await _check_clubhouse_layout(play, ["%Start", "%Back"])
	await _capture("08-match-result")
	play.get_node("%Back").pressed.emit()
	await process_frame

	main.get_node("%Lobby").get_node("%PlayMatch").pressed.emit()
	play = main.get_node("PlayMatchScreen")
	_check(play.get_node("%Mode").selected == Auto.MODES.find("manual"), "Direct lobby action did not select manual batting")
	_check(play._game.phase == Auto.Phase.AUTO, "Manual lobby match did not start automatically")
	for turn in 80:
		if not play._game.pending_offer().is_empty():
			break
		play._on_timeout()
	_check(not play._game.pending_offer().is_empty(), "Manual match did not offer live batting")
	play._on_timeout()
	var direct: Control = play._batting_screen
	_check(is_instance_valid(direct), "Live batting did not open from a real match")
	if is_instance_valid(direct):
		_check(direct.get_node("%MatchContext").is_visible_in_tree() and direct.get_node("%LiveRunners").visible,
			"Direct scoreboard lost the live match snapshot")
		await process_frame
		_check(direct.scene_file_path.ends_with("/direct_match.tscn"), "Practice scene was reused for live batting")
		_check(not direct.get_node("%Next").visible, "Continuous batting still requires the next pitch button")
		_check_buttons(direct, ["%Swing", "%Pause", "%AutoContinue", "%Back"])
		if _capture_dir.is_empty():
			var before_size := root.size
			root.size = Vector2i(720, 1280)
			await process_frame
			await process_frame
			# PB-VISUAL-002-R2: the park fills the screen and the HUD floats over it; the swing button is round.
			var field_share: float = direct.get_node("%Field").size.y / direct.size.y
			var swing: Control = direct.get_node("%Swing")
			_check(field_share >= .99 and direct.get_node("%Field").size.x >= direct.size.x - 1.0,
				"Direct field must fill the 720×1280 screen")
			_check(is_equal_approx(swing.size.x, swing.size.y) and swing.get_global_rect().end.x > direct.size.x * .75
				and swing.get_global_rect().end.y > direct.size.y * .8, "Swing must be the round bottom-right button")
			root.size = before_size
			await _check_clubhouse_layout(direct, ["%Swing", "%Pause", "%AutoContinue", "%Back"])
		await _capture("10-direct-match", 0.58)
		direct.get_node("%Back").pressed.emit()
	play.get_node("%Back").pressed.emit()
	await process_frame

	var storage := ProjectSettings.globalize_path(main.save_directory)
	main.queue_free()
	await process_frame
	for filename in DirAccess.get_files_at(storage):
		DirAccess.remove_absolute(storage.path_join(filename))
	DirAccess.remove_absolute(storage)
	if not _capture_dir.is_empty():
		await create_timer(0.85).timeout
	if _failures == 0:
		print("PB-UX-002 Korean UI, navigation, layout, effects, visual preferences, reveal and profile isolation passed.")
	quit(1 if _failures else 0)


func _check_clubhouse_layout(screen: Control, names: Array[String]) -> void:
	await process_frame
	if not _capture_dir.is_empty():
		_check_buttons(screen, names)
		return
	var previous := root.size
	for resolution in [Vector2i(720, 1280), Vector2i(360, 800), Vector2i(540, 720), Vector2i(340, 400)]:
		root.size = resolution
		await process_frame
		await process_frame
		_check_buttons(screen, names)
		_check(root.get_visible_rect().encloses(screen.get_global_rect()), "Screen overflowed the viewport")
	root.size = previous
	await process_frame


func _check_buttons(screen: Control, names: Array[String]) -> void:
	var viewport := root.get_visible_rect()
	for id in names:
		var target: Control = screen.get_node(id)
		_check(viewport.encloses(target.get_global_rect()) and target.size.y >= 56.0, "Clipped or short touch target: " + id)


func _scripted_contact(batting: Node, home_run: bool) -> void:
	var game: Practice = batting._game
	var settings: Dictionary = game._settings
	settings["contact_base"] = 1.0
	settings["contact_skill_weight"] = 0.0
	settings["foul_base"] = 0.0
	settings["hit_base"] = 1.0
	settings["extra_base"] = 1.0 if home_run else 0.0
	settings["power_weight"] = 0.0
	settings["timing_extra_bonus"] = 0.0
	settings["home_run_share"] = 1.0 if home_run else 0.0
	settings["home_run_power_floor"] = 1.0
	settings["triple_share"] = 0.0
	game.pitch["target"] = Vector2.ZERO
	var elapsed := game.preparation() + float(game.pitch["flight"])
	_tick = batting._pitch_start + int(elapsed * 1000000.0)
	batting._swing()
	_tick += 165000
	batting._process(0.0)


func _capture(id: String, delay: float = 0.0) -> void:
	if _capture_dir.is_empty():
		return
	if delay > 0.0:
		await create_timer(delay).timeout
	await process_frame
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	_check(shot != null and shot.save_png(_capture_dir.path_join(id + ".png")) == OK, "Capture failed: " + id)


func _capture_motion(art: Node, clip: String, speed: float, frames: int) -> void:
	art._restart(speed)
	for index in frames:
		art._process(1.0 / 25.0)
		await process_frame
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		shot.resize(360, 640, Image.INTERPOLATE_BILINEAR)
		_check(shot.save_png(_capture_dir.path_join("%s-%03d.png" % [clip, index])) == OK,
			"Unable to capture preview frame")


func _profile(main: Node) -> Dictionary:
	var snapshot: Dictionary = main._store.snapshot()
	return {"club": snapshot["club"], "matches": snapshot["matches"], "extensions": snapshot["extensions"]}


func _check(valid: bool, message: String) -> void:
	if not valid:
		printerr(message)
		_failures += 1
