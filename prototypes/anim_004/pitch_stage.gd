extends Control
## PB-ANIM-004 PoC stage (prototype only; matches and practice never load it, the Android export leaves prototypes/*).
## Every panel lays the field out like the live direct batting screen (stadium 2 at zoom 1.75, the pitcher on its
## mound, the strike zone crossing 14.2 % of the height above the plate), then a panel camera may push in.
##   pitcher    the new 2.5D pitcher close up: arm smear, release flash, the ball's perspective flight and trail
##   game       the live layout: the approved Encore batter (anim_003 mesh rig, swing.json) and the pitcher; the
##              ball leaves the hand at the release and meets the bat at the batter's contact (flight FLIGHT s)
##   compare    the current 3D pitcher (scenes/batting/diamond_actors.tscn, release aligned) | the PoC 2.5D pitcher
##              (temporary parts, its own rig and motion) | the R1 final pitcher (approved art)
##   skins      one motion on four looks: final A, final B (face and glove swapped), each in another team's colours
##   signature  the common pitch | a signature variant (signatures/high_kick.json) on the same rig
## Command line (after --): --mode=pitcher|game|compare|skins|signature --speed=1|0.25 --buttons=0 --fx=0
## --time=<seconds> (frozen wall clock).
## The ball: in the glove until the hand break, in the throwing hand until the release, then flown from exactly that
## point (the driver's release_point(), so the hand-off has no jump). R1: the grip hand has the ball drawn in, so no
## ball sprite is drawn while it is held; the driver's release point is that drawn ball's centre and the flight
## starts at its size; at the release the open hand replaces the grip hand on the same frame.

const MeshRig := preload("res://prototypes/anim_003/mesh_rig.gd")
const SwingDriver := preload("res://prototypes/anim_003/swing_driver.gd")
const PitchDriver := preload("res://prototypes/anim_004/pitch_driver.gd")
const Stadium := preload("res://scripts/ui/stadium_art.gd")
const Timeline := preload("res://scripts/lab/motion_timeline.gd")
const ActorStage := preload("res://scenes/batting/diamond_actors.tscn")
const FONT := preload("res://assets/fonts/diamond_sans_korean.otf")
const IMPACT := preload("res://assets/characters/fx/encore/impact_flash.png")
const DUST := preload("res://assets/characters/fx/encore/dust_cloud.png")
const RIG := "res://prototypes/anim_004/rig_pitcher.json"
const MOTION := "res://prototypes/anim_004/pitch.json"
## The PoC pitcher (temporary parts on the PoC skeleton and motion), kept for the comparison.
const RIG_POC := "res://prototypes/anim_004/rig_pitcher_poc.json"
const MOTION_POC := "res://prototypes/anim_004/pitch_poc.json"
const LOOK := "final_a"
const LOOK_POC := "pitcher_a"
const SIGNATURE := "res://prototypes/anim_004/signatures/high_kick.json"
const SKINS := "res://prototypes/anim_004/skins/"
const BALL := "res://prototypes/anim_004/skins/ball.png"
const BATTER_RIG := "res://prototypes/anim_003/rig_back.json"
const SWING := "res://prototypes/anim_003/swing.json"
const BATTER_SKIN := "encore_r2"
const MODES := ["pitcher", "game", "compare", "skins", "signature"]
const MODE_LABELS := {"pitcher": "최종 투수", "game": "앙코르 타자 + 투수", "compare": "3D · POC · 최종",
	"skins": "외형 교체", "signature": "시그니처 재사용"}
