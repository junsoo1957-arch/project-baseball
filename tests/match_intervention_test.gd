extends SceneTree

const Auto = preload("res://scripts/services/auto_match.gd")
const Practice = preload("res://scripts/domain/batting_practice.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")
const Tactics = preload("res://scripts/domain/offense_tactics.gd")
const HOME := Match.TeamSide.HOME
const AWAY := Match.TeamSide.AWAY

var _catalog := Catalog.new()
var _tactics := Tactics.new()
var _config: Dictionary
var _home: Variant
var _away: Variant
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not _catalog.load_files() or not _tactics.configure(_read(Tactics.CONFIG)):
		quit(1)
		return
	_home = Loader.load_club(_catalog)
	_away = Loader.load_club(_catalog)
	_away.club_id = "away"
	_config = _read(Auto.INTERVENTION_CONFIG)
	_test_modes()
	_test_results()
	_test_tactics()
	await _test_live_screen()
	if _failures == 0:
		print("PB-016 modes, intervention tickets, shared scoring, tactics, lifecycle and rewards passed.")
	quit(1 if _failures > 0 else 0)


func _game(mode: String, seed_value: int = 222, tactic: String = "balanced") -> Auto:
	var game := Auto.new(null, _tactics, tactic)
	_check(game.start_match(_home, _away, _catalog, _read("res://data/config/match_config.json"),
		_read("res://data/config/plate_appearance_config.json"), _read(Catalog.TEST_SCHEMA),
		seed_value, mode, _config), "Could not initialize match")
	return game


func _test_modes() -> void:
	var auto := _game("auto")
	var semi := _game("semi_auto")
	_check(auto.finish_match(), "AUTO fast finish failed")
	var offers := 0
	while semi.is_active():
		var before := semi.state()
		var offer := semi.offer()
		if offer.is_empty():
			_check(semi.next_at_bat(), "Semi-auto could not advance")
		else:
			offers += 1
			_check(before["half"] == Match.Half.BOTTOM and semi.offer() == offer
				and not semi.next_at_bat() and semi.state() == before,
				"Offer duplicated or failed to protect the plate")
			_check(semi.continue_automatically(), "Could not skip the offer")
	_check(offers == 3 and semi.team_state(HOME) == auto.team_state(HOME)
		and semi.team_state(AWAY) == auto.team_state(AWAY), "Skipping offers changed the seeded automatic result (%d offers, scores %d-%d and %d-%d)" % [offers, semi.score(HOME), semi.score(AWAY), auto.score(HOME), auto.score(AWAY)])

	var manual := _game("manual")
	_check(manual.offer().is_empty() and manual.begin_direct().is_empty(),
		"Opponent received a direct batting option")
	_outs(manual, 3)
	_check(not manual.offer().is_empty(), "Manual mode did not offer the first home plate")
	var request := manual.begin_direct()
	var ticket: Dictionary = request["ticket"]
	var snapshot := manual.state()
	var home := manual.team_state(HOME)
	_check(not manual.begin_direct().has("ticket") and not manual.tick() and not manual.next_at_bat()
		and not manual.continue_automatically() and not manual.finish_match()
		and manual.state() == snapshot and manual.team_state(HOME) == home, "Direct lock did not protect state")
	var wrong := ticket.duplicate()
	wrong["match_id"] = "older-match"
	_check(not manual.submit_direct(wrong, _result("single")), "Wrong match ID was accepted")
	wrong = ticket.duplicate()
	wrong["plate_id"] = "older-plate"
	_check(not manual.submit_direct(wrong, _result("single")), "Wrong plate ID was accepted")
	_check(manual.cancel_direct(ticket) and not manual.submit_direct(ticket, _result("single"))
		and manual.state() == snapshot, "Cancel applied an outcome")
	_check(manual.begin_direct().is_empty() and not manual.submit_direct(ticket, _result("single"))
		and manual.continue_automatically()
		and manual.plate_appearances == 4, "Explicit auto fallback or stale attempt handling failed")
	_check(manual.finish_match() and manual.begin_direct().is_empty(),
		"Fast finish did not bypass offers or allowed a final inning entry")


