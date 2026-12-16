extends SceneTree

const Field := preload("res://scripts/ui/batting_field.gd")
const Effect := preload("res://scripts/ui/batting_effect.gd")
const Practice := preload("res://scripts/domain/batting_practice.gd")
const Trajectory := preload("res://scripts/ui/batted_trajectory.gd")
const KIT := {"main": Color("#244770"), "accent": Color("#e4b85c")}
var _failures := 0
var _clock := 1000000


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_camera()
	_cues()
	await _field()
	await _practice_loop()
	print("PB-GAMEPLAY-004, failures=%d" % _failures)
	quit(int(_failures != 0))


func _camera() -> void:
	var view := Vector2(360, 640)
	for key in ["ground", "line", "fly", "home_run"]:
		var path := Trajectory.profile(key)
		_check(Field.track_ball(view, 0.0, path) == Vector2.ZERO, key + " stable contact")
		_check(Field.track_ball(view, 1.20, path) == Vector2.ZERO, key + " returned before the next pitch")
		var mid := Field.track_ball(view, .34, path)
		_check(mid.x * float(path["direction"]) < 0.0, key + " camera follows the hit's bearing")
		var last := Vector2.ZERO
		for tick in 145:
			var frame := Field.track_ball(view, float(tick) / 120.0, path)
			_check(frame.distance_to(last) < view.y * .025, key + " smooth follow and return")
			last = frame


func _cues() -> void:
	_check(Effect.contact_cue({"kind": "ball_in_play", "timing": "early", "outcome": "single"}) == "hit", "normal hit sound")
	_check(Effect.contact_cue({"kind": "ball_in_play", "timing": "perfect", "outcome": "single"}) == "perfect", "perfect hit sound")
	_check(Effect.contact_cue({"kind": "ball_in_play", "timing": "perfect", "outcome": "home_run"}) == "home_run", "home run sound")
	_check(Effect.contact_cue({"kind": "foul", "timing": "perfect", "outcome": ""}) == "good", "foul never uses home run sound")


func _field() -> void:
	var field := Field.new()
	field.live_framing = true
	field.size = Vector2(360, 640)
	root.add_child(field)
	await process_frame
	_helmet_switch(field.batter())
	var config := JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG)) as Dictionary
	var game := Practice.new()
	game.begin(config, {"batter_skills": {"contact": 100, "power": 60, "discipline": 60},
		"pitcher_skills": {"velocity": 60, "control": 60, "stamina": 60}, "seed": 7, "pitch_type": "fastball"})
	game._settings["contact_base"] = 1.0
	for player in ["test-rook", "signature-frost-ace", "signature-thunder-volt", "signature-dark-raven"]:
		field.set_pitcher(player, KIT)
		game.next_pitch()
		field.begin_pitch(false)
		var prep := game.preparation()
		game.advance(prep - .0001)
		field.render(game, prep - .0001, 0.0, -1.0)
		var hand := field.pitcher().held_ball_point()
		_check(hand.is_finite() and field.ball_in_hand(), player + " still holds the ball before release")
		game.advance(prep)
		field.render(game, prep, 0.0, -1.0)
		var ball := field.project_ball(0.0, Vector2.ZERO)
		_check(not field.pitcher().ball_drawn() and not field.ball_in_hand(), player + " release switches to the flight ball exactly once")
		_check(hand.distance_to(ball) < 1.0, player + " release from the painted hand")
		game.advance(prep + float(game.pitch["flight"]) + game.windows()[2] + 0.1)

	# A tilted plate contact keeps one anchor and transfers smoothly to the next pitch.
	var hit := Practice.new()
	hit.begin(config, {"batter_skills": {"contact": 100, "power": 60, "discipline": 60},
		"pitcher_skills": {"velocity": 60, "control": 60, "stamina": 60}, "seed": 7, "pitch_type": "fastball"})
	hit._settings["contact_base"] = 1.0
	hit.next_pitch()
	hit.pitch["target"] = Vector2(.24, -.19)
	field.begin_pitch(false)
	var now := hit.preparation() + float(hit.pitch["flight"])
	hit.advance(now)
	field.render(hit, now, 0.0, -1.0)
	var incoming := field.project_ball(float(hit.pitch["flight"]), hit.pitch["target"])
	hit.swing(now)
	var decided := hit.last.duplicate(true)
	_check(decided["kind"] == "ball_in_play", "the fixed fixture commits a fair hit")
	field.render(hit, now, 0.0, 0.0)
	var origin := field.contact_position(hit.last)
	_check(field.screen_contact(origin).distance_to(incoming) < .01, "visible impact equals final incoming ball centre")
	field.render(hit, now + .33, .33, .33)
	var camera := field._camera
	_check(camera != Transform2D.IDENTITY and decided == hit.last, "camera follows without touching the verdict")
	var next := Practice.new()
	next.begin(config, {"batter_skills": {"contact": 100, "power": 60, "discipline": 60},
		"pitcher_skills": {"velocity": 60, "control": 60, "stamina": 60}, "seed": 8, "pitch_type": "fastball"})
	_check(next.next_pitch(), "a completed appearance starts a fresh practice pitch")
	field.begin_pitch(true)
	field.render(next, 0.0, 0.0, -1.0)
	_check(field._camera.is_equal_approx(camera), "manual Next preserves the last visible frame")
	field.render(next, .20, 0.0, -1.0)
	_check(field._camera.is_equal_approx(Transform2D.IDENTITY), "new pitch has returned to the plate view")
	field.free()


