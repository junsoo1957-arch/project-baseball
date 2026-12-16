extends SceneTree

const Field = preload("res://scripts/ui/batting_field.gd")
const Practice = preload("res://scripts/domain/batting_practice.gd")
const PitchView = preload("res://scripts/ui/pitch_view.gd")
const KIT = {"main": Color("#244770"), "accent": Color("#e4b85c")}
const CLOCK_STEP := 0.0001
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var field := Field.new()
	field.live_framing = true
	field.size = Vector2(360, 640)
	root.add_child(field)
	field.dress(KIT, KIT)
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
	var fixtures := {"fastball": [140, .5666667], "curveball": [124, .66],
		"slider": [132, .6133333], "changeup": [121, .6775]}
	for player in ["test-rook", "signature-frost-ace"]:
		field.set_pitcher(player, KIT)
		for type in fixtures:
			_check_pitch(field, settings, type, fixtures[type])
		_check_delivery(field.pitcher())
		_check_recovery(field.pitcher())
	_check_break_profiles()
	print("PB-PITCH-005 failures=%d" % _failures)
	quit(int(_failures > 0))


func _check_pitch(field: Field, settings: Dictionary, type: String, fixture: Array) -> void:
	var game := Practice.new()
	_check(game.begin(settings, {"batter_skills": {"contact": 75, "power": 78, "discipline": 57},
		"pitcher_skills": {"velocity": 60, "control": 60, "stamina": 60}, "seed": 7, "pitch_type": type})
		and game.next_pitch(), type + " fixture loaded")
	var flight := float(game.pitch["flight"])
	_check(int(game.pitch["speed_kmh"]) == fixture[0] and absf(flight - fixture[1]) < .000001,
		type + " Build 31 speed and duration")
	var prep := game.preparation()
	var pitcher := field.pitcher()
	field.begin_pitch(false)
	field.render(game, prep - CLOCK_STEP, 0.0, -1.0)
	var in_hand := pitcher.held_ball_point()
	var socket := pitcher.release_point()
	var start_radius := pitcher.release_radius()
	_check(pitcher.ball_in_hand() and in_hand.distance_to(socket) < .15, type + " painted release socket")
	game.advance(prep)
	field.render(game, prep, 0.0, -1.0)
	_check(not pitcher.ball_drawn() and field.project_ball(0.0, Vector2.ZERO) == socket, type + " release handoff")
	_check(is_equal_approx(field._pitch_radius(0), start_radius), type + " release radius")

	var plate := _point(field, game, flight)
	var before := (plate - _point(field, game, flight - CLOCK_STEP)) / CLOCK_STEP
	var after := (_point(field, game, flight + CLOCK_STEP) - plate) / CLOCK_STEP
	_check(before.distance_to(after) < 2.5, type + " velocity continuous at plate")
	var catch_time := field.catch_seconds()
	var destination := _point(field, game, catch_time)
	for fps: float in [30.0, 60.0, 120.0]:
		for frame in range(1, floori(flight * fps) + 1):
			var time := float(frame) / fps
			var current := _point(field, game, time)
			var previous := _point(field, game, time - 1.0 / fps)
			_check(current.y > previous.y and current.distance_to(previous) * fps < 710.0,
				"%s %d fps continuous flight" % [type, fps])
			_check(field._pitch_radius(time / flight) > field._pitch_radius((time - 1.0 / fps) / flight),
				"%s %d fps perspective growth" % [type, fps])
	field._catcher._process(.15)
	field.render(game, prep + flight, 0.0, -1.0)
	_check(destination.is_equal_approx(_point(field, game, catch_time))
		and destination.distance_to(plate) > 1.0, type + " stable mitt destination")
	field.render(game, prep + catch_time, 0.0, -1.0)
	field._catcher._process(0.0)
	_check(destination.distance_to(field._catcher.mitt()) < .01, type + " ball ends in receiving glove")
	game.advance(prep + catch_time + .001)
	_check(str(game.last.get("kind")) == "called_strike", type + " Build 31 taken pitch result")
	print("%s %s %d km/h %.4f s · handoff %.3f px · plate speed delta %.2f px/s" %
		[pitcher.player_id, type, fixture[0], flight, in_hand.distance_to(socket), before.distance_to(after)])


func _check_recovery(pitcher: Field.MeshPitcher) -> void:
	var previous := pitcher.follow_time(0.0)
	for frame in range(1, 600):
		var time := pitcher.follow_time(float(frame) / 240.0)
		_check(time >= previous and time - previous < .06, "follow-through and hold advance without a jump")
		previous = time
	_check(previous == pitcher.motion_length(), "returns to the final set")


