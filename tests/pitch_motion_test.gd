extends SceneTree
## PB-ANIM-001: the pitcher's delivery, lead-in windup and ball release stay on the judge's clock.
## PB-INTEGRATION-007: the direct batting pitcher is the 2.5D pitcher (MeshPitcher); its grip hand draws the ball until
## the release and the field's flight starts there at the same size, so exactly one ball shows. The 3D lab timeline
## keys (motion lab) are still checked.

const Practice = preload("res://scripts/domain/batting_practice.gd")
const Field = preload("res://scripts/ui/batting_field.gd")
const Timeline = preload("res://scripts/lab/motion_timeline.gd")
const Broadcast = preload("res://scripts/ui/match/broadcast_field.gd")
const Library = preload("res://scripts/ui/characters/rig_library.gd")
const Cast = preload("res://scripts/ui/characters/mesh/mesh_cast.gd")
const STEP := 1.0 / 60.0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr(message)
		_failures += 1


func _run() -> void:
	_test_keys()
	var cast_errors := Cast.validate(Cast.data())
	_check(cast_errors.is_empty(), "mesh cast manifest: %s" % [cast_errors])
	_check(Cast.pitcher_motion("signature-frost-ace").ends_with("signatures/high_kick.json"), "signature pitcher motion")
	_check(Cast.pitcher_motion("test-rook") == Cast.data()["pitcher"]["motion"], "common pitcher motion")
	_check(Cast.pitcher_look("test-rook") == Cast.pitcher_look("test-rook"), "stable pitcher look")
	var field := Field.new()
	field.live_framing = true
	field.size = Vector2(720, 900)
	root.add_child(field)
	await process_frame
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
	var kit := {"main": Color("#1d4f91"), "accent": Color.WHITE, "pants": Color("#d8d8d8")}
	field.dress(kit, kit)
	for swing_after in [-1.0, .02]:
		_test_cycle(field, config, swing_after)
	field.queue_free()
	await process_frame
	await _test_broadcast()
	if _failures == 0:
		print("PB-ANIM-001 pitch delivery, lead-in and release sync passed.")
	quit(1 if _failures else 0)


func _test_keys() -> void:
	var keys := Timeline.PITCH
	for index in keys.size():
		_check(keys[index].size() == keys[0].size(), "every pitch key has a hip yaw")
		if index > 0:
			_check(float(keys[index][0]) > float(keys[index - 1][0]), "pitch keys are ordered")
	_check(_same(Timeline.pose_at(keys, 0), Timeline.pose_at(keys, Timeline.SET_RETURN)), "back in the set")
	_check(Timeline.pose_at(keys, 0) == Timeline.pose_at(keys, Timeline.DURATION), "pitcher recovers")
	var peak: Array = Timeline.pose_at(keys, .38)
	_check(Vector3(peak[3]).y >= .45, "balanced leg lift")
	var plant: Array = Timeline.pose_at(keys, .74)
	_check(Vector3(plant[3]).z >= .7 and is_zero_approx(Vector3(plant[3]).y), "long stride lands")
	_check(float(plant[7]) - float(plant[1]) >= .5, "hips open ahead of the shoulders")
	var release: Array = Timeline.pose_at(keys, Timeline.RELEASE)
	_check(Vector3(release[6]).z > Vector3(release[0]).z + .3, "release in front of the body")
	_check(float(release[2]) > .3, "trunk flexes forward at release")
	var finish: Array = Timeline.pose_at(keys, 1.22)
	_check(Vector3(finish[4]).z > .4, "rear leg comes through")


func _same(a: Array, b: Array) -> bool:
	for index in a.size():
		if not (a[index] is Vector3 and Vector3(a[index]).is_equal_approx(b[index]) or a[index] is float and is_equal_approx(a[index], b[index])):
			return false
	return true


