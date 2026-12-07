extends Control

const Presentation = preload("res://scripts/ui/presentation.gd")

const Practice = preload("res://scripts/domain/batting_practice.gd")
const Rig = preload("res://scripts/ui/sd_baseball_rig.gd")
const Batter = preload("res://scripts/ui/batter_sprite.gd")
const Stadium = preload("res://scripts/ui/stadium_art.gd")
const Motion = preload("res://scripts/ui/motion_track.gd")
const Trajectory = preload("res://scripts/ui/batted_trajectory.gd")
const ActorStage = preload("res://scenes/batting/diamond_actors.tscn")
const Timeline = preload("res://scripts/lab/motion_timeline.gd")
const DiamondActors = preload("res://scripts/ui/diamond_actors.gd")
const Catcher = preload("res://scripts/ui/match/catcher_foreground.gd")
var _actors: DiamondActors

const RIG_MOUND := Vector2(.50, .43)
const RELEASE := Vector2(.53, .28)
const LINE := Color("#fff0ca")
const INK := Color("#142331")

@export var live_framing := false

var stadium_index := 0
## PB-ART-003: art zoom about home plate, used with the wide dome in live matches.
var stadium_zoom := 1.0
var _catcher: Control
var hitstop_ms := 0
var _batter_track := Motion.get_track("batter")
var _pitcher_track := Motion.get_track("pitcher")
var _impact_index := Motion.event_index(_batter_track, "contact")
var _release_index := Motion.event_index(_pitcher_track, "release")
var visual_shake := Vector2.ZERO
var visual_zoom := 1.0
var _game: Practice
var _elapsed := 0.0
var _feedback := 0.0
var _swing_time := -1.0
var _idle_clock := 0.0


func _ready() -> void:
	if not live_framing:
		return
	_actors = ActorStage.instantiate()
	add_child(_actors)
	_catcher = Catcher.new()
	_catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_catcher)
	resized.connect(_arrange_actors)
	_arrange_actors()


func _arrange_actors() -> void:
	if size.x < 2 or size.y < 2:
		return
	# Limit the transparent 3D pass independently of the native 2D HUD.
	var ratio := minf(1.0, 720.0 / maxf(size.x, size.y))
	_actors.size = Vector2i((size * ratio).round())
	_actors.arrange(size, _mound(), _crossing())
	_update_actors()


func _update_actors() -> void:
	if _actors == null or _game == null or _game.pitch.is_empty():
		return
	var flight := float(_game.pitch["flight"])
	var prep := _game.preparation()
	var since_release := _elapsed - prep
	var pitch_pose := Timeline.RELEASE * clampf(_elapsed / prep, 0, 1) + maxf(0, since_release)
	var load_weight := clampf(1.0 + (since_release - flight) / .28, 0, 1)
	var bat_pose := lerpf(.79, 1.42, load_weight)
	var reach := Vector2.ZERO
	var follow_lift := 0.0
	if _swing_time >= 0:
		var playback := Batter.playback_time(_swing_time, _active_hitstop())
		bat_pose = Timeline.CONTACT + playback
		var follow := sin(PI * clampf(playback / .85, 0, 1))
		match _game.last.get("kind"):
			"swinging_strike":
				var time_at_input := float(_game.last["flight_time"])
				var load_at_input := clampf(1.0 + (time_at_input - flight) / .28, 0, 1)
				var start_pose := lerpf(.79, 1.42, load_at_input)
				bat_pose = lerpf(start_pose, Timeline.CONTACT, smoothstep(0, .095, playback)) + maxf(0, playback - .095)
				follow_lift = -.16 * follow
			"ball_in_play", "foul":
				reach = (contact_position(_game.last) * size - _crossing()) * (1.0 - smoothstep(.01, .38, playback))
				follow_lift = (.17 if _game.last.get("outcome") == "home_run" else .05) * follow
	elif _game.last.is_empty() and since_release >= 0:
		# Begin reaching on the approach so an off-centre strike has less hand travel at input.
		reach = Vector2(_game.pitch["target"]) * _zone_unit() * load_weight
	elif not _game.last.is_empty():
		bat_pose = lerpf(1.23, .79, smoothstep(0, .30, _feedback))
	if load_weight <= 0.001 and _swing_time < 0:
		bat_pose = .35 + .31 * sin(_idle_clock * 2.8)
	_actors.animate(pitch_pose, bat_pose, reach, follow_lift)
	_actors.render_target_update_mode = SubViewport.UPDATE_ONCE


