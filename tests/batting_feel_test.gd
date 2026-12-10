extends SceneTree
## PB-GAMEPLAY-002-R1 batting feel: vibration levels and their settings migration, haptic patterns per result and
## level, hit stop per result (display only), the result line, and the swing's approach, smear, take and return.
const Haptics := preload("res://scripts/ui/haptic_feedback.gd")
const Field := preload("res://scripts/ui/batting_field.gd")
const Screen := preload("res://scripts/ui/batting_screen.gd")
const DirectBatter := preload("res://scripts/ui/characters/direct_batter.gd")
const Practice := preload("res://scripts/domain/batting_practice.gd")
const SETTINGS := "user://presentation.cfg"

var failures := 0
var now_ms := 0
var calls: Array = []


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var presentation := root.get_node_or_null("Presentation")
	while presentation != null and presentation.haptics == null:
		await process_frame
	if presentation != null:
		_settings(presentation)
	_patterns()
	_hitstop()
	_result_lines()
	await _swing()
	print("Batting feel failures: %d" % failures)
	quit(int(failures > 0))


## Build 26/27 files (only the on/off flag) read ON as normal and OFF as off; every level saves with the flag, so an
## older build still reads it; an older caller that only sets the flag plays at the default level.
func _settings(presentation: Node) -> void:
	var had := FileAccess.file_exists(SETTINGS)
	var saved := FileAccess.get_file_as_bytes(SETTINGS) if had else PackedByteArray()
	for case in [[true, null, 2], [false, null, 0], [true, 1, 1], [true, 3, 3], [false, 3, 0], [true, 9, 2]]:
		var config := ConfigFile.new()
		for key in ["sound", "vibration", "shake", "effects"]:
			config.set_value("presentation", key, case[0] if key == "vibration" else true)
		if case[1] != null:
			config.set_value("presentation", "vibration_level", case[1])
		config.save(SETTINGS)
		presentation.load_options()
		check(presentation.vibration_level == case[2] and presentation.options["vibration"] == case[0],
			"settings %s read as level %d" % [str(case), presentation.vibration_level])
	check(presentation.options.keys() == ["sound", "vibration", "shake", "effects"], "options keys unchanged")
	for level in [1, 3, 0, 2]:
		check(presentation.save_vibration_level(level), "save level %d" % level)
		var config := ConfigFile.new()
		config.load(SETTINGS)
		check(int(config.get_value("presentation", "vibration_level")) == level
			and bool(config.get_value("presentation", "vibration")) == (level > 0), "level %d stored with the flag" % level)
	presentation.save_vibration_level(0)
	check(presentation.haptic("homerun", "direct", "feel-off") == 0, "off: no haptics")
	presentation.options["vibration"] = true
	check(presentation.haptic("hit", "direct", "feel-on") > 0 and presentation.haptics.level == "normal",
		"flag on without a level plays at normal")
	presentation.save_vibration_level(3)
	check(presentation.haptic("homerun", "auto", "feel-auto") == 0, "auto matches never vibrate")
	check(presentation.haptic("homerun", "direct", "feel-hr") == 3 and presentation.haptic("homerun", "direct", "feel-hr") == 0,
		"strong home run: three pulses, once per event")
	presentation.save_option("vibration", false)
	check(presentation.vibration_level == 0, "the on/off switch turns the level off")
	presentation.save_option("vibration", true)
	check(presentation.vibration_level == 2, "switching on again gives normal")
	if had:
		var file := FileAccess.open(SETTINGS, FileAccess.WRITE)
		file.store_buffer(saved)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	presentation.load_options()


