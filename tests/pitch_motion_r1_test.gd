extends SceneTree

const Practice = preload("res://scripts/domain/batting_practice.gd")
const Trajectory = preload("res://scripts/ui/batted_trajectory.gd")
const Batter = preload("res://scripts/ui/batter_sprite.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const SAMPLE_OFFSETS := [-.19, -.125, -.075, -.04, -.02, 0, .017, .038, .065, .105, .14, .19]
const FIXTURES := [[100, "changeup", 1], [130, "fastball", 41], [160, "fastball", 100]]
var _config: Dictionary
var _failures := 0
var _tick := 1000000


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_config = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
	_check(Practice.valid_config(_config), "Invalid pitch configuration")
	_balance()
	_paths()
	await _latency()
	quit(1 if _failures else 0)


func _new_pitch(fixture: Array, seed_value: int) -> Practice:
	var game := Practice.new()
	var request := {"seed": seed_value, "pitch_type": fixture[1], "difficulty": "standard",
		"batter_skills": {"contact": 50.5, "power": 50, "discipline": 50},
		"pitcher_skills": {"velocity": fixture[2], "control": 50, "stamina": 50}}
	_check(game.begin(_config, request) and game.next_pitch(), "Fixture failed")
	return game


func _balance() -> void:
	for entry in FIXTURES:
		var contact := 0
		var hits := 0
		var perfect := 0
		var reaction_contact := 0
		var reaction_perfect := 0
		for index in 360:
			var game := _new_pitch(entry, 8800 + index)
			var flight: float = game.pitch["flight"]
			var expected: float = [.80, .625, .45][FIXTURES.find(entry)]
			_check(game.pitch["speed_kmh"] == entry[0] and is_equal_approx(flight, expected), "Speed display and flight diverged")
			if index == 0:
				for sample in [0.0, .25, .5, .9, .98, .99, 1.0]:
					_check(is_equal_approx(game.sample(flight * sample)["depth"], sample), "Pitch depth decelerated")
				var windows := game.windows()
				_check(is_equal_approx(windows[0], .05) and is_equal_approx(windows[1], .11) and is_equal_approx(windows[2], .18), "Timing windows changed")
			game.swing(game.preparation() + flight + SAMPLE_OFFSETS[index % SAMPLE_OFFSETS.size()])
			contact += int(game.last["kind"] in ["ball_in_play", "foul"])
			perfect += int(game.last["timing"] == "perfect")
			hits += int(game.last["outcome"] in ["single", "double", "triple", "home_run"])
			var reaction := _new_pitch(entry, 8800 + index)
			var jitter: float = SAMPLE_OFFSETS[index % SAMPLE_OFFSETS.size()] * .42
			reaction.swing(reaction.preparation() + flight * .70 + .175 + jitter)
			reaction_contact += int(reaction.last["kind"] in ["ball_in_play", "foul"])
			reaction_perfect += int(reaction.last["timing"] == "perfect")
		print("%d km/h / fixed timing n=360 contact=%d hit=%d perfect=%d / reaction contact=%d perfect=%d" %
			[entry[0], contact, hits, perfect, reaction_contact, reaction_perfect])


func _paths() -> void:
	var examples := [["out", "early", "ball_in_play", "ground"], ["double", "perfect", "ball_in_play", "line"],
		["out", "perfect", "ball_in_play", "fly"], ["home_run", "perfect", "ball_in_play", "home_run"],
		["", "late", "foul", "foul"]]
	var origin := Vector2(300, 500)
	var endpoints := {}
	for example in examples:
		var event := {"outcome": example[0], "timing": example[1], "kind": example[2]}
		var before := event.duplicate(true)
		var id := Trajectory.choose(event)
		var path := Trajectory.profile(id)
		_check(id == example[3] and Trajectory.sample(origin, 700.0, 0.0, path) == origin
			and event == before, "The visual trajectory changed a committed outcome")
		endpoints[Trajectory.sample(origin, 700, .2, path)] = true
	_check(endpoints.size() == 5 and Batter.playback_time(.03, 45) == 0.0
		and Batter.playback_time(.03, 0) == .03, "Trajectory or hitstop comparisons collapsed")


func _latency() -> void:
	var scene: PackedScene = load("res://scenes/batting/batting_screen.tscn")
	var screen := scene.instantiate()
	root.add_child(screen)
	screen.clock = func() -> int: return _tick
	var reference: Array[Dictionary] = []
	for duration in [0, 45, -1]: # -1: per-result hit stop (PB-GAMEPLAY-002-R1)
		var timings: Array[int] = []
		var trial := 0
		for entry in FIXTURES:
			for index in 90:
				var game := _new_pitch(entry, 44000 + index)
				game.pitch["target"] = Vector2.ZERO
				game._settings["contact_base"] = 1.0
				game._settings["foul_base"] = 0.0
				screen._game = game
				screen._pitch_start = _tick
				screen._recorded = false
				screen._effect.clear()
				screen.get_node("%Field").hitstop_ms = duration
				var arrival := game.preparation() + float(game.pitch["flight"])
				game.advance(arrival - .05)
				screen._render(arrival - .05, 0.0)
				_tick += roundi(arrival * 1000000.0)
				var start := Time.get_ticks_usec()
				screen._swing()
				timings.append(Time.get_ticks_usec() - start)
				_check(game.last["timing"] == "perfect" and game.last["kind"] == "ball_in_play"
					and screen._effect._duration > 0 and screen._resolved_at == _tick,
					"Impact, committed result and effect dispatch were not synchronous")
				if duration == 0:
					reference.append(game.last.duplicate(true))
				else:
					_check(reference[trial] == game.last, "Hitstop changed the committed result")
				trial += 1
				_tick += 10000
		timings.sort()
		print("hitstop=%d ms / input callback to queued render+effect (us): n=%d p50=%d p95=%d max=%d" %
			[duration, timings.size(), timings[timings.size() / 2], timings[ceili(timings.size() * .95) - 1], timings[-1]])
	screen.free()
	await process_frame


func _check(valid: bool, message: String) -> void:
	if not valid:
		printerr(message)
		_failures += 1
