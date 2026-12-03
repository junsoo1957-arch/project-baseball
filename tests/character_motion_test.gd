extends SceneTree

const Lab := preload("res://scenes/lab/motion_lab.tscn")
const Timeline := preload("res://scripts/lab/motion_timeline.gd")
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr(message)
		failures += 1


func run() -> void:
	var lab := Lab.instantiate()
	root.add_child(lab)
	lab.paused = true
	await process_frame
	await process_frame
	var actors = lab.actors
	for fps in [30, 60, 120]:
		for frame in range(ceili(Timeline.CONTACT * fps)):
			var t := frame / float(fps)
			lab.seek(t)
			check(lab.ball.position.is_finite(), "finite flight")
			if t < Timeline.RELEASE:
				check(lab.ball.position.distance_to(actors.pitcher.release_point()) < .0001, "hand during delivery")
		lab.seek(Timeline.RELEASE)
		check(lab.ball.position.distance_to(actors.pitcher.release_point()) < .0001, "release frame")
		lab.seek(Timeline.CONTACT)
		check(lab.ball.position.distance_to(actors.batter.contact_point()) < .0001, "barrel at impact")
	for actor in [actors.batter, actors.pitcher]:
		var skeleton: Skeleton3D = actor._skeleton
		check(skeleton.get_bone_count() == 8, "eight weighted arm and leg bones")
		for sleeve in skeleton.find_children("*", "MeshInstance3D", true, false):
			check(sleeve.skin != null, "imported uniform skin")
	var offset := Vector2(12, -19)
	actors.animate(Timeline.RELEASE, Timeline.CONTACT, offset)
	var shifted: Vector2 = actors.screen_point(actors.batter.contact_point())
	check(shifted.distance_to(actors.screen_point(actors.contact_anchor) + offset) < .2, "off-center contact")
	check(Timeline.pose_at(Timeline.BAT, 0) == Timeline.pose_at(Timeline.BAT, Timeline.DURATION), "batter recovers")
	check(Timeline.pose_at(Timeline.PITCH, 0) == Timeline.pose_at(Timeline.PITCH, Timeline.DURATION), "pitcher recovers")
	print("Character motion failures: ", failures)
	quit(int(failures > 0))
