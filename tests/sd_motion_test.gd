extends SceneTree

const Rig = preload("res://scripts/ui/sd_baseball_rig.gd")
const Field = preload("res://scripts/ui/batting_field.gd")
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
	if _failures == 0:
		print("PB-017A continuous SD joints, coincident contact/release, eight base states, scoring routes and LOB passed.")
	quit(1 if _failures else 0)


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
	var position := Vector2(.58, .69)
	for fps in [30, 60, 120]:
		var previous := Rig.batter_pose(1.0, -1.0, position, true)
		for frame in range(1, ceili(float(fps) * .56)):
			var elapsed := float(frame) / float(fps)
			var progress := (elapsed - Field.CONTACT_DELAY) / (Field.CONTACT_DELAY if elapsed < Field.CONTACT_DELAY else .52)
			var pose := Rig.batter_pose(1.0, progress, position, true)
			var grip: Vector2 = pose["grip"]
			var second: Vector2 = pose["second_grip"]
			var knob: Vector2 = pose["knob"]
			var barrel: Vector2 = pose["barrel"]
			_check(grip.distance_to(previous["grip"]) <= .19 and grip.distance_to(knob) < .039
				and absf((barrel - grip).normalized().cross(second - grip)) < .00001, "Bat left the hands")
			previous = pose
	var contact := Rig.batter_pose(1.0, 0.0, position, true)
	var miss := Rig.batter_pose(1.0, 0.0, position, false)
	_check(contact["sweet_spot"].distance_to(position) < .00001
		and miss["sweet_spot"].distance_to(position) > .02, "Contact or miss pose is incorrect")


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
