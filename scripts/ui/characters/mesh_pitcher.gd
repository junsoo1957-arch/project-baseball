extends Node2D
## PB-INTEGRATION-007: the pitcher of the direct batting screen, the common 2.5D pitcher (PB-ANIM-004-R1 art and
## motion) in place of the 3D robot. Display only: the batting field gives it the motion time from the judge's pitch
## clock (windup_time() before the release, real time after), so the ball always leaves the hand at the judge's
## release moment, from release_point(), at release_radius().
## The ball: the grip hand draws it from the hand break to the release (the rig's ball_states), the field draws the
## flight from the release on, so exactly one ball shows. Positions are field pixels; the node sits in the world layer.

const MeshRig := preload("res://scripts/ui/characters/mesh/mesh_rig.gd")
const PitchDriver := preload("res://scripts/ui/characters/mesh/pitch_driver.gd")
const Cast := preload("res://scripts/ui/characters/mesh/mesh_cast.gd")

var rig: MeshRig
var driver: PitchDriver
var player_id := ""
var look := ""
var motion_path := ""
## Motion time shown.
var shown := 0.0
var _pose: Dictionary = {}
var _kit: Dictionary = {}
var _unit := 1.0
var _mound := Vector2.ZERO
var _set_end := 0.0
var _set_return := 0.0
var _release_scale := 1.0
var _release_socket := Vector2.ZERO
## Held keys after release, in motion seconds. Shorten the pause in fielding stance for the next windup.
var _holds: Array = []
const RECOVERY_HOLD := 0.08


## Dresses the pitcher as a player (original pitcher id; "" gives the first look and the common pitch) in a kit.
func setup(player: String, kit: Dictionary) -> void:
	player_id = player
	var info: Dictionary = Cast.data()["pitcher"]
	var wanted := Cast.pitcher_look(player)
	if rig == null:
		rig = MeshRig.new()
		rig.name = "Rig"
		rig.skins_dir = info["skins_dir"]
		add_child(rig)
		rig.setup(Cast.json(info["rig"]), wanted)
	elif wanted != look:
		rig.set_skin(wanted)
	look = wanted
	var path := Cast.pitcher_motion(player)
	if driver == null or path != motion_path:
		motion_path = path
		var motion := PitchDriver.load_motion(path)
		driver = PitchDriver.new(Cast.json(info["rig"]), motion)
		driver.continuous = true
		_set_end = 0.0
		_set_return = driver.length
		_holds.clear()
		var release := driver.event("release")
		var keys: Array = motion["keys"]
		for index in keys.size():
			var key: Dictionary = keys[index]
			var pose := str(key.get("pose", ""))
			if pose == "set hold" and _set_end == 0.0:
				_set_end = float(key["t"])
			elif pose == "set" and float(key["t"]) > release and _set_return == driver.length:
				_set_return = float(key["t"])
			if index > 0 and str(key.get("ease", "")) == "hold" and float(keys[index - 1]["t"]) > release:
				_holds.append([float(keys[index - 1]["t"]), float(key["t"])])
	var ball_offset := rig.ball_offset()
	if ball_offset.is_finite():
		driver.ball_offset = ball_offset
	var release := driver.pose_at(release_time())
	_release_scale = float(release.get("scale", 1.0))
	var hand_point := driver.ball_in_hand(release)
	release["ball"] = {"state": "hand", "at": hand_point}
	rig.apply(release)
	var painted := rig.drawn_ball_point()
	_release_socket = painted if painted.is_finite() else hand_point
	set_kit(kit)
	show_time(0.0)


func set_kit(kit: Dictionary) -> void:
	_kit = kit
	if rig != null and kit.has("main"):
		rig.set_team(kit["main"], kit.get("accent", kit["main"]))


func kit() -> Dictionary:
	return _kit


## Stands the pitcher on the mound (rubber at `mound`), as tall on screen as the 3D pitcher was.
func arrange(mound: Vector2, field_size: Vector2) -> void:
	var info: Dictionary = Cast.data()["pitcher"]
	_unit = field_size.y * float(info["height"]) / float(info["units"])
	_mound = mound
	rig.scale = Vector2(_unit, _unit)
	rig.position = mound
	show_time(shown)


## Length of the motion clock (the follow-through ends here).
func motion_length() -> float:
	return driver.length


func release_time() -> float:
	return driver.event("release")


func hand_break_time() -> float:
	return driver.event("hand_break")


## Run the moving poses at clip speed and shorten only the fielding hold.
func follow_time(since_release: float) -> float:
	var time := release_time() + maxf(since_release, 0.0)
	for hold in _holds:
		var start := float(hold[0])
		var duration := float(hold[1]) - start
		var displayed := minf(duration, RECOVERY_HOLD)
		time += (duration - displayed) * smoothstep(start, start + displayed, time)
	return minf(time, driver.length)


## Motion time at which the follow-through is back in the set (the next windup may start from there).
func set_return_time() -> float:
	return _set_return


## Motion time `to_release` seconds before the release when the windup takes `span` seconds. With room for the whole
## delivery the pitcher holds the set and then pitches at real speed; with less (span shorter than the motion from
## the set to the release) the clock starts quicker and eases into real speed, so the release itself is unchanged.
func windup_time(to_release: float, span: float) -> float:
	var release := release_time()
	var whole := release - _set_end
	if span >= whole:
		return release - clampf(to_release, 0.0, whole)
	var remaining := clampf(to_release, 0.0, span)
	return release - remaining - (whole - span) * smoothstep(0.0, span, remaining)


func show_time(time: float) -> void:
	shown = clampf(time, 0.0, driver.length)
	_pose = driver.pose_at(shown)
	rig.apply(_pose)
	queue_redraw()


## True while the throwing hand holds the ball (hand break to release); the rig draws it.
func ball_in_hand() -> bool:
	return str(_pose.get("ball", {}).get("state", "")) == "hand"


## True while the rig draws the ball at all: tucked in the glove at the set, then in the throwing hand.
func ball_drawn() -> bool:
	return str(_pose.get("ball", {}).get("state", "")) in ["glove", "hand"]


## Where the ball leaves the hand, in field pixels (the centre of the ball the grip hand draws at the release).
func release_point() -> Vector2:
	return rig.transform * _release_socket


## Radius of the ball at the release in field pixels (the drawn ball's), the flight's starting size.
func release_radius() -> float:
	var units := rig.ball_radius() if rig.ball_radius() > 0.0 else 9.5
	return units * _unit * _release_scale


## The held ball now in field pixels (Vector2.INF when no hand holds it).
func held_ball_point() -> Vector2:
	if not ball_in_hand():
		return Vector2.INF
	var painted := rig.drawn_ball_point()
	return rig.transform * (painted if painted.is_finite() else Vector2(_pose["ball"]["at"]))


func _draw() -> void:
	# Ground shadow on the mound, under the feet.
	var radius := Vector2(70.0, 14.0) * _unit
	for band in range(3, 0, -1):
		var points := PackedVector2Array()
		for index in 18:
			points.append(_mound + Vector2.from_angle(TAU * index / 18.0) * radius * (band / 3.0))
		draw_colored_polygon(points, Color(.1, .09, .07, .1))