## Live direct batting venue (scripts/ui/batting_screen.gd LIVE_STADIUM / LIVE_ZOOM).
const LIVE_STADIUM := 2
const LIVE_ZOOM := 1.75
## The pitcher's height on screen at the set, as a share of the field height: the live 3D pitcher's (cap to shoe,
## 0.249 of a 720x1280 field; prototypes/anim_004/measure_3d_height.gd).
const PITCHER_HEIGHT := 0.249
## Rig units from the ground to the cap top in the set pose.
const PITCHER_UNITS := 455.0
## The batter's height share (scripts/ui/characters/direct_batter.gd style height) and Encore's rig height.
const BATTER_HEIGHT := 0.36
const BATTER_UNITS := 470.0
## Ball flight: seconds from release to the crossing; depth of the release (m) and the camera's distance to the
## crossing plane (m) for the perspective growth (a little flattened for game readability); ball radius in pitcher rig
## units (in the hand) and batter rig units (the hit).
const FLIGHT := 0.42
const DEPTH := 18.0
const EYE := 4.0
## Share of a plain linear path mixed into the perspective one (the ball reads as fast from the first frames).
const LINEAR_MIX := 0.25
const BALL_UNITS := 10.0
const BALL_BATTER_UNITS := 9.0
## Ball radius at the crossing as a share of the field height (the live screen's, batting_field.gd _draw_flight).
const BALL_END := 0.020
const TRAIL := [0.012, 0.024, 0.036, 0.05, 0.065]
const SMEAR_SAMPLES := 9
const SMEAR_STEP := 0.008
const TAIL := 0.4
const RELEASE_3D := 0.96
## Team colour previews (main, accent).
const TEAMS := [[Color("#22304e"), Color("#fac642")], [Color("#b3202e"), Color("#f4f4f8")],
	[Color("#1d6b45"), Color("#f2d16b")]]

var mode := "pitcher"
var speed := 1.0
var buttons := true
var paused := false
var fixed_time := -1.0
var fx := true

var rig_data: Dictionary = {}
var batter_rig: Dictionary = {}
var driver: PitchDriver
var signature_driver: PitchDriver
var poc_rig: Dictionary = {}
var poc_driver: PitchDriver
var batter_driver: SwingDriver
var _ball_texture: Texture2D
var _clock := 0.0
var _wall := 0.0
var _panels: Array = []
var _hud: Control
var _buttons: Dictionary = {}
var _phases: Array = []


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=")
		if pair.size() != 2:
			continue
		match pair[0]:
			"mode":
				mode = pair[1] if pair[1] in MODES else mode
			"speed":
				speed = float(pair[1])
			"buttons":
				buttons = pair[1] != "0"
			"time":
				fixed_time = float(pair[1])
			"fx":
				fx = pair[1] != "0"
	rig_data = JSON.parse_string(FileAccess.get_file_as_string(RIG))
	var motion := PitchDriver.load_motion(MOTION)
	driver = PitchDriver.new(rig_data, motion)
	signature_driver = PitchDriver.new(rig_data, PitchDriver.load_motion(SIGNATURE))
	poc_rig = JSON.parse_string(FileAccess.get_file_as_string(RIG_POC))
	poc_driver = PitchDriver.new(poc_rig, PitchDriver.load_motion(MOTION_POC))
	_phases = motion.get("phases", [])
	batter_rig = JSON.parse_string(FileAccess.get_file_as_string(BATTER_RIG))
	batter_driver = SwingDriver.new(batter_rig, JSON.parse_string(FileAccess.get_file_as_string(SWING)))
	_ball_texture = ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(BALL)))
	resized.connect(_open.bind(""))
	_open(mode)


## Seconds of one loop: the longest pitch shown, the flight and a short tail.
func cycle_length() -> float:
	var length := driver.length
	if mode == "signature":
		length = maxf(length, signature_driver.length)
	return length + TAIL


## The batter's clock against the pitch clock: its contact lands when the ball reaches the crossing.
func batter_time(pitch_time: float) -> float:
	return pitch_time - (driver.event("release") + FLIGHT - batter_driver.event("contact"))


