extends SceneTree
## PB-ANIM-003-R1 haptics (prototype only): durations per result, settings and screen gates, no repeats or buzz,
## safe without a motor, and one pulse on the stage's contact frame.

const Haptics := preload("res://prototypes/anim_003/haptic_feedback.gd")
const Stage := preload("res://prototypes/anim_003/poc_stage.tscn")
const FEEDBACK := "res://prototypes/anim_003/impact_feedback.json"
var failures := 0
var calls: Array = []
var now_ms := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr(message)
		failures += 1


func make(context := "direct") -> Haptics:
	var h := Haptics.new()
	h.configure(JSON.parse_string(FileAccess.get_file_as_string(FEEDBACK)))
	h.set_context(context)
	h.backend = func(ms: int, _amplitude: float) -> void: calls.append([now_ms, ms])
	h.clock = func() -> int: return now_ms
	root.add_child(h)
	return h


func advance(h: Haptics, ms: int) -> void:
	for i in ms:
		now_ms += 1
		h._flush()


func run() -> void:
	var h := make()
	var expected := {"foul": 15, "hit": 25, "perfect": 40, "homerun": 60}
	for id in expected:
		calls.clear()
		now_ms += 2000
		h.play(id, id)
		check(calls.size() == 1 and calls[0][1] == expected[id], "%s pulse %s" % [id, str(calls)])
	calls.clear()
	now_ms += 2000
	check(h.play("whiff", "w") == 0 and calls.is_empty(), "whiff is silent")

	# Signature: a short train of three pulses with quiet gaps.
	calls.clear()
	now_ms += 2000
	var start := now_ms
	h.play("signature", "sig")
	advance(h, 400)
	check(calls.size() == 3, "signature train %s" % str(calls))
	if calls.size() == 3:
		check(calls[0][0] == start and calls[1][0] - calls[0][0] == 75 and calls[2][0] - calls[1][0] == 75,
			"signature timing %s" % str(calls))

	# The same event never plays twice; events crowding together keep gaps and a per-second cap.
	calls.clear()
	now_ms += 2000
	h.play("hit", "pitch-7")
	h.play("hit", "pitch-7")
	check(calls.size() == 1, "same event once")
	calls.clear()
	now_ms += 2000
	for i in 40:
		h.play("perfect", "burst-%d" % i)
		advance(h, 25)
	check(calls.size() <= 6, "at most 6 pulses a second, got %d" % calls.size())
	for i in range(1, calls.size()):
		check(calls[i][0] - calls[i - 1][0] >= calls[i - 1][1] + 40, "quiet gap %s" % str(calls))
	h.history.clear()

	# Settings and screens: off when the player turns it off; auto play off by default; direct and practice on.
	calls.clear()
	now_ms += 2000
	h.enabled = false
	check(h.play("homerun", "off") == 0 and calls.is_empty(), "setting off")
	h.enabled = true
	var auto := make("auto")
	now_ms += 2000
	check(auto.play("homerun", "auto") == 0 and calls.is_empty(), "auto play off by default")
	for screen in ["direct", "practice"]:
		h.set_context(screen)
		check(h.active(), "%s on" % screen)
	# A long pulse is capped.
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FEEDBACK))
	config["results"]["homerun"]["haptic_ms"] = 900
	var capped := make()
	capped.configure(config)
	capped.set_context("direct")
	calls.clear()
	now_ms += 2000
	capped.play("homerun", "long")
	check(calls.size() == 1 and calls[0][1] == 120, "pulse capped %s" % str(calls))

	# No motor (desktop, unsupported device): no backend, the device call is skipped, nothing fails.
	var bare := Haptics.new()
	bare.configure(JSON.parse_string(FileAccess.get_file_as_string(FEEDBACK)))
	root.add_child(bare)
	check(bare.play("perfect", "bare") == 1 and bare.history.size() == 1, "logged without a motor")
	check(Haptics.supported() == (OS.has_feature("android") or OS.has_feature("ios")), "support check")

	# The haptic code reads results only: it never loads game rules, input or save scripts (PB-INTEGRATION-007: the
	# module now lives in the game; it still loads nothing).
	var source := FileAccess.get_file_as_string("res://scripts/ui/haptic_feedback.gd")
	check(not source.contains("res://"), "no script dependency")

	# Stage: one pulse on the first frame that reaches contact, even across a skipped frame; none for a whiff.
	var stage := Stage.instantiate()
	stage.fixed_time = 0.0
	root.add_child(stage)
	await process_frame
	var pulses: Array = []
	stage.haptics.backend = func(ms: int, _amplitude: float) -> void: pulses.append([stage._clock, ms])
	var contact: float = stage.driver.event("contact")
	for result in ["perfect", "whiff", "homerun"]:
		stage.result = result
		stage._prev_clock = -1.0
		stage.haptics._last_event = ""
		stage.haptics._last_end_ms = -1000000
		stage.haptics._recent.clear()
		pulses.clear()
		var t := 0.9
		while t < 1.5:
			stage.fixed_time = t
			stage._process(0.0)
			t += 1.0 / 60.0
		var want := 0 if result == "whiff" else 1
		check(pulses.size() == want, "%s stage pulses %s" % [result, str(pulses)])
		if want == 1 and pulses.size() == 1:
			check(pulses[0][0] >= contact and pulses[0][0] < contact + 1.0 / 60.0, "pulse on the contact frame")
			check(pulses[0][1] == {"perfect": 40, "homerun": 60}[result], "stage duration")
		check(is_equal_approx(stage.hit_stop(), float(stage.feedback["results"][result]["hit_stop"])), "hit stop per result")
	# A long frame that jumps over contact still pulses once; seeking back and replaying the same swing does not.
	stage.result = "hit"
	stage._prev_clock = -1.0
	stage.haptics._last_event = ""
	stage.haptics._last_end_ms = -1000000
	stage.haptics._recent.clear()
	pulses.clear()
	for when in [1.0, 1.4, 1.0, 1.4]:
		stage.fixed_time = when
		stage._process(0.0)
	check(pulses.size() == 1 and is_equal_approx(pulses[0][0], 1.4), "skipped frame pulses once %s" % str(pulses))
	print("ANIM-003 haptics failures: ", failures)
	quit(int(failures > 0))
