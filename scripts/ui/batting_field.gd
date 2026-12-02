extends Control

const Presentation = preload("res://scripts/ui/presentation.gd")

const Practice = preload("res://scripts/domain/batting_practice.gd")
const Rig = preload("res://scripts/ui/sd_baseball_rig.gd")
const Batter = preload("res://scripts/ui/batter_sprite.gd")
const Stadium = preload("res://scripts/ui/stadium_art.gd")
const CONTACT_DELAY := Batter.CONTACT_DELAY
const RIG_MOUND := Vector2(.50, .43)
const RELEASE := Vector2(.53, .28)
const LINE := Color("#fff0ca")
const INK := Color("#142331")

var stadium_index := 0
var visual_shake := Vector2.ZERO
var visual_zoom := 1.0
var _game: Practice
var _elapsed := 0.0
var _feedback := 0.0
var _swing_time := -1.0


func render(game: Practice, elapsed: float, feedback: float, swing_time: float) -> void:
	_game = game
	_elapsed = elapsed
	_feedback = feedback
	_swing_time = swing_time
	queue_redraw()


func _art() -> Rect2:
	return Stadium.cover(size, stadium_index)


func _plate() -> Vector2:
	return Stadium.point(_art(), Stadium.PLATES[stadium_index])


func _mound() -> Vector2:
	return Stadium.point(_art(), Stadium.MOUNDS[stadium_index])


func _crossing() -> Vector2:
	return _plate() - Vector2(0, size.y * .142)


func _zone_unit() -> Vector2:
	return Vector2(.102, .077) * size.y


func _release() -> Vector2:
	return _mound() + (RELEASE - RIG_MOUND) * size


func _draw() -> void:
	var art := _art()
	if _feedback >= CONTACT_DELAY and _game != null and _game.last.get("kind") in ["foul", "ball_in_play"]:
		# Camera motion is a post-contact background accent only.
		art.position += visual_shake + art.size * (1.0 - visual_zoom) * .5
		art.size *= visual_zoom
	draw_texture_rect(Stadium.TEXTURES[stadium_index], art, false)
	_draw_players()
	if _game != null:
		_draw_zone_and_ball()


func _draw_players() -> void:
	var windup := 0.0
	var follow := -1.0
	var target := _crossing()
	if _game != null:
		var preparation := _game.preparation()
		if _game.phase == Practice.Phase.PREPARING:
			windup = clampf(_elapsed / preparation, 0.0, 1.0)
		else:
			var flight_time := _elapsed - preparation
			if _game.last.has("flight_time"):
				flight_time = float(_game.last["flight_time"]) + _feedback
			follow = clampf(flight_time / .38, 0.0, 1.0)
		if _game.last.get("kind") in ["foul", "ball_in_play"]:
			target = contact_position(_game.last) * size
	var pose := Rig.pitcher_pose(RELEASE, windup, follow)
	var offset := _mound() - RIG_MOUND * size
	draw_set_transform(offset)
	Rig.draw_pitcher(self, pose)
	draw_set_transform(Vector2.ZERO)
	if _game != null and _game.phase == Practice.Phase.PREPARING:
		_ball(pose["hand"] * size + offset, size.y * .007)
	var region := Batter.sprite_rect(_crossing(), target, size.y * .00110, _swing_time)
	draw_texture_rect(Batter.FRAMES[Batter.frame_index(_swing_time)], region, false)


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
	draw_rect(zone, Color(1.0, .95, .82, .10))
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
			_draw_hit(kind)
		elif kind == "swinging_strike" and _feedback < .27:
			_draw_flight(float(_game.last["flight_time"]) + _feedback)


func _draw_flight(time: float) -> void:
	var sample := _game.sample(time)
	var depth: float = sample["depth"]
	_ball(project_ball(time, sample["offset"]), size.y * lerpf(.007, .020, depth))


func _draw_hit(kind: String) -> void:
	var origin := contact_position(_game.last) * size
	var home_run: bool = _game.last["outcome"] == "home_run"
	var destination := size * (Vector2(.90, .61) if kind == "foul" else Vector2(.63, .12 if home_run else .46))
	var visual_time := maxf(0.0, _feedback - CONTACT_DELAY)
	var perfect: bool = _game.last["timing"] == "perfect"
	var effects: bool = Presentation.current().options["effects"]
	if perfect and effects:
		visual_time = visual_time * .28 if visual_time < .16 else visual_time - .1152
	var t := clampf(visual_time / (.59 if perfect else .64), 0.0, 1.0)
	if effects and t > .035 and (_game.last["timing"] in ["early", "late", "perfect"] or home_run):
		for index in range(1, 5):
			var trail := maxf(0.0, t - index * .033)
			if trail < .01:
				continue
			var trace := _hit_point(origin, destination, trail)
			draw_circle(trace, size.y * (.018 - index * .0028),
				Color(1.0, .78, .46, .34 - index * .055), true, -1, true)
	_ball(_hit_point(origin, destination, t), size.y * lerpf(.020, .007, t))


func _hit_point(origin: Vector2, destination: Vector2, t: float) -> Vector2:
	return origin.lerp(destination, t) - Vector2(0, sin(t * PI) * .13 * size.y)


func _ball(position: Vector2, radius: float) -> void:
	draw_circle(position, radius * 1.12, INK, true, -1, true)
	draw_circle(position, radius, Color("#fff8e8"), true, -1, true)
	draw_line(position - Vector2(radius * .55, radius * .35),
		position + Vector2(radius * .4, radius * .55), Color("#c14b40"), maxf(1.0, radius * .18), true)
