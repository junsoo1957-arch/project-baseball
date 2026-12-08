extends Control
## PB-ANIM-002 standalone animation prototype (not connected to matches, saves or the judge).
## Modes:
##   game    - the direct-batting camera: 2D pitcher on the mound, Encore at the plate, pitch, swing, contact with
##             hit-stop, flash, camera shake and a ball-tracking camera, then back to the set.
##   pitcher - pitcher close-up loop.
##   batter  - batter close-up loop with the bat trail.
##   compare - shipping clips (left) and prototype motions (right), same speed.
## Speed 1x or 0.25x. Command line (after --): --mode=game --speed=0.25 --hud=0
## Display only. Timing here is the prototype's own; the shipping judge timing is untouched.

const Rig := preload("res://scripts/ui/characters/ball_player_rig.gd")
const Palette := preload("res://scripts/ui/match/team_palette.gd")
const Stadium := preload("res://scripts/ui/stadium_art.gd")
const Motion := preload("res://prototypes/anim_002/proto_motion.gd")
const MOTIONS := "res://prototypes/anim_002/motions.json"
const FONT := preload("res://assets/fonts/diamond_sans_korean.otf")

const MODES := ["game", "pitcher", "batter", "compare"]
const MODE_LABELS := {"game": "실전 구도", "pitcher": "투수", "batter": "타자", "compare": "기존 vs 신규"}
const STADIUM := 2
const ZOOM := 1.75
## Seconds from release to the plate (prototype pitch).
const FLIGHT := 0.46
## Hit-stop: the whole scene holds this long (real seconds at 1x) at contact.
const HIT_STOP := 0.075
const SHAKE_SECONDS := 0.32
const SHAKE_PIXELS := 11.0
## Ball tracking after contact.
const TRACK_SECONDS := 1.15
const TRACK_HOLD := 0.45
const RETURN_SECONDS := 0.45
const TRAIL_SECONDS := 0.085

var mode := "game"
var speed := 1.0
var hud := true
var paused := false

var _motions: Dictionary = {}
var _pitch: Motion
var _swing: Motion
var _clock := 0.0
var _frozen := 0.0
var _field := Rect2()
var _world: Node2D
var _fx: Node2D
var _overlay: Node2D
var _pitcher: Rig
var _batter: Rig
var _old_pitcher: Rig
var _old_batter: Rig
var _art := Rect2()
var _crossing := Vector2.ZERO
var _batter_start := 0.0
var _contact_at := 0.0
var _cycle := 0.0
var _hit_done := false
var _trail: Array = []
var _arm_trail: Array = []
var _phase := ""
var _buttons: Dictionary = {}


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--mode="):
			mode = argument.trim_prefix("--mode=")
		elif argument.begins_with("--speed="):
			speed = float(argument.trim_prefix("--speed="))
		elif argument.begins_with("--hud="):
			hud = argument.trim_prefix("--hud=") != "0"

	_motions = JSON.parse_string(FileAccess.get_file_as_string(MOTIONS))
	_pitch = Motion.new(_motions["pitcher"])
	_swing = Motion.new(_motions["batter"])
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_controls()
	_open(mode)


func _build_controls() -> void:
	var bar := HBoxContainer.new()
	bar.position = Vector2(12, size.y - 150)
	bar.size = Vector2(size.x - 24, 60)
	bar.add_theme_constant_override("separation", 8)
	add_child(bar)
	for id in MODES:
		var button := Button.new()
		button.text = MODE_LABELS[id]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_override("font", FONT)
		button.add_theme_font_size_override("font_size", 22)
		button.pressed.connect(_open.bind(id))
		bar.add_child(button)
		_buttons[id] = button
	var row := HBoxContainer.new()
	row.position = Vector2(12, size.y - 80)
	row.size = Vector2(size.x - 24, 60)
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	for entry in [["속도 1×", 1.0], ["속도 0.25×", 0.25]]:
		var button := Button.new()
		button.text = entry[0]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_override("font", FONT)
		button.add_theme_font_size_override("font_size", 22)
		button.pressed.connect(func() -> void: speed = entry[1])
		row.add_child(button)
	var pause := Button.new()
	pause.text = "일시 정지"
	pause.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pause.add_theme_font_override("font", FONT)
	pause.add_theme_font_size_override("font_size", 22)
	pause.pressed.connect(func() -> void: paused = not paused)
	row.add_child(pause)
	for node in [bar, row]:
		node.visible = hud
		node.z_index = 60