func _test_results() -> void:
	var game := _game("manual")
	_outs(game, 3)
	var batter: String = game.state()["batter_id"]
	var pitcher: String = game.state()["pitcher_id"]
	_direct(game, "single")
	_check(game.state()["bases"][0] == batter and game.team_state(HOME)["records"][batter]["hits"] == 1,
		"Direct single did not count")
	_direct(game, "walk")
	_check(game.state()["bases"][1] == batter, "Direct walk did not advance the runner")
	_direct(game, "home_run")
	_check(game.score(HOME) == 3 and game.team_state(AWAY)["records"][pitcher]["runs_allowed"] == 3,
		"Direct home run did not reconcile the scorebook")
	for index in 3:
		_direct(game, "strikeout")
	_check(game.state()["inning"] == 2 and game.state()["half"] == Match.Half.TOP
		and game.recent_events()[0]["source"] == "direct", "Strikeouts did not transition innings")

	for inning in [9, 10]:
		game = _game("semi_auto")
		_outs(game, (inning - 1) * 6 + 3)
		var offer := game.offer()
		_check("Walk-off chance" in offer["reasons"] and ("Extra innings" in offer["reasons"]) == (inning == 10),
			"Walk-off or extra innings was not classified")
		_direct(game, "home_run")
		_check(game.phase == Auto.Phase.FINAL and game.result() == "WIN" and game.score(HOME) == 1,
			"Direct walk-off did not end the match")


func _test_tactics() -> void:
	var default := _game("manual")
	var contact := _game("manual", 222, "contact")
	var power := _game("manual", 222, "power")
	for game in [default, contact, power]:
		_outs(game, 3)
		game.offer()
	var balanced := default.begin_direct()
	var control := contact.begin_direct()
	var slugger := power.begin_direct()
	_check(balanced["direct_tactic"] == {"contact_delta": 0.0, "extra_delta": 0.0}
		and control["direct_tactic"]["contact_delta"] > 0
		and slugger["direct_tactic"]["contact_delta"] < 0 and slugger["direct_tactic"]["extra_delta"] > 0,
		"Direct tactic factors were not independent")
	var settings: Variant = _read(Practice.CONFIG)
	var legacy := Practice.new()
	var current := Practice.new()
	_check(current.begin(settings, balanced), "Balanced batting setup failed")
	balanced.erase("direct_tactic")
	_check(legacy.begin(settings, balanced), "Legacy batting setup failed")
	for game in [legacy, current]:
		game.next_pitch()
		game.swing(game.preparation() + game.pitch["flight"])
	_check(legacy.pitch == current.pitch and legacy.last == current.last, "Balanced changed the PB-015 result")


