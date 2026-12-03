extends Control
## A visual subscriber. The committed bases always come from the match snapshot.

const BASE_POINTS := [Vector2(.83, .58), Vector2(.5, .13), Vector2(.17, .58), Vector2(.5, .91)]
const EMPTY := ["", "", ""]
const STADIUM := preload("res://assets/stadiums/indoor_wide.webp")
const DOME_LAYOUT := "res://data/ui/auto_dome_layout.json"
const FIELDER := preload("res://assets/characters/sd_pitcher_head.svg")
const RUNNER := preload("res://assets/characters/sd_diamond_runner.svg")
const GRASS := Color("#175b49")
const GRASS_LIGHT := Color("#237559")
const DIRT := Color("#b98357")
const CHALK := Color("#fcddae")
const INK := Color("#132339")
@export var stadium_view := false
@export var immersive := false

var _base_points := PackedVector2Array(BASE_POINTS)
var _fielders: Dictionary = {}

var _bases := PackedStringArray(EMPTY)
var _labels: Dictionary = {}
var _match_id := ""
var _play := -1
var _motion: Array[Dictionary] = []
var _seconds := 0.0
var _duration := 0.0
var _reaction := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_fit_stadium)
	_fit_stadium()
	set_process(false)
	if stadium_view:
		var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DOME_LAYOUT))
		_base_points.clear()
		for point in layout["bases"]:
			_base_points.append(Vector2(point[0], point[1]))
		for position in layout["fielders"]:
			var point: Array = layout["fielders"][position]
			_fielders[position] = Vector2(point[0], point[1])


func _fit_stadium() -> void:
	if stadium_view and not immersive:
		custom_minimum_size.y = size.x * STADIUM.get_height() / STADIUM.get_width()
	queue_redraw()


static func visual_destination(event: Dictionary) -> String:
	var side := absi(hash("%s:%s" % [event.get("batter_id", ""), event.get("inning", 0)])) % 3
	match event.get("outcome", ""):
		"single", "double", "triple", "home_run":
			return ["LF", "CF", "RF"][side]
		"out":
			return ["3B", "SS", "2B"][side]
	return ""


func show_snapshot(match_id: String, play: int, bases: PackedStringArray, labels: Dictionary,
		event: Dictionary = {}, animate_seconds: float = 0.0) -> void:
	var consecutive := _match_id == match_id and _play + 1 == play
	var new_play := _match_id != match_id or play != _play
	var previous := _bases
	_match_id = match_id
	_play = play
	_bases = bases.duplicate()
	_labels = labels.duplicate()
	if new_play:
		clear_motion()
		if consecutive and animate_seconds > 0.0 and not event.get("half_ended", false) \
				and event.get("bases_before", EMPTY) == previous and event.get("bases_after", EMPTY) == _bases:
			_start_motion(event, previous, animate_seconds)
	elif animate_seconds <= 0.0:
		clear_motion()
	queue_redraw()


func _start_motion(event: Dictionary, previous: PackedStringArray, duration: float) -> void:
	for destination in 3:
		var runner := _bases[destination]
		if not runner.is_empty() and previous.find(runner) != destination:
			_add_route(runner, previous.find(runner), destination)
	for runner in event.get("scorers", EMPTY):
		_add_route(runner, previous.find(runner), 3)
	var destination := visual_destination(event)
	if stadium_view and _fielders.has(destination):
		_reaction = {"position": destination, "outcome": event["outcome"]}
	if _motion.is_empty() and _reaction.is_empty():
		return
	_seconds = 0.0
	_duration = duration
	set_process(true)


func _add_route(runner: String, start: int, destination: int) -> void:
	var path := PackedVector2Array([_base_points[start if start >= 0 else 3]])
	for base in range(start + 1, destination + 1):
		path.append(_base_points[base])
	_motion.append({"id": runner, "to": destination, "path": path})


func clear_motion() -> void:
	_motion.clear()
	_reaction.clear()
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	_seconds += delta
	if _seconds >= _duration:
		clear_motion()
	else:
		queue_redraw()


