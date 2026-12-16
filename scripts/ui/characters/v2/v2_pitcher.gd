extends "res://scripts/ui/characters/mesh_pitcher.gd"
## PB-VISUAL-002 the common pitcher of the direct batting screen: prerendered frames of the 3D SD player delivering
## the motion-captured pitch (tools/visual2), tinted in club colours with the player's own skin and hair.
## The pitch runs on its own clock (data/characters/v2_characters.json pitcher.events): the field asks for the
## windup and follow-through through the same calls as MeshPitcher, so the ball still leaves the hand exactly at the
## judge's release, from release_point(). The ball is drawn in the throwing hand from the hand break to the release.
## The walk back to the set after the finish is shortened (recovery). The mesh rig is hidden. Display only.

const Frames := preload("res://scripts/ui/characters/v2/v2_frames.gd")

var frames: RefCounted
## Field pixels per plate pixel of the frame set (on the v2 park); 0 sizes the pitcher like MeshPitcher.
var plate_scale := 0.0
## Field position of the v2 park image's top-left corner: there the pitcher stands where it was rendered.
var park_origin := Vector2.ZERO
var _events: Dictionary = {}
var _recovery: Dictionary = {}
var _frame := 0
var _origin := Vector2.ZERO
var _scale := 1.0
var _look: Dictionary = {}
var _sprite: Node2D
var _ball: Node2D
var _field_height := 1280.0


func _init() -> void:
	frames = Frames.named("pitcher")
	var info: Dictionary = Frames.data()["pitcher"]
	_events = info["events"]
	_recovery = info["recovery"]
	_sprite = Node2D.new()
	_sprite.name = "Frames"
	add_child(_sprite)
	_sprite.material = frames.material()
	_sprite.draw.connect(_draw_frame)
	_ball = Node2D.new()
	_ball.name = "Ball"
	add_child(_ball)
	_ball.draw.connect(_draw_ball)


func setup(player: String, kit: Dictionary) -> void:
	super.setup(player, kit)
	rig.visible = false
	_look = Frames.look(player)
	_tint()
	show_time(0.0)


func set_kit(kit: Dictionary) -> void:
	super.set_kit(kit)
	_tint()


func _tint() -> void:
	if _sprite != null:
		Frames.dress(_sprite.material, _kit.get("main", Color("#1d2c52")), _look)


## Stands the pitcher with its feet on the rubber (`mound`); on the v2 park at the park's scale, elsewhere as tall
## on screen as MeshPitcher.
func arrange(mound: Vector2, field_size: Vector2) -> void:
	_mound = mound
	_field_height = field_size.y
	var standing: float = frames.anchor(0, "feet").y - frames.anchor(0, "head").y
	var info: Dictionary = Cast.data()["pitcher"]
	_scale = plate_scale if plate_scale > 0.0 else field_size.y * float(info["height"]) / (standing * 1.25)
	_unit = _scale
	_origin = park_origin if plate_scale > 0.0 else mound - frames.anchor(0, "feet") * _scale
	_sprite.position = _origin
	_sprite.scale = Vector2(_scale, _scale)
	show_time(shown)


func motion_length() -> float:
	return float(_events["length"])


func release_time() -> float:
	return float(_events["release"])


func hand_break_time() -> float:
	return float(_events["hand_break"])


func set_return_time() -> float:
	return float(_events["set_return"])


## Real speed through the finish for `real_seconds`, then the walk back to the set gathers speed (over
## `ramp_seconds`) to `speed` times real time.
func follow_time(since_release: float) -> float:
	var s := maxf(since_release, 0.0)
	var real := float(_recovery["real_seconds"])
	var ramp := float(_recovery["ramp_seconds"])
	var fast := float(_recovery["speed"])
	var time := release_time() + minf(s, real)
	if s > real:
		var into := minf(s - real, ramp)
		# Speed rises linearly from 1 to `fast` over the ramp, then holds.
		time += into + (fast - 1.0) * into * into / (2.0 * ramp)
		if s > real + ramp:
			time += (s - real - ramp) * fast
	return minf(time, motion_length())


## The motion time `to_release` seconds before the release when the windup takes `span` seconds (see MeshPitcher):
## with room for the delivery from the set it plays at real speed, with less it starts quicker and eases into it.
func windup_time(to_release: float, span: float) -> float:
	var release := release_time()
	var whole := release - float(_events["windup"])
	if span >= whole:
		return release - clampf(to_release, 0.0, whole)
	var remaining := clampf(to_release, 0.0, span)
	return release - remaining - (whole - span) * smoothstep(0.0, span, remaining)


func show_time(time: float) -> void:
	if frames == null:
		return
	shown = clampf(time, 0.0, motion_length())
	_frame = frames.index_at(shown)
	_sprite.queue_redraw()
	_ball.queue_redraw()


func ball_in_hand() -> bool:
	return shown >= hand_break_time() and shown < release_time()


func ball_drawn() -> bool:
	return ball_in_hand()


## The centre of the held ball: just past the throwing hand's knuckles, along the forearm.
func _ball_at(time: float) -> Vector2:
	var hand: Vector2 = frames.anchor_at(time, "hand_r")
	return _origin + hand * _scale


func release_point() -> Vector2:
	return _ball_at(release_time())


func release_radius() -> float:
	var standing: float = frames.anchor(0, "feet").y - frames.anchor(0, "head").y
	return maxf(float(Frames.data()["pitcher"].get("ball_radius", 0.03)) * standing * 1.25 * _scale, 0.0035 * _field_height)


func held_ball_point() -> Vector2:
	return _ball_at(shown) if ball_in_hand() else Vector2.INF


## The frame shown now (index into the set), for tests and captures.
func frame_index() -> int:
	return _frame


func _draw() -> void:
	# The frames carry their own shadow on the mound.
	pass


func _draw_frame() -> void:
	frames.draw(_sprite, _frame)


## The held ball over the frame, where held_ball_point() says (untinted, so on its own node).
func _draw_ball() -> void:
	if ball_in_hand():
		var at := held_ball_point()
		var radius := release_radius()
		_ball.draw_circle(at, radius * 1.12, Color("#142331"), true, -1, true)
		_ball.draw_circle(at, radius, Color("#fff8e8"), true, -1, true)