## Each result is stronger at each level (more on-time; weak never more than normal), every pulse of a pattern plays
## (off steps keep the quiet gap), pulses stay within the cap, amplitudes 0..1, whiff silent at weak.
func _patterns() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/ui/haptic_feedback.json"))
	var h := Haptics.new()
	h.configure(config)
	h.set_context("direct")
	h.backend = func(ms: int, amplitude: float) -> void: calls.append([now_ms, ms, amplitude])
	h.clock = func() -> int: return now_ms
	root.add_child(h)
	var gap := int(config["haptics"]["min_gap_ms"])
	for result in ["whiff", "foul", "hit", "perfect", "homerun", "signature"]:
		var totals := []
		for level in ["weak", "normal", "strong"]:
			h.level = level
			var spec := h.spec_for(result)
			var pattern: Array = spec.get("pattern", [])
			for i in range(1, pattern.size(), 2):
				check(int(pattern[i]) >= gap, "%s %s off step below the quiet gap" % [result, level])
			check(float(spec["amplitude"]) >= 0.0 and float(spec["amplitude"]) <= 1.0, "%s %s amplitude" % [result, level])
			calls.clear()
			now_ms += 3000
			var queued := h.play(result, "%s-%s" % [result, level])
			for i in 600:
				now_ms += 1
				h._flush()
			var on := 0
			for call in calls:
				on += int(call[1])
				check(int(call[1]) <= int(config["haptics"]["max_pulse_ms"]), "pulse cap")
			check(calls.size() == queued and queued == (pattern.size() + 1) / 2 - pattern.filter(func(v): return int(v) == 0).size(),
				"%s %s: every pulse plays (%d of %d)" % [result, level, calls.size(), queued])
			totals.append(on)
		check(totals[0] <= totals[1] and totals[1] < totals[2], "%s strength by level %s" % [result, str(totals)])
	h.level = "weak"
	check(h.play("whiff", "w-weak") == 0, "weak: whiff silent")
	h.level = "off"
	check(h.play("homerun", "hr-off") == 0, "off: silent")
	h.free()


## Whiffs never hold; foul < hit < perfect < home run <= 90 ms. The field holds the swing and the ball at the
## contact frame for that long and the judge's result and clock are untouched by the display.
func _hitstop() -> void:
	var stops := []
	for event in [{"kind": "swinging_strike", "timing": "late"}, {"kind": "foul", "timing": "early"},
			{"kind": "ball_in_play", "timing": "late", "outcome": "single"},
			{"kind": "ball_in_play", "timing": "perfect", "outcome": "out"},
			{"kind": "ball_in_play", "timing": "perfect", "outcome": "home_run"}]:
		stops.append(Field.result_hitstop(event))
	check(stops[0] == 0 and stops[1] > 0 and stops[1] < stops[2] and stops[2] < stops[3] and stops[3] < stops[4]
		and stops[4] <= 90, "hit stop per result %s" % str(stops))
	check(Field.result_hitstop({"kind": "called_strike"}) == 0 and Field.result_hitstop({"kind": "ball"}) == 0,
		"no hit stop without contact")
	check(Field.result_hitstop({"kind": "foul", "timing": "perfect"}) == stops[1], "a perfect-timing foul holds as a foul")
	var field := Field.new()
	check(field.hitstop_ms == -1, "matches and practice hold per result by default")
	field.free()


func _result_lines() -> void:
	var cases := [[{"kind": "ball_in_play", "timing": "perfect", "outcome": "double"}, "Two-base hit  ·  Right on time"],
		[{"kind": "ball_in_play", "timing": "perfect", "outcome": "home_run"}, "Home run!"],
		[{"kind": "swinging_strike", "timing": "too_early", "outcome": ""}, "Swing and miss  ·  Way early"],
		[{"kind": "swinging_strike", "timing": "late", "outcome": "strikeout"}, "Strikeout swinging  ·  A bit late"],
		[{"kind": "called_strike", "timing": "", "outcome": ""}, "Strike"],
		[{"kind": "ball", "timing": "", "outcome": "walk"}, "Walk"],
		[{"kind": "foul", "timing": "late", "outcome": ""}, "Foul ball  ·  A bit late"]]
	var copy: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/ui/ko.json"))
	for case in cases:
		var line: String = Screen.result_line(case[0])
		if TranslationServer.get_locale().begins_with("en"):
			check(line == case[1], "result line %s: %s" % [str(case[0]), line])
		check(not line.contains("BALL IN PLAY") and not line.contains("인플레이"), "no judgement jargon: " + line)
	for word in Screen.RESULT_WORDS.values() + Screen.TIMING_WORDS.values() + ["Foul ball", "Swing and miss",
			"Strikeout swinging", "Strikeout looking", "Strike", "Ball", "Solid contact", "Hitstop by result",
			"Hitstop off", "Vibration: off", "Vibration: weak", "Vibration: normal", "Vibration: strong"]:
		check(copy.has(word), "Korean copy for " + word)