func _open(id: String) -> void:
	if id != "":
		mode = id
	for panel in _panels:
		panel["clip"].queue_free()
	_panels.clear()
	if is_instance_valid(_hud):
		_hud.queue_free()
	var top := _top()
	var area := Rect2(0, top, size.x, maxf(100.0, size.y - top - _bottom()))
	match mode:
		"game":
			_panels.append(_make_panel(area, "", {"batter": true, "zoom": 1.0}))
		"compare":
			var w := area.size.x / 3.0
			_panels.append(_make_panel(Rect2(area.position, Vector2(w, area.size.y)), "Build 26 3D",
				{"three_d": true, "zoom": 1.5}))
			_panels.append(_make_panel(Rect2(area.position + Vector2(w, 0), Vector2(w, area.size.y)),
				"POC 임시 부품", {"zoom": 1.5, "poc": true}))
			_panels.append(_make_panel(Rect2(area.position + Vector2(w * 2.0, 0), Vector2(w, area.size.y)),
				"R1 최종 원화", {"zoom": 1.5}))
		"skins":
			var half := area.size / 2.0
			var looks := [["final_a", -1, "A (얼굴 A · 글러브 A)"], ["final_b", -1, "B (얼굴 B · 글러브 B)"],
				["final_a", 1, "A · 다른 구단 색"], ["final_b", 2, "B · 다른 구단 색"]]
			for i in looks.size():
				var cell := Vector2(half.x * (i % 2), half.y * (i / 2))
				_panels.append(_make_panel(Rect2(area.position + cell, half), looks[i][2],
					{"skin": looks[i][0], "team": looks[i][1], "zoom": 2.4}))
		"signature":
			var w2 := area.size.x / 2.0
			_panels.append(_make_panel(Rect2(area.position, Vector2(w2, area.size.y)), "공통 투구", {"zoom": 2.2}))
			_panels.append(_make_panel(Rect2(area.position + Vector2(w2, 0), Vector2(w2, area.size.y)),
				"시그니처 예시 (하이킥)", {"zoom": 2.2, "signature": true}))
		_:
			_panels.append(_make_panel(area, "", {"zoom": 2.0}))
	_build_hud()
	_update()