func _test_live_screen() -> void:
	var scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	var main := scene.instantiate()
	main.save_directory = "user://test-live-batting-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(main)
	main.get_node("%Lobby").get_node("%MatchTab").pressed.emit()
	var play := main.get_node("PlayMatchScreen")
	_check(play.get_node("%Mode").selected == 1, "SEMI AUTO is not the UI default")
	play.get_node("%Start").pressed.emit()
	var game: Auto = play._game
	_outs(game, 51)
	game.auto_play()
	play._refresh()
	play._schedule()
	_check(play.get_node("%Offer").visible and play.get_node("%PlayTimer").is_stopped(),
		"Live offer did not stop the auto timer")
	play.get_node("%TakeControl").pressed.emit()
	var live := play.get_node("BattingScreen")
	var shot: Practice = live._game
	var before := game.state()
	play.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	live.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	play._on_timeout()
	play.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	live.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_check(game.state() == before and shot.paused and not live.is_processing(), "App pause changed a live plate")
	live.get_node("%Pause").pressed.emit()
	# An animation listener receives detached metadata and cannot select the outcome.
	live.batting_effect.connect(func(event: Dictionary) -> void: event["outcome"] = "walk")
	shot.pitch["target"] = Vector2.ZERO
	var elapsed := shot.preparation() + float(shot.pitch["flight"])
	# Guarantee the same deterministic fixture contact for the UI and reward test.
	shot._settings["contact_base"] = 1.0
	shot._settings["foul_base"] = 0.0
	shot._settings["hit_base"] = 1.0
	shot._settings["extra_base"] = 1.0
	shot._settings["home_run_share"] = 1.0
	shot._settings["home_run_power_floor"] = 1.0
	shot._settings["home_run_quality_floor"] = 1.0
	shot._settings["triple_share"] = 0.0
	shot._settings["contact_skill_weight"] = 0.0
	shot._settings["hit_power_weight"] = 0.0
	shot._settings["power_weight"] = 0.0
	var gold: int = main._store.gold()
	var previous: Dictionary = main._store.snapshot()
	var ticket: Dictionary = play._batting_ticket.duplicate()
	shot.swing(elapsed)
	live._record(Time.get_ticks_usec())
	_check(game.phase == Auto.Phase.FINAL and game.result() == "WIN" and main._store.gold() == gold + 150
		and main._store.snapshot()["matches"]["completed"] == 1, "Live walk-off failed to save rewards")
	var card_id: String = before["batter_id"]
	var gained := 0
	for card in previous["club"]["cards"]:
		if card["card_instance_id"] == card_id:
			gained = main._store.club.find_card(card_id).experience - int(card["experience"])
	_check(gained == 20, "Live batting winner did not gain existing XP")
	live.appearance_completed.emit(ticket, _result("home_run"))
	play._refresh()
	_check(main._store.gold() == gold + 150 and main._store.snapshot()["matches"]["completed"] == 1,
		"Re-emitted batting outcome duplicated rewards")
	live.get_node("%Back").pressed.emit()
	await process_frame
	_check(not is_instance_valid(live) and play.get_node("%Result").text == "WIN"
		and play.get_node("%MatchGold").text.contains("150"), "Result did not return to the match")
	play.get_node("%Mode").select(2)
	play.get_node("%Start").pressed.emit()
	_outs(game, 3)
	game.auto_play()
	play._refresh()
	play.get_node("%TakeControl").pressed.emit()
	live = play.get_node("BattingScreen")
	live.get_node("%Back").pressed.emit()
	await process_frame
	_check(game.plate_appearances == 3 and play.get_node("%TakeControl").disabled,
		"Cancel was not neutral or allowed a reroll")
	play.get_node("%AutoContinue").pressed.emit()
	play.get_node("%AutoContinue").pressed.emit()
	_check(game.plate_appearances == 4, "Duplicate fallback touch advanced another plate")
	await process_frame
	play.get_node("%TakeControl").pressed.emit()
	live = play.get_node("BattingScreen")
	var fallback_ticket: Dictionary = play._batting_ticket.duplicate()
	live.get_node("%AutoContinue").pressed.emit()
	_check(game.plate_appearances == 5 and not game.submit_direct(fallback_ticket, _result("home_run")),
		"Live automatic fallback did not commit exactly once")
	await process_frame
	play.get_node("%OfferFinish").pressed.emit()
	for frame in 120:
		if not game.is_active():
			break
		await process_frame
	_check(game.phase == Auto.Phase.FINAL and main._store.snapshot()["matches"]["completed"] == 2,
		"Manual fast finish did not reach the ordinary rewards path")
	play.get_node("%Start").pressed.emit()
	_outs(game, 5)
	game.auto_play()
	play._refresh()
	play.get_node("%TakeControl").pressed.emit()
	live = play.get_node("BattingScreen")
	shot = live._game
	for index in 3:
		shot.pitch["target"] = Vector2.ZERO
		shot.advance(shot.preparation() + float(shot.pitch["flight"]) + 1.0)
		live._record(Time.get_ticks_usec())
		if index < 2:
			live.get_node("%Next").pressed.emit()
	_check(game.state()["half"] == Match.Half.TOP and game.plate_appearances == 6
		and play.get_node("%PlayTimer").is_stopped(), "Live third strike did not put the away team up")
	live.get_node("%Back").pressed.emit()
	_check(game.phase == Auto.Phase.AUTO and not play.get_node("%PlayTimer").is_stopped(),
		"Returning after direct batting did not resume automatic play")
	var directory := ProjectSettings.globalize_path(main.save_directory)
	main.queue_free()
	await process_frame
	for filename in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)


func _direct(game: Auto, outcome: String) -> void:
	var offer := game.offer()
	_check(not offer.is_empty(), "No valid direct offer in test fixture")
	var request := game.begin_direct()
	var ticket: Dictionary = request["ticket"]
	var count := game.plate_appearances
	_check(game.submit_direct(ticket, _result(outcome)), "Rules rejected direct result " + outcome)
	_check(not game.submit_direct(ticket, _result(outcome)) and game.plate_appearances == count + 1,
		"Direct result was applied more than once")


func _outs(game: Auto, count: int) -> void:
	for index in count:
		_check(game._apply("out", false), "Could not advance scorebook fixture")


func _result(outcome: String) -> Dictionary:
	return {"outcome": outcome, "completed": true, "cancelled": false}


func _read(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _check(condition: bool, message: String) -> void:
	if not condition:
		printerr(message)
		_failures += 1