## Two pitches in a row at 60 fps: the follow-through, the lead-in during feedback and the next delivery.
func _test_cycle(field: Field, config: Dictionary, swing_after: float) -> void:
	var game := Practice.new()
	var request := {"seed": 41, "pitch_type": "fastball", "batter_skills": {"contact": 50, "power": 50, "discipline": 50},
		"pitcher_skills": {"velocity": 50, "control": 50, "stamina": 50}, "card_id": "card-1",
		"match_state": {"outs": 0, "bases": ["", "", ""]}, "tactic": "contact"}
	_check(game.begin(config, request) and game.next_pitch(), "pitch configured")
	var prep := game.preparation()
	var pitcher: Field.MeshPitcher = field.pitcher()
	field.begin_pitch(false)
	var previous := -1.0
	var lead_seen := false
	var resolved_at := -1.0
	var caught := false
	var elapsed := 0.0
	while true:
		game.advance(elapsed)
		if swing_after >= 0 and game.last.is_empty() and elapsed >= prep + swing_after:
			game.swing(elapsed)
		if resolved_at < 0 and not game.last.is_empty():
			resolved_at = elapsed
		var feedback := elapsed - resolved_at if resolved_at >= 0 else 0.0
		field.next_pitch_in = maxf(0.0, 1.25 - feedback) if resolved_at >= 0 else -1.0
		field.render(game, elapsed, feedback, -1.0)
		var clock: float = field._pitch_clock
		# The common pitcher (PB-VISUAL-002) walks back to the set faster than real time: one frame covers more clip.
		var frame_span := STEP * (float(Field.V2Frames.data()["pitcher"]["recovery"]["speed"])
			if pitcher is Field.V2Pitcher else 1.0)
		_check(previous < 0 or clock >= previous - .0001 or previous >= pitcher.set_return_time() - frame_span,
			"pitch clock runs forward")
		_check(clock <= pitcher.release_time() or elapsed >= prep - .0001, "no release before the judge")
		_one_ball(field, game, elapsed)
		if resolved_at >= 0 and field.next_pitch_in <= Field.LEAD_IN and clock < pitcher.release_time():
			lead_seen = lead_seen or clock > 0
		previous = clock
		if swing_after < 0 and not caught and elapsed - prep >= field.catch_seconds() - .0001:
			caught = true
			field._catcher._process(0.0)
			field.render(game, elapsed, feedback, -1.0)
			var time := elapsed - prep
			var ball := field.project_ball(time, game.sample(time)["offset"])
			_check(ball.distance_to(field._catcher.mitt()) < 3.0, "taken pitch ends in the catcher's mitt")
			_check(field._catcher.mitt().y < field.size.y, "mitt inside the frame at the catch")
		if resolved_at >= 0 and feedback >= 1.25:
			break
		elapsed += STEP
	_check(lead_seen, "next windup starts during feedback")
	_check(caught or swing_after >= 0, "catch frame reached")
	var last_clock: float = field._pitch_clock
	_check(game.next_pitch() or game.phase == Practice.Phase.COMPLETE, "second pitch")
	if game.phase == Practice.Phase.COMPLETE:
		return
	field.begin_pitch(true)
	field.render(game, 0.0, 0.0, -1.0)
	_check(absf(float(field._pitch_clock) - last_clock) < .03, "lead-in carries into the pitch")
	elapsed = 0.0
	while elapsed < prep:
		game.advance(elapsed)
		field.render(game, elapsed, 0.0, -1.0)
		if field._pitch_clock >= pitcher.hand_break_time():
			_check(field.ball_in_hand(), "ball drawn in the hand after the hand break")
			_check(_drawn_ball(pitcher).is_finite(), "the grip hand draws the ball")
		_check(pitcher.release_point().is_finite(), "finite hand")
		_one_ball(field, game, elapsed)
		elapsed += STEP
	# Just before the release the drawn ball is where the flight will start (no jump at the hand-off).
	var before := prep - 1.0 / 240.0
	game.advance(before)
	field.render(game, before, 0.0, -1.0)
	var held: Vector2 = _drawn_ball(pitcher)
	_check(held.distance_to(field._release()) < field.size.y * .012, "ball in the hand meets the release point (%.1f px)"
		% held.distance_to(field._release()))
	# The release frame: the hand holds the ball exactly where the drawn flight begins.
	game.advance(prep)
	field.render(game, prep, 0.0, -1.0)
	_check(is_equal_approx(float(field._pitch_clock), pitcher.release_time()), "release clip on the judge's release")
	var hand: Vector2 = pitcher.release_point() if pitcher is Field.V2Pitcher \
		else pitcher.rig.transform * pitcher.driver.release_point()
	_check(hand.distance_to(field._release()) < .5, "hand at the flight's first point")
	_check(field.project_ball(0.0, Vector2.ZERO).distance_to(field._release()) < .5, "flight starts at the release")
	_check(not field.ball_in_hand(), "ball leaves the hand at release")
	_check(not _drawn_ball(pitcher).is_finite(), "the open hand draws no ball after the release")
	var radius := pitcher.release_radius()
	_check(radius > field.size.y * .003 and radius < field.size.y * .012, "release ball size like the old flight start")