func _open(id: String) -> void:
	mode = id
	_clock = 0.0
	_frozen = 0.0
	_trail.clear()
	_arm_trail.clear()
	if is_instance_valid(_world):
		_world.queue_free()
		_world = null
	for node in [_overlay]:
		if is_instance_valid(node):
			node.queue_free()
	_field = Rect2(0, 70, size.x, size.y - (240 if hud else 70))
	_world = Node2D.new()
	_world.name = "World"
	add_child(_world)
	move_child(_world, 0)
	_world.draw.connect(_draw_world)
	_overlay = Node2D.new()
	_overlay.z_index = 50
	add_child(_overlay)
	_overlay.draw.connect(_draw_overlay)
	var home := Palette.kit(Color("#1f3f8f"), Color("#f2f2f2"))
	var away := Palette.kit(Color("#b02a2a"), Color("#ffe08a"))
	_pitcher = _make_rig("pitcher", "", away, "stage")
	_batter = _make_rig("batter", "encore", home, "close")
	_fx = Node2D.new()
	_fx.z_index = 20
	_world.add_child(_fx)
	_fx.draw.connect(_draw_fx)
	if mode == "game":
		_arrange_game()
	elif mode == "pitcher":
		_batter.visible = false
		_pitcher.place(_field.position + Vector2(_field.size.x * .5, _field.size.y * .86), _field.size.y * .62)
	elif mode == "batter":
		_pitcher.visible = false
		_batter.place(_field.position + Vector2(_field.size.x * .5, _field.size.y * .9), _field.size.y * .6)
	else:
		_old_pitcher = _make_rig("pitcher", "", away, "stage")
		_old_batter = _make_rig("batter", "encore", home, "close")
		var cell := Vector2(_field.size.x * .5, _field.size.y * .5)
		_old_pitcher.place(_field.position + Vector2(cell.x * .5, cell.y * .94), cell.y * .58)
		_pitcher.place(_field.position + Vector2(cell.x * 1.5, cell.y * .94), cell.y * .58)
		_old_batter.place(_field.position + Vector2(cell.x * .5, cell.y * 1.94), cell.y * .5)
		_batter.place(_field.position + Vector2(cell.x * 1.5, cell.y * 1.94), cell.y * .5)
	for key in _buttons:
		_buttons[key].disabled = key == mode
	_update(0.0)


func _make_rig(role_name: String, skin: String, kit: Dictionary, tier: String) -> Rig:
	var rig := Rig.new()
	_world.add_child(rig)
	rig.setup(role_name, skin, kit, tier)
	Motion.prepare(rig)
	return rig


## Direct-batting camera: the field art as in live batting, the batter placed so the bat's sweet spot meets the
## pitch at contact.
func _arrange_game() -> void:
	_art = Stadium.cover(_field.size, STADIUM, ZOOM)
	_art.position += _field.position
	var mound := Stadium.point(_art, Stadium.MOUNDS[STADIUM])
	var plate := Stadium.point(_art, Stadium.PLATES[STADIUM])
	_crossing = plate - Vector2(0, _field.size.y * .142)
	_pitcher.place(mound + Vector2(0, _field.size.y * .02), _field.size.y * .2)
	var height := minf(_field.size.y * .36, _field.size.x * .62)
	_contact_at = float(_pitch.events["release"]) + FLIGHT
	_batter_start = _contact_at - float(_swing.events["contact"])
	_batter.place(Vector2.ZERO, height)
	_swing.apply(_batter, float(_swing.events["contact"]))
	_batter.place(_crossing - _batter.bat_tip(), height)
	_cycle = _contact_at + TRACK_SECONDS + TRACK_HOLD + RETURN_SECONDS + 0.5


