extends SceneTree
## PB-ART-003 presentation: MatchDirector cue plans and timing, settings validation, skip and pause,
## club kits, the broadcast stage contract, and proof that presentation never changes a match result.

const Director := preload("res://scripts/ui/match/match_director.gd")
const Palette := preload("res://scripts/ui/match/team_palette.gd")
const Hud := preload("res://scripts/ui/match/match_hud.gd")
const Broadcast := preload("res://scripts/ui/match/broadcast_field.gd")
const Play := preload("res://scenes/match/play_match_screen.tscn")
const Auto := preload("res://scripts/services/auto_match.gd")
const Catalog := preload("res://scripts/infrastructure/player_catalog.gd")
const Loader := preload("res://scripts/infrastructure/test_club_loader.gd")
const Stadium := preload("res://scripts/ui/stadium_art.gd")
const EMPTY := ["", "", ""]
const SEEDS := [11, 12, 13]

var _failures := 0
var _settings: Dictionary


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	TranslationServer.set_locale("ko")
	_settings = Director.load_settings()
	_check(not _settings.is_empty(), "match_presentation.json did not validate")
	_test_validation()
	_test_plans()
	_test_speeds()
	_test_runtime()
	_test_kits()
	_test_stage()
	await _test_same_results()
	await _test_modes()
	if _failures == 0:
		print("PB-ART-003 director plans, 1x/2x/4x holds, skip, kits, broadcast stage and seed-identical results, auto/semi-auto/manual flows passed.")
	quit(1 if _failures > 0 else 0)


func _test_validation() -> void:
	var broken := _settings.duplicate(true)
	broken["schema_version"] = 2
	_check(not Director.valid_settings(broken), "Unknown schema accepted")
	broken = _settings.duplicate(true)
	broken["hold"].erase("home_run")
	_check(not Director.valid_settings(broken), "Missing hold accepted")
	broken = _settings.duplicate(true)
	broken["hold"]["routine"] = [-1, 0.3]
	_check(not Director.valid_settings(broken), "Negative hold accepted")
	broken = _settings.duplicate(true)
	broken["banners"].erase("walk")
	_check(not Director.valid_settings(broken), "Missing banner accepted")
	_check(not Director.valid_settings("text") and not Director.valid_settings(null), "Non-object settings accepted")


func _event(outcome: String, runs := 0, bases := EMPTY, half := 0, half_ended := false) -> Dictionary:
	return {"outcome": outcome, "runs": runs, "bases_before": PackedStringArray(bases), "bases_after": PackedStringArray(EMPTY), "half": half,
		"inning": 3, "batter_id": "card-b", "half_ended": half_ended, "scorers": []}


func _context(speed := 1, before := [0, 0], after := [0, 0], final := false, effects := true) -> Dictionary:
	return {"tick": 0.7 / speed, "speed": speed, "effects": effects, "consecutive": true, "final": final,
		"score_before": before, "score_after": after}


