extends SceneTree

const Practice = preload("res://scripts/domain/batting_practice.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const DEFAULT_BATTER := {"contact": 50, "power": 50, "discipline": 50}
const DEFAULT_PITCHER := {"velocity": 50, "control": 50, "stamina": 50}
var _config: Dictionary
var _failures := 0
var _tick := 1000000


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_config = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
	_test_flight()
	_test_counts()
	_test_frames()
	_test_skills()
	await _test_screen()
	if _failures == 0:
		print("PB-015 trajectories, timing, counts, skill impact, lifecycle, layout and save isolation passed.")
	quit(1 if _failures else 0)


func _game(seed: int = 77, type: String = "fastball", batter: Dictionary = DEFAULT_BATTER,
		pitcher: Dictionary = DEFAULT_PITCHER, config: Dictionary = _config) -> Practice:
	var game := Practice.new()
	var request := {"seed": seed, "pitch_type": type, "batter_skills": batter, "pitcher_skills": pitcher,
		"card_id": "card-1", "match_state": {"outs": 1, "bases": ["a", "", ""]}, "tactic": "contact"}
	_check(game.begin(config, request) and game.next_pitch(), "Could not configure an appearance")
	return game


func _test_flight() -> void:
	var previous_points: Array[Vector2] = []
	var times: Dictionary = {}
	for type in Practice.PITCH_TYPES:
		var game := _game(50, type)
		var flight: float = game.pitch["flight"]
		var middle: Dictionary = game.sample(flight * 0.5)
		var point: Vector2 = middle["offset"]
		_check(point not in previous_points, "Two pitch types share a midpoint")
		previous_points.append(point)
		times[type] = flight
		_check(game.sample(0.0) == {"depth": 0.0, "offset": Vector2.ZERO}
			and is_equal_approx(game.sample(flight)["depth"], 1.0)
			and game.sample(flight)["offset"].is_equal_approx(game.pitch["target"]),
			"Pitch missed its configured endpoints")
		for index in range(1, 100):
			var previous: Dictionary = game.sample(flight * float(index - 1) / 100.0)
			var current: Dictionary = game.sample(flight * float(index) / 100.0)
			_check(current["depth"] > previous["depth"] and current["offset"].distance_to(previous["offset"]) < 0.15,
				"Flight path was not continuous and approaching")
		var expected := "called_strike" if game.in_zone(game.pitch["target"]) else "ball"
		game.advance(game.preparation() + flight)
		_check(game.phase == Practice.Phase.FLIGHT and game.last.is_empty(), "Pitch resolved before late window")
		game.advance(game.preparation() + flight + game.windows()[2] + 0.001)
		_check(game.last["kind"] == expected, "Take missed the configured strike zone")
	_check(times["fastball"] < times["slider"] and times["slider"] < times["curveball"]
		and times["curveball"] < times["changeup"], "Test pitch speeds have the wrong order")
	_check(_game(101, "random").pitch == _game(101, "random").pitch, "Random pitch seed was not reproducible")
	var config := _config.duplicate(true)
	config["test_defaults"]["timing_ms"] = [110, 50, 180]
	_check(not Practice.valid_config(config), "Invalid timing config was accepted")


func _test_counts() -> void:
	var game := _game()
	var snapshot := game.context()
	snapshot["match_state"]["outs"] = 2
	_check(game.context()["match_state"]["outs"] == 1 and game.context()["tactic"] == "contact",
		"Integration context escaped its snapshot")
	var arrival: float = game.pitch["flight"]
	var good := game.windows()[1]
	for sample in [[-good - 0.001, "too_early"], [-good, "early"], [-0.050, "perfect"],
			[0, "perfect"], [0.050, "perfect"], [0.051, "late"], [good, "late"], [good + 0.001, "too_late"]]:
		_check(game.timing_at(arrival + sample[0]) == sample[1], "Timing boundary failed: %s" % [sample])
	_check(not game.swing(0.0), "Windup accepted a swing")
	_check(game.swing(game.preparation() + 0.02) and game.last["kind"] == "swinging_strike",
		"Swing outside the timing window did not miss")
	_check(not game.swing(game.preparation() + 0.03), "Second swing resolved")
	game = _game()
	game.pitch["target"] = Vector2(2.0, 1.0)
	_check(game.swing(_arrival(game)) and game.last["kind"] == "swinging_strike"
		and game.last["timing"] == "perfect", "Unreachable ball hit on perfect timing")
	for fixture in [[Vector2(1.3, 0), 4, "walk"], [Vector2.ZERO, 3, "strikeout"]]:
		game = _game()
		for index in fixture[1]:
			game.pitch["target"] = fixture[0]
			game.advance(_arrival(game) + 1.0)
			if index + 1 < fixture[1]:
				_check(game.next_pitch(), "Count blocked the next pitch")
		var result := game.result()
		_check(result["completed"] and result["outcome"] == fixture[2]
			and result["pitch_count"] == fixture[1], "Wrong count result")
		_check(not game.next_pitch() and not game.swing(_arrival(game)) and game.result() == result,
			"Completed result was mutable")
	var forced_foul := _config.duplicate(true)
	forced_foul["test_defaults"]["contact_base"] = 1.0
	forced_foul["test_defaults"]["spatial_penalty"] = 0.0
	forced_foul["test_defaults"]["foul_base"] = 1.0
	game = _game(77, "fastball", DEFAULT_BATTER, DEFAULT_PITCHER, forced_foul)
	for index in 4:
		game.pitch["target"] = Vector2.ZERO
		_check(game.swing(_arrival(game)) and game.last["kind"] == "foul"
			and game.strikes == mini(index + 1, 2), "Two-strike foul advanced the count")
		_check(game.next_pitch(), "Foul ended the appearance")


func _test_frames() -> void:
	var expected: Dictionary = {}
	for fps in [30, 60, 120]:
		var game := _game(555, "curveball")
		var touch := _arrival(game) + 0.043
		for frame in range(ceili(touch * fps)):
			game.advance(float(frame) / fps)
		_check(game.swing(touch), "FPS sampling lost the same touch")
		if expected.is_empty():
			expected = game.last.duplicate()
		_check(expected == game.last and game.result()["pitch_count"] == 1, "FPS changed touch result")
	_check(expected["timing"] == "perfect", "Fixed touch must be perfect")


func _test_skills() -> void:
	var results := {"low_contact": 0, "high_contact": 0, "low_power": 0, "high_power": 0, "non_hr_perfect": 0}
	var low := {"contact": 1, "power": 1, "discipline": 50}
	var high := {"contact": 100, "power": 1, "discipline": 50}
	var slugger := {"contact": 1, "power": 100, "discipline": 50}
	for seed_value in 500:
		for hitter in [low, high, slugger]:
			var game := _game(seed_value, "fastball", hitter)
			game.pitch["target"] = Vector2(0.40, 0.12)
			game.swing(_arrival(game) + 0.13)
			if game.last["kind"] in ["foul", "ball_in_play"]:
				if hitter != slugger:
					results["low_contact" if hitter == low else "high_contact"] += 1
			game = _game(seed_value, "fastball", hitter)
			game.pitch["target"] = Vector2.ZERO
			game.swing(_arrival(game))
			var outcome: String = game.last["outcome"]
			if outcome in ["double", "triple", "home_run"] and hitter != high:
				results["low_power" if hitter == low else "high_power"] += 1
			if outcome not in ["", "home_run"]:
				results["non_hr_perfect"] += 1
	_check(results["high_contact"] > results["low_contact"] and results["high_power"] > results["low_power"]
		and results["non_hr_perfect"] > 0, "Ability comparison or perfect outcome failed")
	var weak := _game(50, "fastball", DEFAULT_BATTER, {"velocity": 1, "control": 1, "stamina": 50})
	var ace := _game(50, "fastball", DEFAULT_BATTER, {"velocity": 100, "control": 100, "stamina": 50})
	var target := Vector2(0.10, -0.18)
	_check(ace.pitch["flight"] < weak.pitch["flight"]
		and target.distance_to(ace.pitch["target"]) < target.distance_to(weak.pitch["target"]),
		"Pitcher velocity/control did not affect flight/spread")
	print("500 paired seeds: %s" % [results])


func _test_screen() -> void:
	var scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	var main := scene.instantiate()
	main.save_directory = "user://test-batting-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(main)
	var snapshot: Dictionary = main._store.snapshot()
	main.get_node("%Lobby").get_node("%BattingPractice").pressed.emit()
	var screen := main.get_node_or_null("BattingScreen")
	if screen == null:
		_check(false, "Practice missing from main scene")
		return
	screen.clock = func() -> int: return _tick
	screen.get_node("%Start").pressed.emit()
	await process_frame
	await process_frame
	if screen._game == null:
		_check(false, "Practice setup did not start")
		return
	var game: Practice = screen._game
	_check(game.phase == Practice.Phase.PREPARING and screen.get_node("%Swing").disabled, "Windup UI state")
	for dimensions in [Vector2i(360, 640), Vector2i(393, 852), Vector2i(540, 720)]:
		root.size = dimensions
		await process_frame
		await process_frame
		var rect: Rect2 = root.get_visible_rect()
		for name in ["%Swing", "%Next", "%Pause", "%Back"]:
			var button: Button = screen.get_node(name)
			_check(rect.encloses(button.get_global_rect()) and button.size.y >= 60.0, "Clipped control " + name)
		var field: Control = screen.get_node("%Field")
		var swing: Control = screen.get_node("%Swing")
		var count: Control = screen.get_node("%Count")
		_check(field.size.y > 350.0 and count.size.x > 220.0
			and field.get_global_rect().end.y <= swing.get_global_rect().position.y,
			"Field collapsed, count column wrapped or field overlapped controls")
	_tick += ceili(game.preparation() * 1000000) + 10000
	screen._process(0.0)
	_check(not screen.get_node("%Swing").disabled, "Flight did not enable SWING")
	screen.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_tick += 5000000
	screen.get_node("%Swing").pressed.emit()
	screen.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_check(not screen.is_processing() and game.last.is_empty() and game.paused,
		"Background or resume produced an automatic pitch result")
	screen.get_node("%Pause").pressed.emit()
	_tick += ceili((float(game.pitch["flight"]) - 0.01) * 1000000)
	screen.get_node("%Swing").pressed.emit()
	var first: Dictionary = game.last.duplicate()
	for spam in range(100):
		screen.get_node("%Swing").pressed.emit()
	_check(not first.is_empty() and first["timing"] == "perfect" and first == game.last
		and screen._stats["swings"] == 1, "Touch did not remain consistent after suspension")
	for index in 3:
		if screen._stats["appearances"] > 0:
			break
		screen.get_node("%Next").pressed.emit()
		screen._game.pitch["target"] = Vector2.ZERO
		_tick += ceili((_arrival(screen._game) + 1.0) * 1000000)
		screen._process(0.0)
	_check(screen._stats["appearances"] == 1, "Practice completed appearance was not recorded")
	var resolved: Practice = screen._game
	_tick += 1300000
	screen._process(0.0)
	_check(screen._game != resolved and screen._game.phase == Practice.Phase.PREPARING and not screen._recorded,
		"Practice did not automatically start the next appearance")
	var previous_swings: int = screen._stats["swings"]
	for spam in range(100):
		screen.get_node("%Swing").pressed.emit()
	_check(screen._stats["swings"] == previous_swings and screen._game.last.is_empty(),
		"Windup spam registered a swing")
	var unfinished: Practice = screen._game
	screen.get_node("%Back").pressed.emit()
	_check(unfinished.result()["cancelled"] and not screen.is_processing(), "Leaving did not cancel and stop processing")
	await process_frame
	_check(not is_instance_valid(screen) and main.get_node("%Lobby").get_node("%BattingPractice").is_visible_in_tree(),
		"Practice leaked its screen or blocked return")
	var current: Dictionary = main._store.snapshot()
	for field in ["club", "matches", "extensions"]:
		_check(snapshot[field] == current[field], "Practice mutated persistent " + field)
	var directory := ProjectSettings.globalize_path(main.save_directory)
	for filename in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	main.queue_free()
	await process_frame


func _arrival(game: Practice) -> float:
	return game.preparation() + float(game.pitch["flight"])


func _check(condition: bool, message: String) -> void:
	if not condition:
		printerr(message)
		_failures += 1