## One panel: the live field layout in panel pixels (`field`), seen through a camera that pushes in on the mound.
func _make_panel(rect: Rect2, label: String, options: Dictionary) -> Dictionary:
	var clip := Control.new()
	clip.clip_contents = true
	clip.position = rect.position
	clip.size = rect.size
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(clip)
	move_child(clip, 0)
	var camera := Node2D.new()
	clip.add_child(camera)
	var field := rect.size
	var art := Stadium.cover(field, LIVE_STADIUM, LIVE_ZOOM)
	var mound := Stadium.point(art, Stadium.MOUNDS[LIVE_STADIUM])
	var plate := Stadium.point(art, Stadium.PLATES[LIVE_STADIUM])
	var crossing := plate - Vector2(0, field.y * 0.142)
	var backdrop := Node2D.new()
	backdrop.z_index = -100
	camera.add_child(backdrop)
	backdrop.draw.connect(func() -> void:
		backdrop.draw_texture_rect(Stadium.TEXTURES[LIVE_STADIUM], art, false))
	var panel := {"rect": rect, "clip": clip, "camera": camera, "field": field, "mound": mound, "crossing": crossing,
		"label": label, "zoom": float(options.get("zoom", 1.0)), "three_d": options.get("three_d", false),
		"driver": poc_driver if options.get("poc", false) else (signature_driver if options.get("signature", false) else driver)}
	var unit := field.y * PITCHER_HEIGHT / PITCHER_UNITS
	panel["unit"] = unit
	if panel["three_d"]:
		var actors: SubViewport = ActorStage.instantiate()
		clip.add_child(actors)
		actors.show_batter(false)
		actors.size = Vector2i((field * minf(panel["zoom"], 1800.0 / maxf(field.x, field.y))).round())
		actors.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		actors.arrange(field, mound, crossing)
		var view := Sprite2D.new()
		view.texture = actors.get_texture()
		view.centered = false
		view.scale = field / Vector2(actors.size)
		camera.add_child(view)
		panel["actors"] = actors
		panel["release_px"] = actors.screen_point(actors.release_anchor)
	else:
		var holder := Node2D.new()
		holder.position = mound
		holder.scale = Vector2(unit, unit)
		camera.add_child(holder)
		var shadow := Node2D.new()
		shadow.z_index = -50
		holder.add_child(shadow)
		shadow.draw.connect(func() -> void:
			shadow.draw_set_transform(Vector2(10, 4), 0.0, Vector2(1.0, 0.2))
			shadow.draw_circle(Vector2.ZERO, 90.0, Color(0, 0, 0, 0.3)))
		var rig := MeshRig.new()
		rig.skins_dir = SKINS
		holder.add_child(rig)
		var poc: bool = options.get("poc", false)
		rig.setup(poc_rig if poc else rig_data, str(options.get("skin", LOOK_POC if poc else LOOK)))
		var team := int(options.get("team", -1))
		if team >= 0:
			rig.set_team(TEAMS[team][0], TEAMS[team][1])
		# The drawn ball (R1 grip hand): the release point is its centre and the flight starts at its size.
		var d0: PitchDriver = panel["driver"]
		panel["drawn_ball"] = rig.ball_offset() != Vector2.INF
		if panel["drawn_ball"]:
			d0.ball_offset = rig.ball_offset()
		panel["ball_units"] = rig.ball_radius() if rig.ball_radius() > 0.0 else BALL_UNITS
		panel["ball_tex"] = _ball_texture
		if rig.skin.has("ball"):
			panel["ball_tex"] = ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(
				SKINS + str(rig.skin["ball"]["texture"]))))
		var ball := Sprite2D.new()
		ball.texture = panel["ball_tex"]
		ball.scale = Vector2.ONE * float(panel["ball_units"]) * 2.0 / (panel["ball_tex"] as Texture2D).get_width()
		holder.add_child(ball)
		var smear := Node2D.new()
		holder.add_child(smear)
		smear.draw.connect(_draw_smear.bind(panel))
		panel["holder"] = holder
		panel["rig"] = rig
		panel["ball"] = ball
		panel["smear"] = smear
		var d: PitchDriver = panel["driver"]
		panel["release_px"] = holder.transform * d.release_point()
		panel["release_scale"] = float(d.solve(d.state_at(d.event("release")))["scale"])
	if options.get("batter", false):
		var b_unit := field.y * BATTER_HEIGHT / BATTER_UNITS
		var b_holder := Node2D.new()
		b_holder.scale = Vector2(b_unit, b_unit)
		camera.add_child(b_holder)
		var batter := MeshRig.new()
		b_holder.add_child(batter)
		batter.setup(batter_rig, BATTER_SKIN)
		var contact_pose := batter_driver.solve(batter_driver.state_at(batter_driver.event("contact")))
		var sweet := batter.prop_point(contact_pose["prop"], "sweet_px")
		b_holder.position = crossing - sweet * b_unit
		b_holder.z_index = 20
		panel["batter"] = batter
		panel["batter_holder"] = b_holder
		panel["batter_unit"] = b_unit
	var effects := Node2D.new()
	effects.z_index = 60
	camera.add_child(effects)
	effects.draw.connect(_draw_fx.bind(panel))
	panel["fx"] = effects
	if label != "":
		var title := Label.new()
		title.text = label
		title.add_theme_font_override("font", FONT)
		title.add_theme_font_size_override("font_size", 24)
		title.add_theme_color_override("font_color", Color.WHITE)
		title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		title.add_theme_constant_override("outline_size", 8)
		title.position = Vector2(14, 8)
		clip.add_child(title)
	return panel


func _process(delta: float) -> void:
	if fixed_time >= 0.0:
		_clock = fixed_time
	elif not paused:
		_clock += delta * speed
	_update()


func _update() -> void:
	_wall = fposmod(_clock, cycle_length()) if fixed_time < 0.0 else _clock
	for panel in _panels:
		_update_panel(panel)
	if is_instance_valid(_hud):
		_hud.queue_redraw()


