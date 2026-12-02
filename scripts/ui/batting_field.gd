extends Control

const Practice = preload("res://scripts/domain/batting_practice.gd")
const SKY := Color("#243e52")
const TURF := Color("#286750")
const INFIELD := Color("#b57958")
const LINE := Color("#f7e5c1")
const INK := Color("#142331")
const MOUND := Vector2(0.50, 0.40)
const RELEASE := Vector2(0.53, 0.28)
const PLATE := Vector2(0.52, 0.81)
const CROSSING := Vector2(0.52, 0.65)
const ZONE_UNIT := Vector2(0.11, 0.095)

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


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), SKY)
	draw_rect(Rect2(size * Vector2(0, 0.23), size * Vector2(1, 0.77)), TURF)
	for row in 4:
		var top := 0.26 + row * 0.15
		draw_rect(Rect2(_point(Vector2(0, top)), size * Vector2(1, 0.073)), Color("#32765b"))
	_polygon([PLATE, Vector2(0.09, 0.53), Vector2(0.50, 0.29), Vector2(0.92, 0.53)], INFIELD)
	_polygon([Vector2(0.51, 0.69), Vector2(0.21, 0.53), Vector2(0.50, 0.35), Vector2(0.80, 0.53)], TURF)
	for end in [Vector2(0.0, 0.50), Vector2(1.0, 0.47)]:
		draw_line(_point(PLATE), _point(end), LINE, 2.0, true)
	for base in [Vector2(0.09, 0.53), Vector2(0.50, 0.29), Vector2(0.92, 0.53)]:
		_base(base, 0.014)
	draw_set_transform(_point(MOUND), 0.0, Vector2(1.0, 0.32))
	draw_circle(Vector2.ZERO, size.x * 0.065, INFIELD, true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	_base(PLATE, 0.027)
	_draw_players()
	if _game != null:
		_draw_zone_and_ball()


func _draw_players() -> void:
	var elbow := Vector2(0.53, 0.34)
	var hand := Vector2(0.54, 0.37)
	if _game != null and _game.phase == Practice.Phase.PREPARING:
		var windup := clampf(_elapsed / _game.preparation(), 0.0, 1.0)
		hand = hand.lerp(Vector2(0.46, 0.24), windup)
	elif _game != null and _game.phase == Practice.Phase.FLIGHT:
		hand = RELEASE.lerp(Vector2(0.58, 0.37), clampf((_elapsed - _game.preparation()) * 6.0, 0.0, 1.0))
	_line(Vector2(0.50, 0.35), Vector2(0.48, 0.40), 0.011, LINE)
	_line(Vector2(0.50, 0.35), Vector2(0.52, 0.40), 0.011, LINE)
	_line(Vector2(0.50, 0.31), Vector2(0.50, 0.36), 0.034, Color("#f29b55"))
	_line(Vector2(0.51, 0.32), elbow, 0.012, Color("#f29b55"))
	_line(elbow, hand, 0.010, LINE)
	_circle(Vector2(0.50, 0.287), 0.024, LINE)
	_line(Vector2(0.478, 0.278), Vector2(0.522, 0.278), 0.015, INK)

	_line(Vector2(0.27, 0.79), Vector2(0.19, 0.96), 0.035, INK)
	_line(Vector2(0.30, 0.80), Vector2(0.35, 0.96), 0.035, INK)
	_line(Vector2(0.26, 0.67), Vector2(0.28, 0.81), 0.095, Color("#66cbb7"))
	_circle(Vector2(0.26, 0.58), 0.055, INK)
	_line(Vector2(0.237, 0.60), Vector2(0.217, 0.62), 0.019, INK)
	var sweep := clampf(_swing_time / 0.29, 0.0, 1.0) if _swing_time >= 0.0 else 0.0
	var grip := Vector2(0.31, 0.68).lerp(Vector2(0.37, 0.74), sin(sweep * PI))
	var angle := lerpf(-2.10, 0.85, smoothstep(0.0, 1.0, sweep))
	_line(Vector2(0.28, 0.70), grip, 0.026, Color("#e8b99b"))
	draw_line(_point(grip), _point(grip) + Vector2.from_angle(angle) * size.x * 0.28,
		Color("#ffd690"), size.x * 0.019, true)


func _draw_zone_and_ball() -> void:
	var half := _game.zone_half() * ZONE_UNIT
	var zone := Rect2(_point(CROSSING - half), size * half * 2.0)
	draw_rect(zone, Color(1.0, 0.95, 0.82, 0.12))
	draw_rect(zone, LINE, false, 2.0)
	if _game.phase == Practice.Phase.FLIGHT:
		if _game.strike_hint() and _elapsed - _game.preparation() > float(_game.pitch["flight"]) * 0.55:
			var target: Vector2 = _game.pitch["target"]
			var cue := _zone_point(CROSSING, target)
			var color := Color("#b3fddc") if _game.in_zone(target) else Color("#ffbf88")
			draw_arc(_point(cue), size.x * 0.016, 0, TAU, 24, color, 2.0, true)
		var flight_time := _elapsed - _game.preparation()
		var sample := _game.sample(flight_time)
		var depth: float = sample["depth"]
		var extension := maxf(0.0, flight_time - float(_game.pitch["flight"]))
		var center := RELEASE.lerp(CROSSING, depth) + Vector2(0, extension * 0.62)
		_ball(_zone_point(center, sample["offset"]), lerpf(0.008, 0.024, depth) + extension * 0.026)
	elif not _game.last.is_empty() and _feedback < 0.75:
		var kind: String = _game.last["kind"]
		if kind in ["foul", "ball_in_play"]:
			var position: Vector2 = _game.last.get("contact_at", _game.pitch["target"])
			var time: float = _game.last["flight_time"]
			var depth: float = _game.sample(time)["depth"]
			var extension := maxf(0.0, time - float(_game.pitch["flight"]))
			var origin := _zone_point(RELEASE.lerp(CROSSING, depth) + Vector2(0, extension * 0.62), position)
			var home_run: bool = _game.last["outcome"] == "home_run"
			var destination := Vector2(0.90, 0.54) if kind == "foul" else Vector2(0.63, 0.07 if home_run else 0.34)
			var t := clampf(_feedback / 0.75, 0.0, 1.0)
			_ball(origin.lerp(destination, t) - Vector2(0, sin(t * PI) * 0.13), lerpf(0.023, 0.007, t))
		elif kind == "swinging_strike" and _feedback < 0.27:
			var contact_time: float = _game.last.get("flight_time", _game.pitch["flight"])
			var sample := _game.sample(contact_time + _feedback)
			var depth: float = sample["depth"]
			var extension := maxf(0.0, contact_time + _feedback - float(_game.pitch["flight"]))
			var center := RELEASE.lerp(CROSSING, depth) + Vector2(0, extension * 0.62)
			_ball(_zone_point(center, sample["offset"]), lerpf(0.008, 0.024, depth))


func _zone_point(center: Vector2, offset: Vector2) -> Vector2:
	return center + offset * ZONE_UNIT


func _point(point: Vector2) -> Vector2:
	return size * point


func _line(a: Vector2, b: Vector2, width: float, color: Color) -> void:
	draw_line(_point(a), _point(b), color, size.x * width, true)


func _circle(center: Vector2, radius: float, color: Color) -> void:
	draw_circle(_point(center), size.x * radius, color, true, -1.0, true)


func _ball(position: Vector2, radius: float) -> void:
	_circle(position, radius * 1.12, INK)
	_circle(position, radius, Color("#fff8e8"))
	_line(position - Vector2(radius * 0.55, radius * 0.35),
		position + Vector2(radius * 0.4, radius * 0.55), radius * 0.18, Color("#c14b40"))


func _base(position: Vector2, radius: float) -> void:
	_polygon([position - Vector2(0, radius * 0.6), position + Vector2(radius, 0),
		position + Vector2(0, radius * 0.6), position - Vector2(radius, 0)], LINE)


func _polygon(points: Array, color: Color) -> void:
	var pixels := PackedVector2Array()
	for point in points:
		pixels.append(_point(point))
	draw_colored_polygon(pixels, color)