## Exactly one ball: the pitcher's hand draws it only before the release, the field's flight only from the release.
func _one_ball(field: Field, game: Practice, elapsed: float) -> void:
	var pitcher: Field.MeshPitcher = field.pitcher()
	var in_hand := _drawn_ball(pitcher).is_finite()
	var flying := game.phase == Practice.Phase.FLIGHT
	_check(not (in_hand and flying), "never a ball in the hand and one in flight (%.3f s)" % elapsed)
	_check(in_hand == pitcher.ball_drawn(), "the rig draws the ball exactly while the pitcher holds it")
	_check(not field.ball_in_hand() or in_hand, "a ball in the throwing hand is drawn")


## Auto match: plays every CYCLE seconds with a ROUTINE-second replay, as the play screen's timer does at 1x.
func _test_broadcast() -> void:
	const CYCLE := .7
	const ROUTINE := .574
	var stage: Broadcast = Broadcast.new()
	stage.stadium_view = true
	stage.immersive = true
	root.add_child(stage)
	stage.size = Vector2(696, 820)
	await process_frame
	var clock := [0.0]
	var next_at := [-1.0]
	stage.next_play_in = func() -> float: return next_at[0] - clock[0]
	var pitcher: Node2D = stage._actors["P"]
	var release := Library.event_time("front/pitch", "release")
	var empty := PackedStringArray(["", "", ""])
	stage.show_snapshot("anim", 0, empty, {})
	next_at[0] = 0.0
	var length := Library.clip_length("front/pitch")
	var play := 0
	var previous := -1.0
	var carried := 0
	var released := 0
	for frame in 150:
		if clock[0] >= next_at[0] - .0001:
			play += 1
			var outcome := "strikeout" if play % 2 == 0 else "out"
			stage.show_snapshot("anim", play, empty, {}, {"outcome": outcome, "half": 0, "batter_id": "b%d" % play,
				"bases_before": empty, "bases_after": empty, "scorers": PackedStringArray()}, ROUTINE)
			next_at[0] = clock[0] + CYCLE
			carried += int(play > 1 and stage._lead_from > 0.0)
			previous = stage._pitch_clip
		var was_before := stage.is_replaying() and stage._progress() < Broadcast.RELEASE
		clock[0] += 1.0 / 30.0
		stage._process(1.0 / 30.0)
		var clip: float = stage._pitch_clip
		if previous >= 0.0 and clip >= 0.0 and not (previous >= length - .1 and clip < .05):
			_check(clip >= previous - .0001, "broadcast pitch clip runs forward (%.3f -> %.3f)" % [previous, clip])
			_check(clip - previous < .45, "broadcast pitch clip has no jump (%.3f -> %.3f)" % [previous, clip])
		if was_before and stage._progress() >= Broadcast.RELEASE:
			released += 1
			var after_release := clip - release
			_check(after_release >= 0.0 and after_release < .25, "first frame after the release share is the release")
			pitcher.pose("pitch", release)
			_check(pitcher.bone_point("hand_r").distance_to(stage._release_point) < .5, "broadcast ball leaves the hand")
			pitcher.pose("pitch", clip)
		previous = clip
	_check(play >= 5 and released >= 4, "broadcast plays replayed")
	_check(carried >= play - 2, "windup carries into each next play (%d of %d)" % [carried, play - 1])
	next_at[0] = -1.0
	clock[0] = 0.0
	for frame in 40:
		stage._process(1.0 / 30.0)
	_check(stage._pitch_clip < 0.0 and pitcher.clip == "front/set", "pitcher waits in the set without a next play")
	stage.queue_free()
	await process_frame


## The ball the pitcher draws now in field pixels (Vector2.INF when none): the Build 35 rig's painted ball, or the
## ball the common pitcher (PB-VISUAL-002) draws in its throwing hand.
func _drawn_ball(pitcher: Field.MeshPitcher) -> Vector2:
	if pitcher is Field.V2Pitcher:
		return pitcher.held_ball_point()
	var painted := pitcher.rig.drawn_ball_point()
	return pitcher.rig.transform * painted if painted.is_finite() else Vector2.INF