## PB-ART-003: one park for the whole match. Re-pins the 3D actors to the new mound and plate.
func set_venue(index: int, zoom: float) -> void:
	stadium_index = index
	stadium_zoom = zoom
	if _actors != null:
		_arrange_actors()
	queue_redraw()


## PB-ART-003: club colours for the batter, pitcher and catcher. Display only.
func dress(offense: Dictionary, defense: Dictionary) -> void:
	if _actors != null:
		_actors.dress(offense, defense)
	if _catcher != null:
		_catcher.kit = defense
		_catcher.queue_redraw()


func render(game: Practice, elapsed: float, feedback: float, swing_time: float) -> void:
	_game = game
	_elapsed = elapsed
	_feedback = feedback
	_swing_time = swing_time
	_update_actors()
	if _catcher != null and not game.pitch.is_empty():
		# PB-ART-004-R1: the catcher reaches for every pitch that is not put in play.
		var in_play: bool = game.last.get("kind") in ["foul", "ball_in_play"]
		_catcher.receive(-1.0 if in_play else elapsed - game.preparation() - float(game.pitch["flight"]))
	queue_redraw()


func _art() -> Rect2:
	return Stadium.cover(size, stadium_index, stadium_zoom)


func _plate() -> Vector2:
	return Stadium.point(_art(), Stadium.PLATES[stadium_index])


func _mound() -> Vector2:
	return Stadium.point(_art(), Stadium.MOUNDS[stadium_index])


func _crossing() -> Vector2:
	return _plate() - Vector2(0, size.y * .142)


func _zone_unit() -> Vector2:
	return Vector2(.102, .077) * size.y


func _rig_unit() -> float:
	return size.y * .81


func _release() -> Vector2:
	if _actors != null:
		return _actors.screen_point(_actors.release_anchor)
	if _release_index >= 0:
		var release: Dictionary = _pitcher_track[_release_index]
		var offset: Vector2 = release["socket"] - release["origin"]
		return _mound() + offset * _pitcher_sprite_scale()
	var pose := Rig.pitcher_pose(RELEASE, 1.0)
	return _mound() + (Vector2(pose["hand"]) - RIG_MOUND) * _rig_unit()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or (_game != null and _game.paused):
		return
	_idle_clock += delta
	if _swing_time < 0.0 or _swing_time > .60:
		queue_redraw()


func _perfect_contact() -> bool:
	return _game != null and _game.last.get("timing") == "perfect" 		and _game.last.get("kind") in ["foul", "ball_in_play"] and Presentation.current().options["effects"]


func _world_transform() -> Transform2D:
	# Leave the contact frame, ball and effect on their common pixel anchor.
	if _feedback < maxf(.055, _active_hitstop() / 1000.0):
		return Transform2D.IDENTITY
	var tracking := Vector2.ZERO
	if _game != null and _game.last.get("kind") in ["foul", "ball_in_play"] and Presentation.current().options["effects"]:
		var path := Trajectory.profile(Trajectory.choose(_game.last))
		var time := Batter.playback_time(_feedback, _active_hitstop())
		tracking = track_ball(size, time, path)
	var zoom := visual_zoom
	if size.x > 0.0 and size.y > 0.0:
		zoom += 2.0 * maxf(absf(tracking.x) / size.x, absf(tracking.y) / size.y)
	return Transform2D(Vector2(zoom, 0), Vector2(0, zoom),
		visual_shake + size * (1.0 - zoom) * .5 + tracking)


static func track_ball(view: Vector2, elapsed: float, path: Dictionary) -> Vector2:
	var duration: float = path["seconds"]
	var weight := smoothstep(.09, .24, elapsed) * (1.0 - smoothstep(duration * .70, duration + .06, elapsed))
	var travel := Trajectory.sample(Vector2.ZERO, view.y, minf(elapsed, duration), path)
	return (-travel * .27).clamp(-view * .10, view * .10) * weight