func _update_panel(panel: Dictionary) -> void:
	var t := _wall
	var d: PitchDriver = panel["driver"]
	if panel["three_d"]:
		var actors: SubViewport = panel["actors"]
		actors.animate(clampf(t - d.event("release") + RELEASE_3D, 0.0, Timeline.DURATION), 0.0)
	else:
		var pose := d.pose_at(t)
		panel["pose"] = pose
		panel["rig"].apply(pose)
		var ball: Sprite2D = panel["ball"]
		var held: Dictionary = pose["ball"]
		ball.visible = held["state"] == "hand" and not panel["drawn_ball"]
		if ball.visible:
			ball.position = held["at"]
			ball.scale = Vector2.ONE * float(panel["ball_units"]) * 2.0 / (panel["ball_tex"] as Texture2D).get_width() \
				* float(pose.get("scale", 1.0))
			ball.z_index = int(pose["layers"].get("arm_r", 6)) + 3
		panel["smear"].z_index = int(pose["layers"].get("arm_r", 6)) - 1
		panel["smear"].queue_redraw()
	if panel.has("batter"):
		panel["batter"].apply(batter_driver.pose_at(batter_time(t)))
	# Camera: pushed in on the pitcher (zoom), easing a little closer through the drive; none in the game view.
	var zoom := float(panel["zoom"])
	var field: Vector2 = panel["field"]
	var focus: Vector2 = panel["mound"] + Vector2(0, -PITCHER_UNITS * 0.45 * float(panel["unit"]))
	var camera: Node2D = panel["camera"]
	if zoom > 1.0:
		var push := 1.0 + 0.06 * smoothstep(0.5, d.event("release"), t) * (1.0 - smoothstep(d.event("finish"),
			d.event("finish") + 0.8, t))
		var z := zoom * push
		var screen_focus := Vector2(field.x * 0.5, field.y * 0.52)
		camera.transform = Transform2D(0.0, Vector2(z, z), 0.0, screen_focus - focus * z)
	else:
		camera.transform = Transform2D.IDENTITY
	panel["fx"].queue_redraw()


## The flying ball at pitch time t in field pixels: {"at", "radius", "u"} (u 0 at release, 1 at the crossing).
func ball_at(panel: Dictionary, t: float) -> Dictionary:
	var d: PitchDriver = panel["driver"]
	var u := (t - d.event("release")) / FLIGHT
	var g := _depth_share(u)
	var start: Vector2 = panel["release_px"]
	var end: Vector2 = panel["crossing"]
	var r0 := float(panel.get("ball_units", BALL_UNITS)) * float(panel["unit"]) * float(panel.get("release_scale", 1.0))
	var r1 := BALL_END * float(panel["field"].y)
	# A slight rise and fall over the flight (screen pixels shrink with distance, so it is scaled by the radius).
	var arc := -4.0 * g * (1.0 - g) * 26.0 * float(panel["unit"]) * 4.0
	return {"at": start.lerp(end, g) + Vector2(0, arc), "radius": lerpf(r0, r1, g), "u": u}


## Share of the screen path covered when the ball has flown share u of the depth (perspective: slow far away,
## rushing at the end).
static func _depth_share(u: float) -> float:
	var z := DEPTH * (1.0 - u)
	var k := 1.0 / (z + EYE)
	var k0 := 1.0 / (DEPTH + EYE)
	var k1 := 1.0 / EYE
	return lerpf((k - k0) / (k1 - k0), u, LINEAR_MIX)


func field_unit_batter(panel: Dictionary) -> float:
	return float(panel["field"].y) * BATTER_HEIGHT / BATTER_UNITS


## The arm smear: the throwing hand's path over the last few hundredths of a second, as a tapering ribbon.
func _draw_smear(panel: Dictionary) -> void:
	var node: Node2D = panel["smear"]
	var d: PitchDriver = panel["driver"]
	var t := _wall
	if not fx or t < d.event("plant") - 0.04 or t > d.event("release") + 0.12:
		return
	var points := []
	for i in SMEAR_SAMPLES:
		points.append(d.hand_at(t - SMEAR_STEP * i))
	var speed_now: float = (points[0] as Vector2).distance_to(points[1]) / SMEAR_STEP
	var strength := clampf((speed_now - 900.0) / 1800.0, 0.0, 1.0)
	if strength <= 0.0:
		return
	for i in SMEAR_SAMPLES - 1:
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var dir := (b - a).normalized() if a.distance_to(b) > 0.01 else Vector2.RIGHT
		var n := Vector2(-dir.y, dir.x)
		var w0 := lerpf(13.0, 2.0, float(i) / SMEAR_SAMPLES)
		var w1 := lerpf(13.0, 2.0, float(i + 1) / SMEAR_SAMPLES)
		var alpha := 0.6 * strength * (1.0 - float(i) / SMEAR_SAMPLES)
		node.draw_colored_polygon(PackedVector2Array([a + n * w0, a - n * w0, b - n * w1, b + n * w1]),
			Color(1.0, 1.0, 1.0, alpha))