func _test_plans() -> void:
	var cases := [
		[_event("out"), "routine"], [_event("walk"), "routine"], [_event("single"), "hit"],
		[_event("double"), "extra_base"], [_event("triple"), "extra_base"], [_event("home_run", 1), "home_run"],
		[_event("strikeout"), "routine"], [_event("strikeout", 0, ["", "card-r", ""]), "key_strikeout"],
		[_event("strikeout", 0, ["", "", "card-r"]), "key_strikeout"], [_event("single", 1), "scoring"],
		[_event("out", 1), "scoring"], [_event("double", 2), "scoring"],
	]
	for item in cases:
		var cue := Director.plan(item[0], _context(), _settings)
		_check(cue["kind"] == item[1], "%s classified as %s" % [item[0]["outcome"], cue["kind"]])
		_check(cue == Director.plan(item[0], _context(), _settings), "Same inputs gave a different cue")
	var walk_off := Director.plan(_event("single", 1, ["", "", "card-r"], 1), _context(1, [3, 3], [3, 4], true), _settings)
	_check(walk_off["kind"] == "walk_off" and walk_off["walk_off"] and walk_off["cut_in"], "Walk-off not recognised")
	var top_final := Director.plan(_event("single", 1, EMPTY, 0), _context(1, [3, 3], [4, 3], true), _settings)
	_check(not top_final["walk_off"], "Top-half final run marked as walk-off")
	var lone := Director.plan(_event("single", 1), _context(1, [0, 2], [1, 2]), _settings)
	_check(lone["kind"] == "scoring" and not lone["cut_in"], "One-run single without lead change got a cut-in")
	var pair := Director.plan(_event("double", 2), _context(1, [0, 2], [2, 2]), _settings)
	_check(pair["cut_in"], "Two-run play missed its cut-in")
	var go_ahead := Director.plan(_event("single", 1, EMPTY, 1), _context(1, [2, 2], [2, 3]), _settings)
	_check(go_ahead["lead_change"] and go_ahead["cut_in"], "Go-ahead run missed its cut-in")
	_check(Director.plan(_event("home_run", 1), _context(), _settings)["cut_in"], "Home run missed its cut-in")
	_check(not Director.plan(_event("out"), _context(), _settings)["cut_in"], "Routine out got a cut-in")
	var banner: Dictionary = Director.plan(_event("home_run", 1), _context(), _settings)["banner"]
	_check(int(banner["size"]) == 3 and banner["color"] == "#ffd679", "Home run banner is not the largest gold one")


func _test_speeds() -> void:
	var out_1x := Director.plan(_event("out"), _context(1), _settings)
	var out_2x := Director.plan(_event("out"), _context(2), _settings)
	_check(is_equal_approx(out_1x["hold"], 0.7) and is_equal_approx(out_2x["hold"], 0.35),
		"Routine plate appearance is slower than the engine tick")
	_check(out_1x["motion"] > 0.0 and out_1x["motion"] < out_1x["hold"], "Routine motion outlasts its hold")
	var homer_1x := Director.plan(_event("home_run", 1), _context(1), _settings)
	var homer_2x := Director.plan(_event("home_run", 1), _context(2), _settings)
	_check(is_equal_approx(homer_1x["hold"], 3.0) and is_equal_approx(homer_2x["hold"], 1.5), "Home run hold changed")
	for outcome in ["out", "single", "double", "home_run", "strikeout"]:
		var fast := Director.plan(_event(outcome, 1), _context(4), _settings)
		_check(is_equal_approx(fast["hold"], 0.175) and fast["motion"] == 0.0 and not fast["cut_in"],
			"4x added presentation time to " + outcome)
	var ended := Director.plan(_event("out", 0, EMPTY, 0, true), _context(1), _settings)
	_check(is_equal_approx(ended["hold"], 0.7 + 0.4), "Half-inning change did not add its band time")
	var plain := Director.plan(_event("home_run", 1), _context(1, [0, 0], [1, 0], false, false), _settings)
	_check(is_equal_approx(plain["hold"], 1.8) and plain["motion"] == 0.0 and not plain["cut_in"],
		"Effects off did not shorten the cue to a banner")
	var jump := _context(1)
	jump["consecutive"] = false
	_check(Director.plan(_event("double"), jump, _settings)["motion"] == 0.0, "Non-consecutive snapshot animated")
	_check(Director.plan(_event("double"), _context(1), {})["hold"] == 0.7, "Missing settings changed the tick")
	# PB-009 observed shares and 80.3 plate appearances per game, routine runs ignored: the expected 1x
	# and 2x presentation lengths must sit inside the approved windows.
	var shares := {"strikeout": .22, "walk": .081, "out": .449, "single": .149, "double": .054, "triple": .005,
		"home_run": .042}
	for speed in [1, 2]:
		var total := 0.0
		for outcome in shares:
			total += float(shares[outcome]) * float(Director.plan(_event(outcome, 1 if outcome == "home_run" else 0),
				_context(speed), _settings)["hold"])
		var seconds := total * 80.3 + 17.0 * float(_settings["inning_change"][speed - 1])
		var window := [60.0, 90.0] if speed == 1 else [30.0, 45.0]
		_check(seconds >= window[0] * 0.85 and seconds <= window[1], "%dx model length %.1fs" % [speed, seconds])