func _active_hitstop() -> int:
	return hitstop_ms if _perfect_contact() else 0


func _draw() -> void:
	draw_set_transform_matrix(_world_transform())
	draw_texture_rect(Stadium.TEXTURES[stadium_index], _art(), false)
	if _actors != null:
		draw_texture_rect(_actors.get_texture(), Rect2(Vector2.ZERO, size), false)
		if _game != null and _game.phase == Practice.Phase.PREPARING:
			_ball(_actors.screen_point(_actors.pitcher.release_point()), size.y * .007)
	else:
		_draw_players()
	if _game != null:
		_draw_zone_and_ball()
func _draw_players() -> void:
	var windup := 0.0
	var follow := -1.0
	var flight_time := -1.0
	var target := _crossing()
	var seconds_to_plate := INF
	if _game != null:
		var preparation := _game.preparation()
		if _game.phase == Practice.Phase.PREPARING:
			windup = clampf(_elapsed / preparation, 0.0, 1.0)
		else:
			flight_time = _elapsed - preparation
			if _game.last.has("flight_time"):
				flight_time = float(_game.last["flight_time"]) + _feedback
			follow = clampf(flight_time / .38, 0.0, 1.0)
			if _game.phase == Practice.Phase.FLIGHT:
				seconds_to_plate = float(_game.pitch["flight"]) - flight_time
		if _game.last.get("kind") in ["foul", "ball_in_play"]:
			target = contact_position(_game.last) * size

	_draw_pitcher(windup, follow, flight_time)
	if _impact_index <= 0:
		return
	var animation := Batter.playback_time(_swing_time, _active_hitstop()) if _swing_time >= 0.0 else -1.0
	var index := Batter.frame_index(_batter_track, _impact_index, animation, seconds_to_plate)
	var scale := minf(size.y, size.x * 1.42) * .00113 if live_framing else size.y * .00110
	var region := Batter.sprite_rect(_batter_track, index, _impact_index, _crossing(), target, scale, animation)
	var pivot: Vector2 = region.position + _batter_track[index]["origin"] * scale
	_shadow(pivot, Vector2(97, 12) * scale, .24)
	if index == 0:
		draw_set_transform_matrix(_world_transform() * Batter.idle_transform(pivot, _idle_clock))
	draw_texture_rect(_batter_track[index]["image"], region, false, Color("#fff5df"))
	draw_set_transform_matrix(_world_transform())


func _pitcher_sprite_scale() -> float:
	return size.y * .00063


func _draw_pitcher(windup: float, follow: float, flight_time: float) -> void:
	if _release_index >= 0:
		var index := 0
		if follow < 0.0:
			var duration := Motion.duration(_pitcher_track, 0, _release_index)
			index = Motion.frame_at(_pitcher_track, 0, _release_index, windup * duration)
		else:
			index = Motion.frame_at(_pitcher_track, _release_index, _pitcher_track.size(), flight_time)
			if index == _pitcher_track.size():
				index = 0
		var frame: Dictionary = _pitcher_track[index]
		var scale := _pitcher_sprite_scale()
		var texture: Texture2D = frame["image"]
		var origin: Vector2 = _mound() - frame["origin"] * scale
		_shadow(_mound(), Vector2(46.0, 10.0) * scale, .24)
		draw_texture_rect(texture, Rect2(origin, texture.get_size() * scale), false)
		if _game != null and _game.phase == Practice.Phase.PREPARING and frame.has("pitch_hand"):
			var hand: Array = frame["pitch_hand"]
			_ball(origin + Vector2(hand[0], hand[1]) * scale, size.y * .007)
		return
	var pose := Rig.pitcher_pose(RELEASE, windup, follow)
	var rig_unit := _rig_unit()
	var offset := _mound() - RIG_MOUND * rig_unit
	var pixels := Vector2.ONE * rig_unit / size
	var rig_transform := Transform2D(Vector2(pixels.x, 0), Vector2(0, pixels.y), offset)
	draw_set_transform_matrix(_world_transform() * rig_transform)
	Rig.draw_pitcher(self, pose)
	draw_set_transform_matrix(_world_transform())
	if _game != null and _game.phase == Practice.Phase.PREPARING:
		_ball(pose["hand"] * rig_unit + offset, size.y * .007)