func _process(delta: float) -> void:
	if paused:
		return
	if _frozen > 0.0:
		_frozen -= delta
		_overlay.queue_redraw()
		return
	_update(delta * speed)


func _update(step: float) -> void:
	var before := _clock
	_clock += step
	match mode:
		"game":
			_update_game(before)
		"pitcher":
			var t := fposmod(_clock, _pitch.length + 0.5)
			_pitch.apply(_pitcher, t)
			_phase = _phase_name(_pitch, t)
			_record_arm()
		"batter":
			var t := fposmod(_clock, _swing.length + 0.4)
			_swing.apply(_batter, t)
			_phase = _phase_name(_swing, t)
			_record_bat()
		_:
			var tp := fposmod(_clock, 2.4)
			_old_pitcher.pose("front/pitch", tp * 1.95 / 1.9)
			_pitch.apply(_pitcher, tp)
			var tb := fposmod(_clock, 2.0)
			_old_batter.pose("back/bat_swing", tb)
			_swing.apply(_batter, tb)
			_record_bat()
			_phase = ""
	_world.queue_redraw()
	_fx.queue_redraw()
	_overlay.queue_redraw()


func _update_game(before: float) -> void:
	if _clock >= _cycle:
		_clock = fposmod(_clock, _cycle)
		before = 0.0
		_hit_done = false
		_trail.clear()
		_arm_trail.clear()
	if not _hit_done and before < _contact_at and _clock >= _contact_at:
		# The hit-stop frame shows the exact contact pose (the bat moves tens of pixels per frame here).
		_clock = _contact_at
		_hit_done = true
		_frozen = HIT_STOP
	_pitch.apply(_pitcher, _clock)
	_swing.apply(_batter, maxf(0.0, _clock - _batter_start))
	_record_bat()
	_record_arm()
	var since := _clock - _contact_at
	if since < 0.0:
		_phase = _phase_name(_pitch, _clock) if _clock < _batter_start + float(_swing.events["load"]) else _phase_name(_swing, _clock - _batter_start)
	elif since < 0.12:
		_phase = "컨택 · 히트스톱"
	elif since < TRACK_SECONDS:
		_phase = "타구 추적 카메라"
	else:
		_phase = "복귀"
	_world.transform = _camera()


## Camera: a short decaying shake at contact, then a pan and zoom-out that follows the ball, then back.
func _camera() -> Transform2D:
	var since := _clock - _contact_at
	if since < 0.0:
		return Transform2D.IDENTITY
	var offset := Vector2.ZERO
	if since < SHAKE_SECONDS:
		var fade := 1.0 - since / SHAKE_SECONDS
		offset = Vector2(sin(since * 97.0), cos(since * 83.0 + 1.3)) * SHAKE_PIXELS * fade * fade
	var follow := smoothstep(0.04, TRACK_SECONDS * 0.85, since)
	var back := smoothstep(TRACK_SECONDS + TRACK_HOLD, TRACK_SECONDS + TRACK_HOLD + RETURN_SECONDS, since)
	var weight := follow * (1.0 - back)
	var zoom := lerpf(1.0, 0.78, weight)
	var ball := _hit_ball(minf(since, TRACK_SECONDS))
	var center := _field.get_center()
	var focus := center.lerp(ball, weight)
	var origin := center - focus * zoom
	# Keep the stadium art filling the field while the camera follows the ball.
	var low := _field.end - _art.end * zoom
	var high := _field.position - _art.position * zoom
	origin = Vector2(clampf(origin.x, low.x, high.x), clampf(origin.y, low.y, high.y))
	return Transform2D(0.0, Vector2(zoom, zoom), 0.0, origin + offset)


