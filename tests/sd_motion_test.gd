extends SceneTree

const Rig = preload("res://scripts/ui/sd_baseball_rig.gd")
const Motion = preload("res://scripts/ui/motion_track.gd")
const Batter = preload("res://scripts/ui/batter_sprite.gd")
const Stadium = preload("res://scripts/ui/stadium_art.gd")
const Field = preload("res://scripts/ui/batting_field.gd")
const Trajectory = preload("res://scripts/ui/batted_trajectory.gd")
const RunnerField = preload("res://scripts/ui/runner_field.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_rig()
	_test_scorebook()
	_test_presentation_reactions()
	if _failures == 0:
		print("PB-017C pitcher joints, nine sprite frames, stadium anchors, coincident contact/release, eight base states, scoring routes and LOB passed.")
	quit(1 if _failures else 0)


func _test_presentation_reactions() -> void:
	var view := Vector2(720, 650)
	var foul := Trajectory.profile("foul")
	_check(Field.track_ball(view, 0.0, foul) == Vector2.ZERO
		and Field.track_ball(view, 1.0, foul) == Vector2.ZERO,
		"Camera was displaced at contact or after the play")
	var shift := Field.track_ball(view, .27, foul)
	_check(shift.x < 0.0 and absf(shift.x) <= view.x * .10,
		"Camera did not track a right-field foul within the framing limit")
	var field := RunnerField.new()
	field.stadium_view = true
	root.add_child(field)
	var empty := PackedStringArray(["", "", ""])
	var occupied := PackedStringArray(["batter", "", ""])
	var event := {"outcome": "single", "batter_id": "batter", "inning": 1,
		"bases_before": empty, "bases_after": occupied}
	field.show_snapshot("r4", 0, empty, {})
	field.show_snapshot("r4", 1, occupied, {}, event, .3)
	_check(field._reaction.get("position", "") in ["LF", "CF", "RF"] and field._bases == occupied,
		"A committed hit did not trigger a cosmetic outfield reaction")
	field.show_snapshot("r4", 3, empty, {}, event, 0.0)
	_check(field._reaction.is_empty() and field._motion.is_empty() and field._bases == empty,
		"An instant snapshot retained a stale play animation")
	field.free()


func _test_rig() -> void:
	var release := Field.RELEASE
	var end := Rig.pitcher_pose(release, 1.0)
	var start := Rig.pitcher_pose(release, 1.0, 0.0)
	_check(end["hand"].distance_to(release) < .00001 and end["hand"] == start["hand"],
		"Pitch start is detached from the release hand")
	var last: Dictionary = Rig.pitcher_pose(release, 0.0)
	for index in range(1, 121):
		var pose := Rig.pitcher_pose(release, float(index) / 120.0)
		_check(last["hand"].distance_to(pose["hand"]) <= .015, "Windup teleported the hand")
		last = pose
	for index in range(1, 121):
		var pose := Rig.pitcher_pose(release, 1.0, float(index) / 120.0)
		_check(last["hand"].distance_to(pose["hand"]) <= .015, "Follow-through teleported the hand")
		last = pose
	var mound_field := Field.new()
	mound_field.size = Vector2(680, 740)
	for park in Stadium.TEXTURES.size():
		mound_field.stadium_index = park
		var hand_world: Vector2 = end["hand"] * mound_field._rig_unit() 			+ mound_field._mound() - Field.RIG_MOUND * mound_field._rig_unit()
		_check(hand_world.distance_to(mound_field._release()) < .001, "Mound transform detached wrist and ball")
	mound_field.free()
	var right_angle := Rig.joint(Vector2.ZERO, Vector2(1, 1), 1.0, 1.0, -1.0)
	_check(is_equal_approx(right_angle.length(), 1.0) and is_equal_approx(right_angle.distance_to(Vector2.ONE), 1.0),
		"Two-bone solver changed a reachable limb's segment lengths")
	var track := Motion.get_track("batter")
	var pinned := Motion.event_index(track, "contact")
	_check(track.size() == 9 and pinned == 4, "Source frame sequence or event marker changed")
	var contact_frame: Dictionary = track[pinned]
	var image: Texture2D = contact_frame["image"]
	var socket: Vector2 = contact_frame["socket"]
	var pixel := image.get_image().get_pixelv(Vector2i(socket))
	_check(image.get_size() == Vector2(512, 512) and contact_frame["origin"] == Vector2(256, 448)
		and pixel.a > .95 and pixel.r > pixel.b, "Invalid ground pivot or contact pixel")
	for fps in [30, 60, 120]:
		var frames := {0: true}
		for tick in range(-ceili(float(fps) * .15), ceili(float(fps) * .60)):
			var time := float(tick) / float(fps)
			frames[Batter.frame_index(track, pinned, time, -time)] = true
		_check(frames.size() == 9 and Batter.frame_index(track, pinned, .60, INF) == 0,
			"Dropped swing frame or missed recovery")
	_check(Batter.playback_time(.03, 45) == 0.0 and Batter.playback_time(.03, 0) == .03,
		"Visual hitstop did not isolate perfect contact")
	var heel := Vector2(210, 410)
	_check((Batter.idle_transform(heel, .54) * heel).is_equal_approx(heel), "Idle shear slid the grounded heel")
	var crossing := Vector2(325, 515)
	var contact := crossing + Vector2(90, -49)
	var rect := Batter.sprite_rect(track, pinned, pinned, crossing, contact, .71, 0.0)
	_check((rect.position + socket * .71).distance_to(contact) < .001,
		"Effects and frame 5 were not aligned at contact")
	var invalid: Array = [{"texture": "res://missing.png", "event": "release", "duration_ms": 40}]
	_check(Motion.validate_track(invalid, "release").is_empty(), "Malformed art track was accepted")
	var pitcher_fixture := [{"texture": contact_frame["texture"], "event": "release", "duration_ms": 40,
		"ground_anchor": [120, 420], "pitch_hand": [340, 200]}]
	var pitcher_track := Motion.validate_track(pitcher_fixture, "release")
	_check(pitcher_track.size() == 1 and pitcher_track[0]["socket"] == Vector2(340, 200),
		"Pitcher release metadata was not resolved")
	for index in Stadium.TEXTURES.size():
		for area in [Vector2(390, 620), Vector2(720, 720), Vector2(890, 370)]:
			var art := Stadium.cover(area, index)
			var plate := Stadium.point(art, Stadium.PLATES[index])
			var mound := Stadium.point(art, Stadium.MOUNDS[index])
			_check(is_equal_approx(art.size.aspect(), Stadium.TEXTURES[index].get_size().aspect())
				and Rect2(Vector2.ZERO, area).has_point(plate) and mound.y < plate.y,
				"Image stretched or field anchor left the viewport")


func _test_scorebook() -> void:
	var catalog := Catalog.new()
	_check(catalog.load_files(), "Could not load test players")
	var club := Loader.load_club(catalog)
	var away := Loader.load_club(catalog)
	away.club_id = "motion-away"
	var match_data := Match.new()
	match_data.configure_rules(JSON.parse_string(FileAccess.get_file_as_string("res://data/config/match_config.json")))
	_check(match_data.start("motion-fixture", away, club), "Fixture match did not start")
	var runner_display := RunnerField.new()
	root.add_child(runner_display)
	var order: PackedStringArray = match_data.team_state(Match.TeamSide.AWAY)["batting_order"]
	for mask in 8:
		var bases := PackedStringArray()
		for index in 3:
			bases.append(order[index + 1] if (mask & (1 << index)) != 0 else "")
		runner_display.show_snapshot("fixture", mask, bases, {})
		_check(runner_display._bases == bases, "Missing base occupancy mask")
	var empty := PackedStringArray(["", "", ""])
	runner_display.show_snapshot("motion-fixture", 0, empty, {})
	for index in 4:
		var event := match_data.apply_plate_appearance("walk" if index < 3 else "double")
		var state := match_data.state()
		runner_display.show_snapshot("motion-fixture", index + 1, state["bases"], {}, event, .30)
		_check(runner_display._bases == state["bases"] and runner_display.is_processing(),
			"Runner motion changed the committed snapshot")
		if index == 3:
			_check(event["scorers"].size() == 2 and runner_display._motion.size() == 4,
				"Double did not produce both scoring routes")
		runner_display._process(.31)
		_check(not runner_display.is_processing(), "Runner did not settle on the committed base")
	for index in 3:
		var event := match_data.apply_plate_appearance("out")
		runner_display.show_snapshot("motion-fixture", 5 + index, match_data.state()["bases"], {}, event, 0.0)
	_check(match_data.stranded(Match.TeamSide.AWAY).get(1) == 2
		and match_data.stranded(Match.TeamSide.HOME).is_empty() and runner_display._bases == empty
		and not runner_display.is_processing(), "LOB or half-inning reset did not match the official state")
	var walkoff := Match.new()
	walkoff.configure_rules(JSON.parse_string(FileAccess.get_file_as_string("res://data/config/match_config.json")))
	_check(walkoff.start("walkoff-fixture", away, club), "Could not set up walk-off fixture")
	for index in 51:
		walkoff.apply_plate_appearance("out")
	for index in 3:
		walkoff.apply_plate_appearance("walk")
	var ending := walkoff.apply_plate_appearance("double")
	_check(ending["half_ended"] and ending["scorers"].size() == 1
		and walkoff.stranded(Match.TeamSide.HOME).get(9) == 3,
		"Walk-off LOB did not exclude the actual winning run")
	runner_display.free()


func _check(value: bool, message: String) -> void:
	if not value:
		printerr(message)
		_failures += 1