func _check_delivery(pitcher: Field.MeshPitcher) -> void:
	if pitcher is Field.V2Pitcher:
		_check_frame_delivery(pitcher)
		return
	var driver := pitcher.driver
	var release := pitcher.release_time()
	var plant := driver.event("plant")
	var lift := driver.state_at(driver.event("lift"))
	var landed := driver.state_at(plant)
	var thrown := driver.state_at(release)
	_check(Vector2(lift["foot_l"]).y < Vector2(landed["foot_l"]).y - 100.0, "leg lifts before stride")
	_check(Vector2(thrown["pelvis"]).x > Vector2(lift["pelvis"]).x + 12.0, "weight shifts off the pivot")
	var front_foot: Vector2 = driver.pose_at(plant)["bones"]["foot_l"].origin
	var last := driver.state_at(plant - .09)
	var last_hand := driver.hand_at(plant - .09)
	var peaks := [0.0, 0.0, 0.0]
	var peak_times := [0.0, 0.0, 0.0]
	for frame in range(1, roundi((release - plant + .15) * 240.0)):
		var time := plant - .09 + float(frame) / 240.0
		var state := driver.state_at(time)
		var hand := driver.hand_at(time)
		var steps := [absf(state["hips"] - last["hips"]), absf(state["turn"] - last["turn"]),
			hand.distance_to(last_hand)]
		for index in steps.size():
			if steps[index] > peaks[index]:
				peaks[index] = steps[index]
				peak_times[index] = time
		if time >= plant:
			var foot: Vector2 = driver.pose_at(time)["bones"]["foot_l"].origin
			_check(foot.distance_to(front_foot) < .5, "front ankle stays planted through release")
		last = state
		last_hand = hand
	print("%s rotation peaks: hips %.4f s · shoulders %.4f s · hand %.4f s"
		% [pitcher.player_id, peak_times[0], peak_times[1], peak_times[2]])
	_check(peak_times[0] < peak_times[1] and peak_times[1] <= peak_times[2],
		"hips lead the shoulders and throwing hand")


## PB-VISUAL-002: the common pitcher's prerendered delivery (motion-captured): the front foot lifts before the stride
## and stays planted from the plant through the release, and the throwing hand is fastest at the release.
func _check_frame_delivery(pitcher: Field.V2Pitcher) -> void:
	var frames := pitcher.frames
	var events: Dictionary = Field.V2Frames.data()["pitcher"]["events"]
	var plant := float(events["plant"])
	var release := pitcher.release_time()
	var lifted: Vector2 = frames.anchor_at(lerpf(float(events["hand_break"]), plant, 0.4), "ankle_l")
	var landed: Vector2 = frames.anchor_at(plant, "ankle_l")
	var standing: float = frames.anchor(0, "feet").y - frames.anchor(0, "head").y
	_check(lifted.y < landed.y - standing * 0.15, "leg lifts before stride")
	for frame in range(0, roundi((release - plant) * 240.0) + 1):
		var foot: Vector2 = frames.anchor_at(plant + float(frame) / 240.0, "ankle_l")
		_check(foot.distance_to(landed) < standing * 0.04, "front ankle stays planted through release")
	var fastest := 0.0
	var fastest_at := 0.0
	for frame in range(1, 240):
		var time := release - 0.5 + float(frame) / 240.0
		var step: float = frames.anchor_at(time, "hand_r").distance_to(frames.anchor_at(time - 1.0 / 240.0, "hand_r"))
		if step > fastest:
			fastest = step
			fastest_at = time
	print("%s common pitcher: hand fastest at %.4f s (release %.4f s)" % [pitcher.player_id, fastest_at, release])
	_check(absf(fastest_at - release) < 0.09, "the throwing hand is fastest at the release")


func _check_break_profiles() -> void:
	var release := Vector2(145, 210)
	var plate := Vector2(202, 389)
	var straight := PitchView.plate_tangent(release, plate, "fastball")
	var curve := PitchView.plate_tangent(release, plate, "curveball")
	var slider := PitchView.plate_tangent(release, plate, "slider")
	var change := PitchView.plate_tangent(release, plate, "changeup")
	_check(curve.y > change.y and change.y > slider.y and slider.y > straight.y, "curveball shows the most late drop")
	_check(slider.x > curve.x and curve.x > straight.x and straight.x > change.x, "slider sweeps and changeup fades")


func _point(field: Field, game: Practice, time: float) -> Vector2:
	return field.project_ball(time, game.sample(time)["offset"])


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr(message)
		_failures += 1