## Where the hit ball is (world pixels) `since` seconds after contact: up the middle toward the fence.
func _hit_ball(since: float) -> Vector2:
	var u := clampf(since / TRACK_SECONDS, 0.0, 1.0)
	var far := Stadium.point(_art, Vector2(.44, .5))
	var arc := Vector2(0, -_field.size.y * .32 * sin(PI * minf(u * .9, 1.0)))
	return _crossing.lerp(far, 1.0 - pow(1.0 - u, 1.6)) + arc


func _ball_radius_hit(since: float) -> float:
	return lerpf(12.0, 3.0, clampf(since / TRACK_SECONDS, 0.0, 1.0))


func _phase_name(motion: Motion, t: float) -> String:
	var keys: Array = _motions["pitcher" if motion == _pitch else "batter"]["keys"]
	var name := ""
	for key in keys:
		if float(key["t"]) <= t + 0.001:
			name = str(key.get("pose", ""))
	return name


func _record_bat() -> void:
	var hand: Vector2 = _batter.bone_point("hand_r")
	var tip := _batter_tip()
	_trail.append([hand, tip, _clock])
	while _trail.size() > 0 and _clock - _trail[0][2] > TRAIL_SECONDS:
		_trail.pop_front()


func _batter_tip() -> Vector2:
	var sprite: Sprite2D = _batter._sprites["bat"]
	var base: Vector2 = _batter.bone_point("hand_r")
	var full := _batter.bat_tip()
	var scale_now := sprite.transform.get_scale().y
	var scale_full: float = (_batter._local["hand_r"] * _batter._part_scale["bat"]).get_scale().y
	return base + (full - base) * (scale_now / maxf(0.0001, scale_full))


func _record_arm() -> void:
	_arm_trail.append([_pitcher.bone_point("hand_r"), _clock])
	while _arm_trail.size() > 0 and _clock - _arm_trail[0][1] > TRAIL_SECONDS * 0.8:
		_arm_trail.pop_front()


func _draw_world() -> void:
	if mode == "game":
		_world.draw_rect(Rect2(_art.position - Vector2(2000, 2000), _art.size + Vector2(4000, 4000)), Color("#1b2a44"))
		_world.draw_texture_rect(Stadium.TEXTURES[STADIUM], _art, false)
	else:
		_world.draw_rect(_field, Color("#4f8a45"))
		_world.draw_rect(Rect2(_field.position + Vector2(0, _field.size.y * .55), Vector2(_field.size.x, _field.size.y * .45)), Color("#b9875a"))
		if mode == "compare":
			_world.draw_line(_field.position + Vector2(_field.size.x * .5, 0), _field.position + Vector2(_field.size.x * .5, _field.size.y), Color(1, 1, 1, .5), 2)


