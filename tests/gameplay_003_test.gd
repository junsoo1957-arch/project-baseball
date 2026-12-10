extends SceneTree

const PitchView := preload("res://scripts/ui/pitch_view.gd")
const Trajectory := preload("res://scripts/ui/batted_trajectory.gd")
const Field := preload("res://scripts/ui/batting_field.gd")
const Practice := preload("res://scripts/domain/batting_practice.gd")
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_pitch_paths()
	_batted_paths()
	await _late_contact()
	print("PB-GAMEPLAY-003 trajectory tests, failures=%d" % _failures)
	quit(0 if _failures == 0 else 1)


func _pitch_paths() -> void:
	var halfway := {}
	for name in PitchView.BREAK_SHAPE:
		var release := Vector2(160, 95)
		for goal in [Vector2(80, 280), Vector2(260, 310)]:
			var span: Vector2 = goal - release
			var prior := release
			for index in range(1, 121):
				var point := PitchView.incoming(release, goal, float(index) / 120.0, name)
				var step := point - prior
				_check(step.x * span.x > 0.0 and step.y * span.y > 0.0, "%s direction reversals" % name)
				prior = point
			_check(prior.is_equal_approx(goal) and PitchView.incoming(release, goal, 0.0, name) == release,
				"Release and plate endpoints")
		halfway[PitchView.incoming(release, Vector2(250, 300), .5, name)] = true
	_check(halfway.size() == 4, "Each pitch should have a distinct mid-flight pose")


func _batted_paths() -> void:
	var origin := Vector2(160, 450)
	var landings := {}
	for name in ["ground", "line", "fly", "home_run"]:
		var path := Trajectory.profile(name)
		_check(Trajectory.sample(origin, 640, 0, path) == origin, "Ball should start at the contact")
		var touchdown := -1.0
		var bounced := false
		for index in roundi(float(path["seconds"]) * 240):
			var t := float(index) / 240.0
			var ball := Trajectory.motion(origin, 640, t, path)
			_check(Vector2(ball["ball"]).is_finite() and float(ball["height"]) >= 0.0, "Valid flight point")
			if ball["landed"]:
				if touchdown < 0.0:
					touchdown = t
				elif float(ball["height"]) > 0.001:
					bounced = true
		landings[name] = touchdown
		if name == "ground":
			_check(bounced, "Grounder should take a bounce before rolling")
	_check(0.0 < landings["ground"] and landings["ground"] < landings["line"] 		and landings["line"] < landings["fly"] and landings["home_run"] < 0.0, "Distinct touchdown ordering")


func _late_contact() -> void:
	var field := Field.new()
	field.size = Vector2(360, 640)
	field.live_framing = true
	root.add_child(field)
	await process_frame
	var game := Practice.new()
	var config := JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG)) as Dictionary
	game.begin(config, {"seed": 7, "pitch_type": "fastball",
		"batter_skills": {"contact": 100, "power": 60, "discipline": 60},
		"pitcher_skills": {"velocity": 60, "control": 60, "stamina": 60}})
	game._settings["contact_base"] = 1.0
	game.next_pitch()
	game.pitch["target"] = Vector2.ZERO
	field.begin_pitch(false)
	var flight := float(game.pitch["flight"])
	var time := game.preparation() + flight + .07
	game.advance(time)
	field.render(game, time, 0, -1)
	var before := field.project_ball(flight + .07, game.sample(flight + .07)["offset"])
	game.swing(time)
	var decided := game.last.duplicate(true)
	_check(decided.get("kind") in ["ball_in_play", "foul"], "Fixture should make late contact")
	var first := field.contact_position(decided) * field.size
	field.render(game, time, 0, 0)
	var after := field.contact_position(decided) * field.size
	_check(before.distance_to(first) < 0.01 and first.distance_to(after) < 0.01, "Late ball, spark and outgoing origin agree")
	_check(after.distance_to(field.batter().points()["sweet"]) < 0.5, "Live barrel matches late contact")
	_check(game.last == decided, "View should not modify the decided event")


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1