func _test_runtime() -> void:
	var director: Node = Director.new()
	root.add_child(director)
	var running := [true]
	director.running = func() -> bool: return running[0]
	var finished: Array = []
	director.cue_finished.connect(func(cue: Dictionary) -> void: finished.append(cue))
	var cue := Director.plan(_event("home_run", 1), _context(1), director.settings)
	director.present(cue)
	_check(director.is_playing() and is_equal_approx(director.hold_seconds(), 3.0), "Cue hold not started")
	_check(not director.skip(), "Skip accepted before skip_after")
	director._process(0.3)
	_check(is_equal_approx(director.hold_seconds(), 2.7), "Hold did not count down")
	_check(is_equal_approx(director.motion_left(), float(cue["motion"]) - 0.3), "Replay reveal time is wrong")
	running[0] = false
	director._process(1.0)
	_check(is_equal_approx(director.hold_seconds(), 2.7), "Paused hold kept counting down")
	running[0] = true
	_check(director.skip() and not director.is_playing() and finished.size() == 1, "Skip did not end the cue")
	director.present(Director.plan(_event("out"), _context(2), director.settings))
	director._process(1.0)
	_check(not director.is_playing() and finished.size() == 2, "Finished cue did not report")
	director.free()


func _test_kits() -> void:
	var kits := Palette.match_kits("league-crimson", false, "league-crimson", false)
	_check(kits["away"].get("road", false) and kits["away"]["main"] == Palette.PEARL, "Same colours did not switch to road kit")
	kits = Palette.match_kits("user-club", true, "league-frost", false)
	_check(not kits["away"].has("road") and Palette.distance(kits["home"]["main"], kits["away"]["main"]) >= Palette.CLASH,
		"Distinct clubs were not kept apart")
	_check(Palette.home_kit("test-silver-ridge", false) == Palette.home_kit("test-silver-ridge", false), "Kit not stable")
	_check(Hud.inning_text(3, true) == "3회 말" and Hud.inning_text(1, false) == "1회 초", "Inning caption wrong")


func _test_stage() -> void:
	var field: Control = Broadcast.new()
	field.stadium_view = true
	field.immersive = true
	root.add_child(field)
	field.size = Vector2(696, 820)
	_check(field._base_points.size() == 4 and field._fielders.size() == 9, "Broadcast stage lost its anchors")
	var art: Rect2 = field._image_rect()
	for position in field._fielders:
		var point: Vector2 = art.position + field._fielders[position] * art.size
		_check(Rect2(Vector2.ZERO, field.size).has_point(point), position + " is outside the portrait stage")
	for base in field._base_points:
		_check(Rect2(Vector2.ZERO, field.size).has_point(art.position + base * art.size), "A base is off stage")
	var occupied := PackedStringArray(["card-b", "", ""])
	field.show_snapshot("m", 0, PackedStringArray(EMPTY), {})
	var event := {"outcome": "single", "bases_before": PackedStringArray(EMPTY), "bases_after": occupied, "scorers": [],
		"runs": 0, "half": 0, "inning": 1, "batter_id": "card-b", "half_ended": false}
	field.show_snapshot("m", 1, occupied, {}, event, 0.8)
	_check(field.is_replaying() and field._bases == occupied and field._motion.size() == 1, "Single did not replay")
	var ended := event.duplicate()
	ended["half_ended"] = true
	ended["bases_before"] = occupied
	field.show_snapshot("m", 2, PackedStringArray(EMPTY), {}, ended, 0.8)
	_check(field.is_replaying() and field._bases == PackedStringArray(EMPTY), "Third out did not replay on the old half")
	field.show_snapshot("m", 5, PackedStringArray(EMPTY), {}, event, 0.8)
	_check(not field.is_replaying(), "A jump in plate appearances replayed a stale event")
	field.show_snapshot("m", 6, occupied, {}, event, 0.0)
	_check(not field.is_replaying() and field._bases == occupied, "Zero motion still replayed")
	field.free()