## The ball in flight with its trail, the release flash, the plant dust and (game view) the hit.
func _draw_fx(panel: Dictionary) -> void:
	var node: Node2D = panel["fx"]
	var d: PitchDriver = panel["driver"]
	var t := _wall
	var release := d.event("release")
	if not panel["three_d"] and fx:
		var holder: Node2D = panel["holder"]
		var plant_foot: Vector2 = holder.transform * (d.state_at(d.event("plant"), ["foot_l"])["foot_l"] as Vector2)
		_draw_dust(node, t - d.event("plant"), plant_foot, float(panel["unit"]) * 0.9)
	var since := t - release
	if since < 0.0:
		return
	var hit := panel.has("batter")
	var stop_u := 1.0 if hit else 1.35
	var now := ball_at(panel, t)
	if fx and since < 0.14:
		var k := since / 0.14
		var at: Vector2 = panel["release_px"]
		var ring := lerpf(10.0, 48.0, 1.0 - pow(1.0 - k, 2.0)) * float(panel["unit"])
		node.draw_arc(at, ring, 0.0, TAU, 32, Color(1, 1, 1, 0.85 * (1.0 - k)), maxf(1.0, 6.0 * float(panel["unit"])
			* (1.0 - k)), true)
		for i in 8:
			var dir := Vector2.from_angle(TAU * i / 8.0 + 0.3)
			node.draw_line(at + dir * ring * 1.1, at + dir * ring * 1.6, Color(1, 0.95, 0.8, 0.8 * (1.0 - k)),
				maxf(1.0, 4.0 * float(panel["unit"])))
	if float(now["u"]) <= stop_u:
		if fx:
			var last: Vector2 = now["at"]
			for i in TRAIL.size():
				var back := ball_at(panel, maxf(release, t - float(TRAIL[i])))
				var w := float(back["radius"]) * lerpf(1.4, 0.3, float(i) / TRAIL.size())
				node.draw_line(last, back["at"], Color(1, 1, 1, 0.42 * (1.0 - float(i) / TRAIL.size())), w * 2.0)
				last = back["at"]
		var r: float = now["radius"]
		var ground: Vector2 = (panel["mound"] as Vector2).lerp(panel["crossing"] + Vector2(0, float(panel["field"].y) * 0.142),
			_depth_share(float(now["u"])))
		node.draw_set_transform(Vector2(now["at"].x, ground.y), 0.0, Vector2(1.0, 0.27))
		node.draw_circle(Vector2.ZERO, r * 1.3, Color(0, 0, 0, 0.25))
		var tex: Texture2D = panel.get("ball_tex", _ball_texture)
		node.draw_set_transform(now["at"], since * 40.0, Vector2.ONE * r * 2.0 / tex.get_width())
		node.draw_texture(tex, -tex.get_size() * 0.5)
		node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif hit and fx:
		var after := (float(now["u"]) - 1.0) * FLIGHT
		var c: Vector2 = panel["crossing"]
		var unit_b := field_unit_batter(panel)
		if after < 0.45:
			var k2 := after / 0.45
			var pop := lerpf(0.4, 1.2, minf(1.0, k2 * 3.0)) * unit_b * 4.0
			node.draw_set_transform(c, after * 2.0, Vector2(pop, pop))
			node.draw_texture(IMPACT, -IMPACT.get_size() * 0.5, Color(1, 1, 1, clampf(1.3 - k2 * 2.2, 0.0, 1.0)))
			node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if after < 0.8:
			var v := after / 0.8
			var to := c + Vector2(-260.0, -520.0) * unit_b * 2.2
			var head := c.lerp(to, 1.0 - pow(1.0 - v, 2.0))
			node.draw_circle(head, lerpf(BALL_BATTER_UNITS * unit_b, 2.0, v), Color.WHITE)


