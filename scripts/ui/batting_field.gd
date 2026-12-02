extends Control

const Presentation = preload("res://scripts/ui/presentation.gd")

const Practice = preload("res://scripts/domain/batting_practice.gd")
const BatterArt = preload("res://assets/characters/batter.webp")
const PitcherArt = preload("res://assets/characters/pitcher.webp")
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

var visual_shake := Vector2.ZERO
var visual_zoom := 1.0
var _crowd_lines: Array[PackedVector2Array] = []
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


func _ready() -> void:
	resized.connect(_rebuild_crowd)
	_rebuild_crowd()


func _rebuild_crowd() -> void:
	_crowd_lines.clear()
	for index in 4:
		_crowd_lines.append(PackedVector2Array())
	for band in 5:
		var y := 0.192 + band * 0.021
		for i in 60:
			var point := _point(Vector2((float(i) + 0.35 * (band % 2)) / 60.0, y))
			var group := (i * 13 + band * 7) % 4
			_crowd_lines[group].append(point)
			_crowd_lines[group].append(point + Vector2(1.5, 1.8))
	queue_redraw()


func _decoration_transform() -> void:
	draw_set_transform(visual_shake + size * (1.0 - visual_zoom) * 0.5,
		0.0, Vector2.ONE * visual_zoom)


func _draw() -> void:
	for index in 14:
		var y := float(index) / 14.0 * 0.32
		var tint := Color("#17334e").lerp(Color("#829bad"), float(index) / 14.0)
		draw_rect(Rect2(_point(Vector2(0, y)), size * Vector2(1.0, 0.026)), tint)
	for side in [0.11, 0.89]:
		var light := _point(Vector2(side, 0.108))
		draw_line(light, _point(Vector2(side, 0.31)), Color("#526881"), 5.0, true)
		draw_rect(Rect2(light - Vector2(27, 11), Vector2(54, 18)), Color("#172639"))
		for i in 5:
			draw_circle(light + Vector2(i * 10 - 20, 0), 3.4, Color("#ffe6af"), true, -1.0, true)
	for band in 5:
		var y := 0.185 + band * 0.021
		draw_rect(Rect2(_point(Vector2(0, y)), size * Vector2(1.0, 0.020)), Color("#243950").lightened(band * 0.023))
	var colors := [Color("#92a6ba"), Color("#bf896d"), Color("#4b778d"), Color("#d1c7a5")]
	for index in _crowd_lines.size():
		draw_multiline(_crowd_lines[index], colors[index], 3.0, true)
	draw_rect(Rect2(_point(Vector2(0, 0.284)), size * Vector2(1.0, 0.032)), Color("#1b4a45"))
	_line(Vector2(0, 0.288), Vector2(1, 0.288), 0.006, Color("#b6c2a2"))
	draw_rect(Rect2(_point(Vector2(0.405, 0.12)), size * Vector2(0.19, 0.105)), Color("#101b2e"))
	draw_rect(Rect2(_point(Vector2(0.415, 0.13)), size * Vector2(0.17, 0.085)), Color("#31504e"))
	draw_rect(Rect2(_point(Vector2(0.430, 0.15)), size * Vector2(0.14, 0.045)), Color("#172732"))
	_line(Vector2(0.44, 0.17), Vector2(0.56, 0.17), 0.005, Color("#e9c774"))
	draw_rect(Rect2(size * Vector2(0, 0.315), size * Vector2(1, 0.69)), TURF)
	for row in 8:
		var top := 0.317 + pow(float(row) / 8.0, 1.78) * 0.68
		var bottom := 0.317 + pow(float(row + 1) / 8.0, 1.78) * 0.68
		var turf := Color("#1c604a").lerp(Color("#398564"), 0.64 if row % 2 == 0 else 0.23)
		draw_rect(Rect2(_point(Vector2(0, top)), size * Vector2(1.0, bottom - top)), turf)
	_decoration_transform()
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
	for edge in [0.38, 0.59]:
		var chalk := PackedVector2Array([_point(Vector2(edge, 0.92)), _point(Vector2(edge, 0.755)),
			_point(Vector2(edge + 0.095, 0.755)), _point(Vector2(edge + 0.095, 0.92))])
		draw_polyline(chalk, Color("#e8dabc"), 2.0, true)
	_draw_players()
	draw_set_transform(Vector2.ZERO)
	if _game != null:
		_draw_zone_and_ball()