func _helmet_switch(batter: Node2D) -> void:
	if batter is Field.V2Batter:
		_frames_head_path(batter)
		return
	var layer = batter._review_art
	if layer == null:
		_check(false, "The ordinary batter uses the R3 art in the common field")
		return
	var last := Vector2.INF
	var last_key := ""
	var peak := 0.0
	var cuts := 0
	for tick in 301:
		batter._show(float(tick) / 120.0)
		var key: String = layer._active_key
		var pose: Polygon2D = layer._nodes[key]
		var source: Array = layer._poses[key]["helmet_top"]
		var vertex := pose.uv.find(Vector2(source[0], source[1]))
		var point := pose.transform * pose.polygon[vertex]
		if last.is_finite() and last_key != key:
			cuts += 1
			peak = maxf(peak, last.distance_to(point))
		last = point
		last_key = key
	print("R3 helmet at %d cel boundaries: maximum adjacent movement %.3f field px at 120 Hz" % [cuts, peak])
	_check(cuts == 6 and peak < 7.0, "The helmet follows a continuous path across the six pose cuts")


## PB-VISUAL-002: the ordinary batter is the common player's frames; the drawn helmet (the frame's head anchor)
## follows a continuous path through the swing at 120 Hz (no jump between frames).
func _frames_head_path(batter: Field.V2Batter) -> void:
	var last := Vector2.INF
	var peak := 0.0
	for tick in 301:
		batter._show(float(tick) / 120.0)
		var point: Vector2 = batter._origin + batter.frames.anchor(batter.frame_index(), "head") * batter._scale
		if last.is_finite():
			peak = maxf(peak, last.distance_to(point))
		last = point
	print("Common batter helmet: maximum adjacent movement %.3f field px at 120 Hz" % peak)
	_check(peak < 7.0, "The helmet follows a continuous path through the swing frames")


func _practice_loop() -> void:
	var screen := preload("res://scenes/batting/batting_screen.tscn").instantiate()
	root.add_child(screen)
	await process_frame
	screen.clock = func() -> int: return _clock
	screen._config = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
	screen._request = {"batter_skills": {"contact": 100, "power": 60, "discipline": 60},
		"pitcher_skills": {"velocity": 60, "control": 60, "stamina": 60}, "seed": 7, "pitch_type": "fastball"}
	_check(screen._new_appearance(), "open the real practice scene")
	screen._next()
	screen.set_process(false)
	for index in 3:
		var game: Practice = screen._game
		var field: Field = screen.get_node("%Field")
		game._settings["contact_base"] = 1.0
		game._settings["foul_base"] = 0.0
		game.pitch["target"] = Vector2.ZERO
		_clock = screen._pitch_start + roundi(1000000.0 * (game.preparation() + float(game.pitch["flight"])))
		screen._swing()
		var expected: Dictionary = screen._game.last.duplicate(true)
		_check(expected["kind"] == "ball_in_play" and field._camera == Transform2D.IDENTITY, "practice contact at the shared anchor")
		_clock += 330000
		screen._process(0.0)
		_check(field._camera != Transform2D.IDENTITY and expected == screen._game.last, "practice camera follows the same hit")
		_clock += 950000
		screen._process(0.0)
		_check(screen._game != game and screen._game.last.is_empty(), "continuous practice starts the next appearance")
		_check(field._camera.is_equal_approx(Transform2D.IDENTITY), "continuous practice returns to the plate")
	screen.free()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