func _draw_dust(node: Node2D, age: float, at: Vector2, size_k: float) -> void:
	if age < 0.0 or age > 0.5:
		return
	var k := age / 0.5
	var grow := lerpf(0.4, 1.2, 1.0 - pow(1.0 - k, 2.0)) * size_k
	node.draw_set_transform(at, 0.0, Vector2(grow, grow))
	node.draw_texture(DUST, -DUST.get_size() * Vector2(0.5, 0.8), Color(1, 1, 1, 0.85 * (1.0 - k)))
	node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _build_hud() -> void:
	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)
	_hud.draw.connect(_draw_hud)
	_buttons.clear()
	if not buttons:
		return
	var row := HFlowContainer.new()
	row.position = Vector2(12, size.y - _bottom() + 6.0)
	row.size = Vector2(size.x - 24.0, _bottom() - 44.0)
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 4)
	_hud.add_child(row)
	for id in MODES:
		_add_button(row, id, MODE_LABELS[id], _open.bind(id))
	_add_button(row, "1x", "1×", func() -> void: speed = 1.0)
	_add_button(row, "025x", "0.25×", func() -> void: speed = 0.25)
	_add_button(row, "pause", "일시 정지", func() -> void: paused = not paused)
	for id in MODES:
		_buttons[id].disabled = id == mode


func _add_button(row: Container, id: String, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.add_theme_font_override("font", FONT)
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(action)
	row.add_child(button)
	_buttons[id] = button


func _top() -> float:
	return 64.0 if size.x >= 1100.0 else 110.0


func _bottom() -> float:
	return (150.0 if size.x < 1100.0 else 110.0) if buttons else 48.0


func _draw_hud() -> void:
	var title := "PB-ANIM-004 · %s · %s×" % [MODE_LABELS[mode], ("%.2f" % speed).trim_suffix("0").trim_suffix(".0")]
	var top := _top()
	_hud.draw_rect(Rect2(0, 0, size.x, top - 4.0), Color(0.03, 0.05, 0.12, 0.92))
	_hud.draw_string(FONT, Vector2(16, 40), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)
	var row := top - 60.0
	var current := ""
	for phase in _phases:
		if _wall >= float(phase[0]):
			current = phase[1]
	# Phase strip (right-aligned); on a narrow screen the smaller type, and the lit phase alone if it still overflows.
	var font_size := 18 if size.x >= 1100.0 else 15
	var total := 0.0
	for phase in _phases:
		total += FONT.get_string_size(phase[1], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 14.0
	var shown := _phases if total <= size.x - 24.0 else _phases.filter(func(p: Array) -> bool: return p[1] == current)
	var x := size.x - 12.0
	for i in range(shown.size() - 1, -1, -1):
		var name: String = shown[i][1]
		var w := FONT.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 14.0
		x -= w
		var lit := name == current
		_hud.draw_rect(Rect2(x, row + 14, w - 3, 32), Color(1.0, 0.78, 0.2) if lit else Color(1, 1, 1, 0.12))
		_hud.draw_string(FONT, Vector2(x + 6, row + 36), name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			Color(0.1, 0.08, 0.05) if lit else Color(1, 1, 1, 0.75))
	var bar_y := size.y - _bottom()
	_hud.draw_rect(Rect2(0, bar_y, size.x, size.y - bar_y), Color(0.03, 0.05, 0.12, 0.92))
	var status := "투구 %.3f초 · 릴리스 %.2f초 · 비행 %.2f초" % [_wall, driver.event("release"), FLIGHT]
	_hud.draw_string(FONT, Vector2(16, size.y - 16), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.8))