## The same seed played with full presentation through the play screen and as a bare engine loop.
func _test_same_results() -> void:
	var catalog := Catalog.new()
	_check(catalog.load_files(), "Catalog did not load")
	for seed in SEEDS:
		var home = Loader.load_club(catalog)
		var away = Loader.load_club(catalog)
		away.club_id = "test-silver-ridge"
		var play: Control = Play.instantiate()
		root.add_child(play)
		play.setup(home, away, catalog)
		play.launch_mode("auto")
		play._game._rng.seed = seed
		var cues := 0
		for guard in 400:
			if not play._game.is_active():
				break
			play._on_timeout()
			if play._director.is_playing():
				cues += 1
		var shown := _digest(play._game)
		_check(cues > 30, "Presentation cues were not produced (%d)" % cues)
		_check(play._timer.wait_time >= play._game.tick_seconds() or not play._game.is_active(), "Timer below engine tick")
		play.queue_free()
		await process_frame

		var bare := Auto.new()
		var home_b = Loader.load_club(catalog)
		var away_b = Loader.load_club(catalog)
		away_b.club_id = "test-silver-ridge"
		bare.start_match(home_b, away_b, catalog, _read("res://data/config/match_config.json"),
			_read("res://data/config/plate_appearance_config.json"), _read(Catalog.TEST_SCHEMA), null, "auto",
			_read(Auto.INTERVENTION_CONFIG))
		bare._rng.seed = seed
		bare.auto_play()
		for guard in 400:
			if not bare.tick():
				break
		_check(shown == _digest(bare), "Seed %d result changed under presentation" % seed)


## Semi-auto offers and manual batting still open the live batting screen, now in the same dome and kits,
## and every mode reaches a final result.
func _test_modes() -> void:
	var catalog := Catalog.new()
	catalog.load_files()
	for mode in ["auto", "semi_auto", "manual"]:
		var home = Loader.load_club(catalog)
		var away = Loader.load_club(catalog)
		away.club_id = "test-silver-ridge"
		var play: Control = Play.instantiate()
		root.add_child(play)
		play.setup(home, away, catalog)
		var direct_seen := false
		if mode == "manual":
			play.launch_mode("manual")
		else:
			play.select_mode(mode)
			play._start()
			play._auto_play()
		play._game._rng.seed = 21
		for guard in 600:
			if not play._game.is_active():
				break
			if is_instance_valid(play._batting_screen):
				var live: Control = play._batting_screen
				var field: Control = live.get_node("%Field")
				# PB-VISUAL-002: live batting plays in the rendered dusk ballpark (was the wide dome, index 2).
				_check(field.stadium_index == Stadium.V2 and not live.presentation.get("kit", {}).is_empty(),
					mode + " live batting did not use the match ballpark and kits")
				direct_seen = true
				live.auto_continue_requested.emit(play._batting_ticket.duplicate())
				await process_frame
				continue
			if not play._game.pending_offer().is_empty():
				if mode != "auto" and not direct_seen:
					play._take_control()
				else:
					play._continue_offer()
				await process_frame
				continue
			play._on_timeout()
		_check(play._game.phase == Auto.Phase.FINAL, "%s match did not finish: phase %d pa %d offer %s blocked %s" % [mode,
			play._game.phase, play._game.plate_appearances, str(play._game.pending_offer()), str(play._blocked())])
		_check(mode == "auto" or direct_seen, mode + " never offered live batting")
		play.queue_free()
		await process_frame


## Card instance ids are random per club load, so records are keyed by batting order and the pitcher slot.
static func _digest(game: Object) -> String:
	var parts := PackedStringArray([str(game.plate_appearances), str(game.score(0)), str(game.score(1))])
	for side in [0, 1]:
		var team: Dictionary = game.team_state(side)
		for card_id in team["batting_order"]:
			parts.append(JSON.stringify(team["records"][card_id], "", true))
		parts.append(JSON.stringify(team["records"][team["pitcher_id"]], "", true))
		parts.append(JSON.stringify(team["inning_runs"], "", true))
	return "\n".join(parts).sha256_text()


func _read(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