func contact_position(event: Dictionary) -> Vector2:
	if size.x <= 0.0 or size.y <= 0.0:
		return Vector2(.5, .78)
	var offset: Vector2 = event.get("contact_at", Vector2.ZERO)
	if _game == null or _game.last.is_empty() or not _game.last.has("flight_time"):
		return (_crossing() + offset * _zone_unit()) / size
	return project_ball(float(_game.last["flight_time"]), offset) / size


func project_ball(time: float, offset: Vector2) -> Vector2:
	var depth: float = _game.sample(time)["depth"]
	var extension := maxf(0.0, time - float(_game.pitch["flight"]))
	return _release().lerp(_crossing(), depth) + offset * _zone_unit() + Vector2(0, extension * .55 * size.y)


func _draw_zone_and_ball() -> void:
	var half := _game.zone_half() * _zone_unit()
	var zone := Rect2(_crossing() - half, half * 2.0)
	if _game.last.is_empty():
		draw_rect(zone, Color(1.0, .95, .82, .08))
		draw_rect(zone, LINE, false, 2.0)
	if _game.phase == Practice.Phase.FLIGHT:
		var time := _elapsed - _game.preparation()
		if _game.strike_hint() and time > float(_game.pitch["flight"]) * .55:
			var target: Vector2 = _game.pitch["target"]
			var color := Color("#b3fddc") if _game.in_zone(target) else Color("#ffbf88")
			draw_arc(_crossing() + target * _zone_unit(), size.y * .014, 0, TAU, 24, color, 2.0, true)
		_draw_flight(time)
	elif not _game.last.is_empty() and _feedback < .75:
		var kind: String = _game.last["kind"]
		if kind in ["foul", "ball_in_play"]:
			_draw_hit()
		elif kind == "swinging_strike" and _feedback < .27:
			_draw_flight(float(_game.last["flight_time"]) + _feedback)


func _draw_flight(time: float) -> void:
	var sample := _game.sample(time)
	var depth: float = sample["depth"]
	var center := project_ball(time, sample["offset"])
	var radius := size.y * lerpf(.007, .020, depth * depth)
	var ground := _mound().lerp(_plate(), depth)
	_shadow(Vector2(center.x, ground.y), Vector2(radius * 1.28, radius * .34), .29)
	_ball(center, radius)


func _draw_hit() -> void:
	var origin := contact_position(_game.last) * size
	var path := Trajectory.profile(Trajectory.choose(_game.last))
	var time := Batter.playback_time(_feedback, _active_hitstop())
	var duration: float = path["seconds"]
	if time > duration:
		return
	if Presentation.current().options["effects"]:
		for index in range(1, 4):
			var previous := time - index * .016
			if previous <= 0.0:
				continue
			draw_circle(Trajectory.sample(origin, size.y, previous, path), size.y * (.015 - index * .002),
				Color(1.0, .78, .46, .26 - index * .049), true, -1, true)
	_ball(Trajectory.sample(origin, size.y, time, path), size.y * lerpf(.020, .007, time / duration))


func _shadow(center: Vector2, radius: Vector2, opacity: float) -> void:
	for band in range(3, 0, -1):
		var points := PackedVector2Array()
		for index in 16:
			points.append(center + Vector2.from_angle(TAU * index / 16.0) * radius * (band / 3.0))
		draw_colored_polygon(points, Color(.12, .11, .09, opacity * .35))


func _ball(position: Vector2, radius: float) -> void:
	draw_circle(position, radius * 1.12, INK, true, -1, true)
	draw_circle(position, radius, Color("#fff8e8"), true, -1, true)
	draw_line(position - Vector2(radius * .55, radius * .35),
		position + Vector2(radius * .4, radius * .55), Color("#c14b40"), maxf(1.0, radius * .18), true)