func _draw_fx() -> void:
	# Bat smear: quads between the bat lines of recent frames, fading with age.
	if mode != "pitcher":
		for i in range(1, _trail.size()):
			var a: Array = _trail[i - 1]
			var b: Array = _trail[i]
			var age := clampf((_clock - float(b[2])) / TRAIL_SECONDS, 0.0, 1.0)
			var sweep := (b[1] as Vector2).distance_to(a[1])
			if sweep < 2.0:
				continue
			var color := Color(1.0, 0.96, 0.82, 0.55 * (1.0 - age))
			var hand_a: Vector2 = (a[0] as Vector2).lerp(a[1], 0.35)
			var hand_b: Vector2 = (b[0] as Vector2).lerp(b[1], 0.35)
			# Two triangles: a fast sweep can make the quad cross itself, which polygon triangulation rejects.
			var colors := PackedColorArray([color, color, color])
			_fx.draw_primitive(PackedVector2Array([hand_a, a[1], b[1]]), colors, PackedVector2Array())
			_fx.draw_primitive(PackedVector2Array([hand_a, b[1], hand_b]), colors, PackedVector2Array())
	if mode in ["pitcher", "game"]:
		for i in range(1, _arm_trail.size()):
			var a: Array = _arm_trail[i - 1]
			var b: Array = _arm_trail[i]
			var age := clampf((_clock - float(b[1])) / (TRAIL_SECONDS * 0.8), 0.0, 1.0)
			if (b[0] as Vector2).distance_to(a[0]) > 3.0:
				_fx.draw_line(a[0], b[0], Color(1, 1, 1, 0.5 * (1.0 - age)), lerpf(7.0, 2.0, age) * _pitcher.scale.y / 0.4)
	if mode == "pitcher":
		if fposmod(_clock, _pitch.length + 0.5) < float(_pitch.events["release"]):
			_fx.draw_circle(_pitcher.bone_point("hand_r"), 7.0 * absf(_pitcher.scale.y) / 0.4, Color.WHITE)
	if mode != "game":
		return
	var release := float(_pitch.events["release"])
	var since := _clock - _contact_at
	if _clock < release:
		_fx.draw_circle(_pitcher.bone_point("hand_r"), 3.5, Color.WHITE)
	elif since < 0.0:
		var u := clampf((_clock - release) / FLIGHT, 0.0, 1.0)
		var from := _release_point()
		var at := from.lerp(_crossing, u) + Vector2(0, -_field.size.y * .05 * sin(PI * u))
		var radius := lerpf(3.5, 11.0, u * u)
		var back := from.lerp(_crossing, maxf(0.0, u - 0.08))
		_fx.draw_line(back, at, Color(1, 1, 1, .35), radius * 1.2)
		_fx.draw_circle(at, radius, Color.WHITE)
	elif since < TRACK_SECONDS + TRACK_HOLD:
		var at := _hit_ball(since)
		var tail := _hit_ball(maxf(0.0, since - 0.06))
		var radius := _ball_radius_hit(since)
		_fx.draw_line(tail, at, Color(1, 0.95, 0.7, .6), radius * 1.4)
		_fx.draw_circle(at, radius, Color.WHITE)
	if since >= 0.0 and since < 0.22:
		var k := since / 0.22
		var center := _crossing
		_fx.draw_arc(center, lerpf(14.0, 90.0, k), 0.0, TAU, 40, Color(1, 1, 0.8, 1.0 - k), lerpf(10.0, 2.0, k))
		for spoke in 10:
			var direction := Vector2.from_angle(TAU * spoke / 10.0 + 0.3)
			_fx.draw_line(center + direction * lerpf(10.0, 60.0, k), center + direction * lerpf(40.0, 130.0, k),
				Color(1, 1, 1, 1.0 - k), lerpf(6.0, 1.0, k))


func _release_point() -> Vector2:
	var release := float(_pitch.events["release"])
	var state := _pitch.state_at(release)
	var ghost_hand := _pitcher.bone_point("hand_r")
	if absf(_clock - release) > 0.0001:
		_pitch.pose_state(_pitcher, state)
		ghost_hand = _pitcher.bone_point("hand_r")
		_pitch.apply(_pitcher, _clock)
	return ghost_hand


func _draw_overlay() -> void:
	var font_size := 28
	if mode == "game":
		var since := _clock - _contact_at
		if _frozen > 0.0 or (since >= 0.0 and since < 0.03):
			_overlay.draw_rect(_field, Color(1, 1, 1, 0.28))
	_overlay.draw_rect(Rect2(0, 0, size.x, 70), Color("#0b1626"))
	_overlay.draw_rect(Rect2(0, _field.end.y, size.x, size.y - _field.end.y + 1), Color("#0b1626"))
	var title := "PB-ANIM-002 프로토타입 · %s · %s" % [MODE_LABELS[mode], "1×" if speed >= 1.0 else "0.25×"]
	_overlay.draw_string(FONT, Vector2(14, 44), title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
	if not _phase.is_empty():
		_overlay.draw_string(FONT, Vector2(14, 112), _phase, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1, 0.92, 0.5))
	if mode == "compare":
		for entry in [["기존", 0.25], ["프로토타입", 0.75]]:
			_overlay.draw_string(FONT, Vector2(size.x * entry[1] - 60, 112), entry[0], HORIZONTAL_ALIGNMENT_CENTER, 120, 28, Color.WHITE)