func _draw_players() -> void:
	var windup := 0.0
	var follow := 0.0
	if _game != null and _game.phase == Practice.Phase.PREPARING:
		windup = sin(clampf(_elapsed / _game.preparation(), 0.0, 1.0) * PI)
	elif _game != null and _game.phase == Practice.Phase.FLIGHT:
		follow = maxf(0.0, 1.0 - (_elapsed - _game.preparation()) * 4.8)
	var pitcher_feet := _point(Vector2(0.50 + windup * 0.012, 0.413 + follow * 0.013))
	_shadow(pitcher_feet, size.x * 0.055)
	_sprite(PitcherArt, pitcher_feet, size.y * (0.218 + windup * 0.027), -0.14 * windup + 0.26 * follow)
	if follow > 0.15:
		_line(Vector2(0.515, 0.32), RELEASE.lerp(Vector2(0.59, 0.38), 1.0 - follow), 0.013, Color("#f1d1ab"))
	var sweep := clampf(_swing_time / 0.33, 0.0, 1.0) if _swing_time >= 0.0 else 0.0
	var idle := sin(_elapsed * 5.0) * 0.008
	var batter_feet := _point(Vector2(0.247 + 0.045 * sin(sweep * PI), 1.01))
	_shadow(batter_feet - Vector2(0, 7), size.x * 0.113)
	_sprite(BatterArt, batter_feet, size.y * (0.60 + idle), -0.045 + 0.32 * sin(sweep * PI) + 0.075 * sweep)
	if sweep > 0.0 and sweep < 1.0:
		var grip := Vector2(0.34, 0.67).lerp(Vector2(0.42, 0.72), sin(sweep * PI))
		var angle := lerpf(-2.10, 0.91, smoothstep(0.0, 1.0, sweep))
		draw_line(_point(grip), _point(grip) + Vector2.from_angle(angle) * size.x * 0.24,
			Color("#f9cc84"), size.x * 0.014, true)


func _sprite(art: Texture2D, feet: Vector2, height: float, angle: float) -> void:
	var width := height * float(art.get_width()) / maxf(1.0, float(art.get_height()))
	draw_set_transform(feet + visual_shake, angle)
	draw_texture_rect(art, Rect2(Vector2(-width * 0.5, -height), Vector2(width, height)), false)
	_decoration_transform()


func _shadow(feet: Vector2, radius: float) -> void:
	draw_set_transform(feet + visual_shake, 0.0, Vector2(1, 0.27))
	draw_circle(Vector2.ZERO, radius, Color(0.025, 0.06, 0.10, 0.42), true, -1.0, true)
	_decoration_transform()


func contact_position(event: Dictionary) -> Vector2:
	var offset: Vector2 = event.get("contact_at", Vector2.ZERO)
	if _game == null or _game.last.is_empty() or not _game.last.has("flight_time"):
		return _zone_point(CROSSING, offset)
	var time: float = _game.last["flight_time"]
	var depth: float = _game.sample(time)["depth"]
	var extension := maxf(0.0, time - float(_game.pitch["flight"]))
	return _zone_point(RELEASE.lerp(CROSSING, depth) + Vector2(0, extension * 0.62), offset)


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
			var visual_time := _feedback
			var perfect: bool = _game.last["timing"] == "perfect"
			if perfect and Presentation.current().options["effects"]:
				visual_time = _feedback * 0.28 if _feedback < 0.16 else _feedback - 0.1152
			var t := clampf(visual_time / (0.63 if perfect else 0.75), 0.0, 1.0)
			if Presentation.current().options["effects"] and (_game.last["timing"] in ["early", "late", "perfect"] or home_run):
				for index in range(1, 5):
					var trail := maxf(0.0, t - index * 0.033)
					var trace := origin.lerp(destination, trail) - Vector2(0, sin(trail * PI) * 0.13)
					draw_circle(_point(trace), size.x * (0.022 - index * 0.0028),
						Color(1.0, 0.78, 0.46, 0.34 - index * 0.055), true, -1.0, true)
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