## The stride ends planted PLANT_AHEAD before the plate and the hands reach the launch at the plate, never going
## back; the contact pose shows on the input frame (no delay) with the bat's sweep behind it; the idle sway does not
## repeat at a fixed period; a take and a return blend forward and finish in their time.
func _swing() -> void:
	var batter := DirectBatter.new()
	root.add_child(batter)
	batter.setup("test-ash", {"main": Color.BLUE})
	batter.arrange(Vector2(360, 900), Vector2(98, 74), Vector2(720, 1280))
	var flight := 0.5
	var last := -1.0
	for i in 60:
		var since := flight - 0.6 + i * 0.01
		var t := batter.approach_time(1.0, since, flight)
		check(t >= last - 0.0001, "approach went back at %.2f" % since)
		last = t
	check(is_equal_approx(batter.approach_time(1.0, flight, flight), batter.driver.event("launch")), "launch at the plate")
	check(is_equal_approx(batter.approach_time(1.0, flight - DirectBatter.PLANT_AHEAD, flight), batter.driver.event("plant")),
		"front foot down before the early window")
	var samples := []
	for i in 200:
		samples.append(DirectBatter.idle_time(i * 0.1))
	check(samples.min() >= 0.0 and samples.max() <= DirectBatter.IDLE_END, "idle inside the waggle")
	var repeats := 0
	for i in range(0, 190):
		repeats += int(absf(samples[i] - samples[i + 9]) < 0.002)
	check(repeats < 20, "idle sway repeats like a metronome (%d)" % repeats)
	# Contact on the input frame, then the sweep.
	var state := {"elapsed": 1.0 + flight, "preparation": 1.0, "flight": flight, "playback": 0.0, "kind": "ball_in_play",
		"outcome": "single", "input_time": flight, "feedback": 0.0, "idle": 5.0, "contact": Vector2(360, 900), "windup": 1.0}
	batter.update(state)
	check(is_equal_approx(batter._shown, batter.driver.event("contact")), "contact pose on the input frame")
	check(batter._smear.size() == DirectBatter.SMEAR_SAMPLES, "bat sweep recorded at contact")
	state["kind"] = "swinging_strike"
	state["outcome"] = ""
	state["playback"] = -1.0
	batter.update(state)
	state["playback"] = 0.0
	batter.update(state)
	check(batter._smear.is_empty(), "no contact sweep on a whiff")
	# A take relaxes forward to the stance within TAKE_SECONDS.
	state = {"elapsed": 1.0 + flight + 0.1, "preparation": 1.0, "flight": flight, "playback": -1.0, "kind": "called_strike",
		"outcome": "", "input_time": flight, "feedback": 0.0, "idle": 6.0, "windup": 1.0}
	var idle := 6.0
	var frames := 0
	batter.update(state)
	check(not batter._transition.is_empty(), "a take blends forward")
	while not batter._transition.is_empty() and frames < 120:
		idle += 1.0 / 60.0
		state["idle"] = idle
		batter.update(state)
		frames += 1
	check(frames <= ceili(DirectBatter.TAKE_SECONDS * 60.0) + 1 and batter._shown <= DirectBatter.IDLE_END + 0.001,
		"take settles in the stance (%d frames)" % frames)
	# A swing still in its finish when the next pitch is called eases into the stance within RETURN_SECONDS.
	state = {"elapsed": 1.0 + flight, "preparation": 1.0, "flight": flight, "playback": 0.25, "kind": "ball_in_play",
		"outcome": "out", "input_time": flight, "feedback": 0.25, "idle": idle, "contact": Vector2(360, 900), "windup": 1.0}
	batter.update(state)
	state = {"elapsed": -1.0, "idle": idle}
	frames = 0
	batter.update(state)
	check(not batter._transition.is_empty(), "a swing returns by a forward blend")
	while not batter._transition.is_empty() and frames < 120:
		idle += 1.0 / 60.0
		state["idle"] = idle
		batter.update(state)
		frames += 1
	check(frames <= ceili(DirectBatter.RETURN_SECONDS * 60.0) + 1 and batter._shown <= DirectBatter.IDLE_END + 0.001,
		"return settles in the stance (%d frames)" % frames)
	batter.free()
	await process_frame
