extends Node
## Haptic feedback for batting results (PB-ANIM-003-R1 prototype; in the game since PB-INTEGRATION-007: Presentation
## owns one, configured from data/ui/haptic_feedback.json, and direct batting and practice play their contact on it).
## Plays a short vibration for a batting result that has already been decided: it only reads the result, so
## judgement, input timing and probabilities cannot depend on it, and it stores nothing.
##   - Durations per result come from the config (foul 15 ms, hit 25, perfect 40, home run 60, signature a short
##     pulse train, whiff none).
##   - The player setting (enabled) and a per-screen default (direct and practice on, auto play off) both gate it.
##   - The same event id plays once; pulses keep a quiet gap and a per-second cap, so a burst of events never
##     becomes a continuous buzz; one pulse never runs longer than max_pulse_ms.
##   - PB-GAMEPLAY-002-R1: `level` (off, weak, normal, strong) is the player's Vibration setting. A result's own
##     pattern is the normal level; its "levels" entry replaces it at weak and strong. Amplitude (0..1) only reaches
##     the motor on devices with amplitude control (Android 8+ with a capable motor); elsewhere the device default
##     strength plays, so the levels also differ in length and pulse count.
##   - Input.vibrate_handheld() only acts on Android and iOS (the Android export already asks for the VIBRATE
##     permission); elsewhere the call is skipped and the pulse is only logged, so unsupported devices run the
##     same code without errors.

signal pulsed(duration_ms: int, result: String)

var enabled := true
var context := "practice"
## PB-GAMEPLAY-002-R1: strength level (LEVELS); "off" plays nothing.
var level := "normal"
const LEVELS := ["off", "weak", "normal", "strong"]
## Every pulse started: {"at_ms", "ms", "result"} (newest last); kept short.
var history: Array = []
## Replaces the device call (tests): func(duration_ms: int, amplitude: float).
var backend: Callable
## Replaces the clock (tests): func() -> int milliseconds.
var clock: Callable

var _results: Dictionary = {}
var _policy: Dictionary = {}
var _queue: Array = []
var _last_event := ""
var _last_end_ms := -1000000
var _recent: Array = []


func configure(config: Dictionary) -> void:
	_results = config["results"]
	_policy = config["haptics"]
	enabled = bool(_policy.get("enabled_default", true))


## The screen this runs on: direct, practice or auto. Auto play starts with haptics off.
func set_context(screen: String) -> void:
	context = screen


func active() -> bool:
	return enabled and level != "off" and bool(_policy.get("contexts", {}).get(context, false))


## The pattern spec of a result at the current level: {pattern or haptic_ms, amplitude}.
func spec_for(result: String) -> Dictionary:
	var spec: Dictionary = _results.get(result, {})
	var own: Dictionary = spec.get("levels", {}).get(level, {})
	return own if not own.is_empty() else spec


## True where Input.vibrate_handheld() reaches a motor.
static func supported() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios")


## Plays the feedback for a decided result once per event id (e.g. one pitch). Returns the pulses queued.
func play(result: String, event_id: String = "") -> int:
	if not active() or not _results.has(result):
		return 0
	if event_id != "" and event_id == _last_event:
		return 0
	_last_event = event_id
	var spec := spec_for(result)
	var amplitude := float(spec.get("amplitude", -1.0))
	var now := _now()
	var steps: Array = spec.get("pattern", [])
	if steps.is_empty():
		steps = [int(spec.get("haptic_ms", 0))]
	var at := now
	var queued := 0
	for i in steps.size():
		var ms := int(steps[i])
		if i % 2 == 0 and ms > 0:
			_queue.append({"at_ms": at, "ms": mini(ms, int(_policy.get("max_pulse_ms", 120))), "result": result,
				"amplitude": amplitude})
			queued += 1
		at += ms
	_flush()
	return queued


## Drops anything not yet played (a new pitch, the screen closing).
func cancel() -> void:
	_queue.clear()


func _process(_delta: float) -> void:
	_flush()


func _flush() -> void:
	var now := _now()
	while not _queue.is_empty() and int(_queue[0]["at_ms"]) <= now:
		var pulse: Dictionary = _queue.pop_front()
		_recent = _recent.filter(func(at: int) -> bool: return now - at < 1000)
		if now < _last_end_ms + int(_policy.get("min_gap_ms", 40)):
			continue
		if _recent.size() >= int(_policy.get("max_pulses_per_second", 6)):
			continue
		_recent.append(now)
		_last_end_ms = now + int(pulse["ms"])
		history.append({"at_ms": now, "ms": pulse["ms"], "result": pulse["result"]})
		if history.size() > 32:
			history.pop_front()
		if backend.is_valid():
			backend.call(int(pulse["ms"]), float(pulse["amplitude"]))
		elif supported():
			Input.vibrate_handheld(int(pulse["ms"]), float(pulse["amplitude"]))
		pulsed.emit(int(pulse["ms"]), str(pulse["result"]))


func _now() -> int:
	return int(clock.call()) if clock.is_valid() else Time.get_ticks_msec()