func _draw() -> void:
	var field := Rect2(Vector2.ZERO, size)
	if stadium_view:
		var visible_width := .82 if immersive else 1.0
		var fit := STADIUM.get_size() * minf(size.x / (STADIUM.get_width() * visible_width), size.y / STADIUM.get_height())
		field = Rect2((size - fit) * .5, fit)
	var diamond := PackedVector2Array()
	for base in _base_points:
		diamond.append(field.position + base * field.size)
	if stadium_view:
		draw_rect(Rect2(Vector2.ZERO, size), INK)
		if immersive:
			var backdrop := STADIUM.get_size() * maxf(size.x / STADIUM.get_width(), size.y / STADIUM.get_height())
			draw_texture_rect(STADIUM, Rect2((size - backdrop) * .5, backdrop), false, Color("#3a5271"))
		draw_texture_rect(STADIUM, field, false)
		var reaction_progress := clampf(_seconds / maxf(_duration, .001), 0.0, 1.0)
		var destination: String = _reaction.get("position", "")
		for position in _fielders:
			var anchor: Vector2 = _fielders[position]
			if position == destination and _reaction["outcome"] != "home_run":
				anchor += Vector2((anchor.x - .5) * .16, -.055) * sin(reaction_progress * PI)
			var point := field.position + anchor * field.size
			var icon_size := clampf(field.size.x * (.049 if immersive else .038), 13.0, 40.0 if immersive else 25.0)
			draw_texture_rect(FIELDER, Rect2(point - Vector2(icon_size / 2, icon_size), Vector2.ONE * icon_size), false)
			var type_size := 12 if immersive else 9
			draw_string_outline(get_theme_default_font(), point + Vector2(-9, 8), position, HORIZONTAL_ALIGNMENT_LEFT, -1, type_size, 4, INK)
			draw_string(get_theme_default_font(), point + Vector2(-9, 8), position, HORIZONTAL_ALIGNMENT_LEFT, -1, type_size, Color.WHITE)
		if not destination.is_empty():
			var landing: Vector2 = _fielders[destination]
			if _reaction["outcome"] == "home_run":
				landing.y -= .15
			var ball := diamond[3].lerp(field.position + landing * field.size, reaction_progress)
			ball.y -= sin(reaction_progress * PI) * field.size.y * .12
			draw_circle(ball, 5.0, INK, true, -1, true)
			draw_circle(ball, 3.4, Color("#fff2c6"), true, -1, true)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), GRASS)
		for stripe in 7:
			if stripe % 2 == 0:
				draw_rect(Rect2(0, size.y * stripe / 7.0, size.x, size.y / 7.0), GRASS_LIGHT)
		draw_colored_polygon(diamond, DIRT)
		for i in diamond.size():
			draw_line(diamond[i], diamond[(i + 1) % diamond.size()], CHALK, 2.0, true)
		draw_circle(Vector2(.50, .58) * size, minf(size.x, size.y) * .11, Color("#d19c68"), true, -1, true)
	var font := get_theme_default_font()
	for index in 4:
		var at := diamond[index]
		var tile := clampf(size.y * .039, 3.0, 8.0)
		if stadium_view:
			tile = 4.0
		var marker := PackedVector2Array([at + Vector2(0, -tile), at + Vector2(tile * 1.25, 0),
			at + Vector2(0, tile), at + Vector2(-tile * 1.25, 0)])
		draw_colored_polygon(marker, Color("#fff1c9"))
		var label := "H" if index == 3 else "%dB" % (index + 1)
		var font_size := clampi(ceili(tile * 2.1), 9, 17)
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var x := clampf(at.x + tile + 3.0, 2.0, maxf(2.0, size.x - width - 2.0))
		draw_string_outline(font, Vector2(x, at.y + tile * .85), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, INK)
		draw_string(font, Vector2(x, at.y + tile * .85), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)

	var animated: Array[String] = []
	for route in _motion:
		animated.append(route["id"])
		var path: PackedVector2Array = route["path"]
		var progress := clampf(_seconds / _duration, 0.0, 1.0)
		var trip := smoothstep(0.0, .83, progress) * (path.size() - 1)
		var index := mini(floori(trip), path.size() - 2)
		var at := field.position + path[index].lerp(path[index + 1], trip - index) * field.size
		_runner(at, route["id"], path[index + 1].x < path[index].x, sin(trip * 21.0) * 3.0)
		if route["to"] == 3 and progress >= .74:
			draw_arc(diamond[3], 8.0 + (progress - .74) * 65, 0, TAU, 30, CHALK, 3.0, true)
	for index in 3:
		var runner := _bases[index]
		if not runner.is_empty() and runner not in animated:
			_runner(diamond[index], runner)


func _runner(at: Vector2, id: String, left := false, step := 0.0) -> void:
	var radius := clampf(size.y * .061, 7.0, 15.0)
	if stadium_view:
		var extent := Vector2.ONE * (47 if immersive else 35)
		var offset := Vector2(-extent.x * .5, -extent.y + step)
		var region := Rect2(at + offset, extent)
		if left:
			region.size.x = -region.size.x
		draw_texture_rect(RUNNER, region, false)
		return
	at.y -= radius * 0.6
	draw_circle(at + Vector2(0, 2), radius + 2.0, INK, true, -1, true)
	draw_circle(at, radius, Color("#59ddb3"), true, -1, true)
	draw_line(at - Vector2(radius * .46, radius * .4), at + Vector2(radius * .60, -radius * .4),
		Color("#319581"), 2.0, true)
	var label: String = _labels.get(id, "•")
	var font := get_theme_default_font()
	var font_size := clampi(int(radius * 1.12), 11, 19)
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, at + Vector2(-width * .5, font_size * .35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)
