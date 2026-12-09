extends Control
## PB-ANIM-003 PoC stage (prototype only; matches and practice never load it, Android export leaves prototypes/*).
##   poc      the mesh rig swing, close camera, with smear, hit stop, impact and ball.
##   compare  Build 26 clip | R1 parts (skins/encore) | R2 final Encore (skins/encore_r2), contact at the same moment.
##   skins    the same driver pose on the final Encore, on Encore in another team's colours (mask atlas) and on a
##            temporary generic player.
## R2: at contact the cello shudders for a moment (angle wobble decaying over ~0.2 s, scaled by the result's burst),
## and the fists, drawn around the handle, shudder with it.
## Command line (after --): --mode=poc|compare|skins --speed=1|0.25 --buttons=0 --fx=0 (no flash, burst or ball, for pose
## sheets) --time=<seconds> (frozen clock) --result=whiff|foul|hit|perfect|homerun|signature --haptics=0
## --context=direct|practice|auto.
## R1: the batting result (decided elsewhere; here picked by hand) sets the hit stop, shake, flash, burst and the
## haptic pulse from impact_feedback.json, all started on the same frame: the first frame whose clock reaches
## contact. Past cello poses for the smear and ghosts are sampled once per frame from the driver's prop_at().

const MeshRig := preload("res://prototypes/anim_003/mesh_rig.gd")
const Driver := preload("res://prototypes/anim_003/swing_driver.gd")
const OldRig := preload("res://scripts/ui/characters/ball_player_rig.gd")
const Proto := preload("res://prototypes/anim_002/proto_motion.gd")
const Palette := preload("res://scripts/ui/match/team_palette.gd")
const Stadium := preload("res://scripts/ui/stadium_art.gd")
const Haptics := preload("res://prototypes/anim_003/haptic_feedback.gd")
const FEEDBACK := "res://prototypes/anim_003/impact_feedback.json"
const FONT := preload("res://assets/fonts/diamond_sans_korean.otf")
const IMPACT := preload("res://assets/characters/fx/encore/impact_flash.png")
const RING := preload("res://assets/characters/fx/encore/note_ring.png")
const DUST := preload("res://assets/characters/fx/encore/dust_cloud.png")
const RIG := "res://prototypes/anim_003/rig_back.json"
const SWING := "res://prototypes/anim_003/swing.json"
const OLD_CONTACT := {"b26": 0.42}
const TAIL := 0.55
const MODES := ["poc", "compare", "skins"]
const MODE_LABELS := {"poc": "최종 앙코르", "compare": "Build 26 · R1 · R2 최종", "skins": "외형 교체"}
## The final Encore skin (PB-ANIM-003-R2, approved part sheets) and the R1 skin it replaces.
const SKIN := "encore_r2"
const SKIN_R1 := "encore"
const SMEAR_SAMPLES := 9
const SMEAR_STEP := 0.007
const RESULTS := ["whiff", "foul", "hit", "perfect", "homerun", "signature"]
const CONTEXTS := {"direct": "직접 타격", "practice": "연습", "auto": "자동 경기"}
## Team colours for the mask preview panel (a red club with silver trim).
const TEAM_MAIN := Color("#b3202c")
const TEAM_ACCENT := Color("#d9dde6")
## Contact shudder of the cello: peak degrees, frequency (rad/s) and decay (1/s).
const SHUDDER := [3.2, 95.0, 16.0]
## Older cello samples drawn as ghost copies (indices into the per-frame trail).
const GHOSTS := [1, 3, 5]

var mode := "poc"
var speed := 1.0
var buttons := true
var paused := false
var fixed_time := -1.0
var fx := true
var result := "perfect"
var haptics: Haptics
var feedback: Dictionary = {}

var rig_data: Dictionary = {}
var driver: Driver
var _clock := 0.0
var _panels: Array = []
var _contact := 0.0
var _contact_point := Vector2.ZERO
var _plant := 0.0
var _phases: Array = []
var _hud: Control
var _buttons: Dictionary = {}
var _pose: Dictionary = {}
var _motion := 0.0
var _wall := 0.0
var _prev_clock := -1.0
var _trail: Array = []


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
			"result":
				result = pair[1] if pair[1] in RESULTS else result
			"haptics", "context":
				pass
	feedback = JSON.parse_string(FileAccess.get_file_as_string(FEEDBACK))
	haptics = Haptics.new()
	haptics.configure(feedback)
	add_child(haptics)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--haptics="):
			haptics.enabled = arg.ends_with("1")
		elif arg.begins_with("--context=") and CONTEXTS.has(arg.trim_prefix("--context=")):
			haptics.set_context(arg.trim_prefix("--context="))
	rig_data = JSON.parse_string(FileAccess.get_file_as_string(RIG))
	var motion: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SWING))
	driver = Driver.new(rig_data, motion)
	_phases = motion.get("phases", [])
	_contact = driver.event("contact")
	_plant = driver.event("plant")
	resized.connect(_open.bind(""))
	_open(mode)


## The feedback row of the chosen result (impact_feedback.json).
func impact() -> Dictionary:
	return feedback["results"][result]


func hit_stop() -> float:
	return float(impact()["hit_stop"])


## Wall-clock seconds in one cycle -> motion seconds (the clock holds for the hit stop at contact).
func motion_time(wall: float) -> float:
	if wall < _contact:
		return wall
	if wall < _contact + hit_stop():
		return _contact
	return wall - hit_stop()


func cycle_length() -> float:
	return driver.length + hit_stop() + TAIL


func _open(id: String) -> void:
	if id != "":
		mode = id
	for panel in _panels:
		panel["clip"].queue_free()
	_panels.clear()
	if is_instance_valid(_hud):
		_hud.queue_free()
	var top := _top()
	var bottom := _bottom()
	var area := Rect2(0, top, size.x, maxf(100.0, size.y - top - bottom))
	match mode:
		"compare":
			var w := area.size.x / 3.0
			_panels.append(_make_panel("b26", Rect2(area.position, Vector2(w, area.size.y)), "Build 26 (현행 클립)", ""))
			_panels.append(_make_panel("poc", Rect2(area.position + Vector2(w, 0), Vector2(w, area.size.y)),
				"R1 부품 (B01 절단)", SKIN_R1))
			_panels.append(_make_panel("poc", Rect2(area.position + Vector2(w * 2, 0), Vector2(w, area.size.y)),
				"R2 최종 (승인 원화)", SKIN))
		"skins":
			var w2 := area.size.x / 3.0
			_panels.append(_make_panel("poc", Rect2(area.position, Vector2(w2, area.size.y)), "앙코르 (최종)", SKIN))
			var team := _make_panel("poc", Rect2(area.position + Vector2(w2, 0), Vector2(w2, area.size.y)),
				"구단 색 마스크 예시", SKIN)
			team["rig"].set_team(TEAM_MAIN, TEAM_ACCENT)
			_panels.append(team)
			_panels.append(_make_panel("poc", Rect2(area.position + Vector2(w2 * 2, 0), Vector2(w2, area.size.y)),
				"임시 일반 선수 (같은 동작 데이터)", "generic"))
		_:
			_panels.append(_make_panel("poc", area, "", SKIN))
	_build_hud()
	_update()


func _make_panel(kind: String, rect: Rect2, label: String, skin: String) -> Dictionary:
	var clip := Control.new()
	clip.clip_contents = true
	clip.position = rect.position
	clip.size = rect.size
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(clip)
	move_child(clip, 0)
	var shaker := Node2D.new()
	clip.add_child(shaker)
	var backdrop := Node2D.new()
	backdrop.z_index = -100
	shaker.add_child(backdrop)
	var art := Stadium.cover(rect.size, 2, 2.4)
	backdrop.draw.connect(func() -> void:
		backdrop.draw_texture_rect(Stadium.TEXTURES[2], art, false, Color(0.82, 0.84, 0.9))
		backdrop.draw_rect(Rect2(Vector2.ZERO, rect.size), Color(0.02, 0.03, 0.08, 0.28)))
	var world := Node2D.new()
	shaker.add_child(world)
	# Pixels per rig unit: the swing's full height (cello over the head at the coil, about 660 units) fits.
	# The body spans about -220 (hair) to +330 (cello tip at contact) units across.
	var unit := minf(rect.size.y / 700.0, rect.size.x / 620.0)
	var origin := Vector2(rect.size.x * 0.5 - 55.0 * unit, rect.size.y - 34.0 * unit)
	world.position = origin
	world.scale = Vector2(unit, unit)
	var panel := {"kind": kind, "rect": rect, "clip": clip, "shaker": shaker, "world": world, "unit": unit,
		"origin": origin, "label": label}
	var shadow := Node2D.new()
	shadow.z_index = -50
	world.add_child(shadow)
	shadow.draw.connect(func() -> void:
		shadow.draw_set_transform(Vector2(-26, 0), 0.0, Vector2(1.0, 0.22))
		shadow.draw_circle(Vector2.ZERO, 150.0, Color(0, 0, 0, 0.28)))
	match kind:
		"poc":
			var rig := MeshRig.new()
			world.add_child(rig)
			rig.setup(rig_data, skin)
			panel["rig"] = rig
			var smear := Node2D.new()
			rig.add_child(smear)
			smear.draw.connect(_draw_smear.bind(panel))
			panel["smear"] = smear
			var fx := Node2D.new()
			fx.z_index = 40
			world.add_child(fx)
			fx.draw.connect(_draw_fx.bind(panel))
			panel["fx"] = fx
			var flash := ColorRect.new()
			flash.size = rect.size
			flash.color = Color(1, 1, 1, 0)
			flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
			clip.add_child(flash)
			panel["flash"] = flash
			if _contact_point == Vector2.ZERO:
				_contact_point = rig.prop_point(driver.solve(driver.state_at(_contact))["prop"], "sweet_px")
		_:
			var old := OldRig.new()
			world.add_child(old)
			var kit := Palette.kit(Color("#1f3f8f"), Color("#f2f2f2"))
			old.setup("batter", "encore", kit, "close")
			Proto.prepare(old)
			old.place(Vector2(-10, 0), 500.0)
			panel["rig"] = old
	if label != "":
		var title := Label.new()
		title.text = label
		title.add_theme_font_override("font", FONT)
		title.add_theme_font_size_override("font_size", 26)
		title.add_theme_color_override("font_color", Color.WHITE)
		title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		title.add_theme_constant_override("outline_size", 8)
		title.position = Vector2(16, 10)
		clip.add_child(title)
	return panel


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
	for id in RESULTS:
		_add_button(row, id, feedback["results"][id]["label"], _pick_result.bind(id))
	_add_button(row, "haptics", "", func() -> void:
		haptics.enabled = not haptics.enabled
		_refresh_buttons())
	_add_button(row, "context", "", func() -> void:
		var keys := CONTEXTS.keys()
		haptics.set_context(keys[(keys.find(haptics.context) + 1) % keys.size()])
		_refresh_buttons())
	_refresh_buttons()


func _pick_result(id: String) -> void:
	result = id
	_refresh_buttons()


func _refresh_buttons() -> void:
	if _buttons.is_empty():
		return
	for id in MODES:
		_buttons[id].disabled = id == mode
	for id in RESULTS:
		_buttons[id].disabled = id == result
	_buttons["haptics"].text = "진동 " + ("ON" if haptics.enabled else "OFF")
	_buttons["context"].text = "화면: " + CONTEXTS[haptics.context]


func _bottom() -> float:
	return (180.0 if size.x < 1100.0 else 136.0) if buttons else 48.0


func _add_button(row: Container, id: String, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.add_theme_font_override("font", FONT)
	button.add_theme_font_size_override("font_size", 18 if size.x < 1100.0 else 20)
	button.pressed.connect(action)
	row.add_child(button)
	_buttons[id] = button


func _process(delta: float) -> void:
	if fixed_time >= 0.0:
		_clock = fixed_time
	elif not paused:
		_clock += delta * speed
	_update()


func _update() -> void:
	_wall = fposmod(_clock, cycle_length()) if fixed_time < 0.0 else _clock
	_motion = motion_time(_wall)
	_pose = driver.pose_at(_motion)
	var since := _wall - _contact
	_shudder(since)
	_sync_contact()
	_prev_clock = _clock
	# Past cello poses for the smear and the ghosts: one cheap sample per step, shared by every panel.
	_trail.clear()
	for i in SMEAR_SAMPLES:
		_trail.append(driver.prop_at(_motion - SMEAR_STEP * i))
	for panel in _panels:
		match str(panel["kind"]):
			"poc":
				_update_poc(panel, since)
			"b26":
				panel["rig"].pose("back/bat_swing", clampf(_wall - (_contact - OLD_CONTACT["b26"]), 0.0, 1.4))
	if is_instance_valid(_hud):
		_hud.queue_redraw()


## The cello's contact shudder (from the end of the hit stop; none on a whiff): its axis rocks a few degrees.
func _shudder(since: float) -> void:
	var burst := float(impact()["burst"])
	var age := since - hit_stop()
	if burst <= 0.0 or age < 0.0 or age > 0.3:
		return
	var angle := deg_to_rad(SHUDDER[0]) * burst * sin(age * SHUDDER[1]) * exp(-age * SHUDDER[2])
	var prop: Dictionary = _pose["prop"].duplicate()
	prop["axis"] = (prop["axis"] as Vector2).rotated(angle)
	prop["angle"] = float(prop["angle"]) + angle
	_pose["prop"] = prop


## Starts the contact feedback once, on the first frame whose clock reaches contact: haptic pulse now; the hit
## stop, flash, shake and burst all count from the same contact time (since = wall - contact).
func _sync_contact() -> void:
	var cycle := cycle_length()
	var now := _clock
	var before := _prev_clock
	if before < 0.0 or now < before:
		return
	var index := floori(now / cycle) if fixed_time < 0.0 else 0
	var hit_at := index * cycle + _contact if fixed_time < 0.0 else _contact
	if before < hit_at and now >= hit_at:
		haptics.play(result, "swing%d" % index)


func _update_poc(panel: Dictionary, since: float) -> void:
	var rig: MeshRig = panel["rig"]
	rig.apply(_pose)
	var strength := clampf((_cello_speed() - 900.0) / 1500.0, 0.0, 1.0) if since < 0.0 or since > hit_stop() else 0.0
	var ghosts := []
	for i in GHOSTS:
		ghosts.append(_trail[i])
	rig.set_ghosts(ghosts, strength)
	panel["smear"].z_index = int(_pose["layers"].get("cello", 5)) - 1
	panel["smear"].queue_redraw()
	panel["fx"].queue_redraw()
	# Camera: a slow push-in through the coil, a punch and a decaying shake at contact.
	var push := smoothstep(0.55, 1.0, _motion) * (1.0 - smoothstep(1.4, 2.2, _motion)) * 0.05
	var punch := 0.0
	var shake := Vector2.ZERO
	var hit: Dictionary = impact()
	if since >= 0.0 and since < 0.5 and fx:
		punch = 0.07 * float(hit["burst"]) * exp(-since * 9.0)
		shake = Vector2(sin(since * 97.0), cos(since * 71.0)) * float(hit["shake"]) * exp(-since * 8.0)
	var zoom := 1.0 + push + punch
	var focus: Vector2 = panel["origin"] + Vector2(60.0, -260.0) * float(panel["unit"])
	panel["shaker"].transform = Transform2D(0.0, Vector2(zoom, zoom), 0.0, focus - focus * zoom + shake)
	var flash: ColorRect = panel["flash"]
	var peak := float(hit["flash"])
	flash.color.a = clampf(peak * (1.0 - since / 0.06), 0.0, peak) if since >= 0.0 and fx else 0.0


## Degrees per second the cello turns now (from the two newest trail samples).
func _cello_speed() -> float:
	return absf(rad_to_deg(float(_trail[0]["angle"]) - float(_trail[1]["angle"]))) / SMEAR_STEP


## The swept cello: a fan of the grip-to-tip line over the last few hundredths of a second, fading with age.
func _draw_smear(panel: Dictionary) -> void:
	var rig: MeshRig = panel["rig"]
	var node: Node2D = panel["smear"]
	if not rig.has_prop():
		return
	var since := _wall - _contact
	if since >= 0.0 and since < hit_stop():
		return
	var strength := clampf((_cello_speed() - 700.0) / 1400.0, 0.0, 1.0)
	if strength <= 0.0:
		return
	var lines := []
	for i in SMEAR_SAMPLES:
		var prop: Dictionary = _trail[i]
		lines.append([rig.prop_point(prop, "grip_px").lerp(rig.prop_point(prop, "tip_px"), 0.35),
			rig.prop_point(prop, "tip_px")])
	for i in SMEAR_SAMPLES - 1:
		var age := float(i) / float(SMEAR_SAMPLES - 1)
		var a: Color = Color(1.0, 0.93, 0.7, 0.55 * strength * (1.0 - age))
		var b: Color = Color(1.0, 0.8, 0.4, 0.55 * strength * (1.0 - age - 1.0 / SMEAR_SAMPLES))
		var quad := PackedVector2Array([lines[i][0], lines[i][1], lines[i + 1][1], lines[i + 1][0]])
		node.draw_polygon(quad, PackedColorArray([a, a, b, b]))
	node.draw_polyline(PackedVector2Array(lines.map(func(l: Array) -> Vector2: return l[1])),
		Color(1, 1, 1, 0.7 * strength), 5.0, true)


## Ball, contact burst, dust.
func _draw_fx(panel: Dictionary) -> void:
	var node: Node2D = panel["fx"]
	var since := _wall - _contact
	if not fx:
		return
	var c := _contact_point
	var hit: Dictionary = impact()
	var stop := hit_stop()
	var burst := float(hit["burst"])
	# Pitch: from the mound side, growing as it comes in, meeting the sweet spot at contact (a whiff goes by).
	var flight := 0.42
	if result == "whiff" and since >= 0.0 and since < 0.25:
		var w := since / 0.25
		var past := c.lerp(c + Vector2(40, 260), w)
		node.draw_circle(past, lerpf(10.0, 14.0, w), Color(1, 1, 1, 1.0 - w))
	if since < 0.0 and since > -flight:
		var u := 1.0 + since / flight
		var from := Vector2(c.x * 0.3, -620.0)
		var p := from.lerp(c, u * u)
		node.draw_circle(p, lerpf(3.0, 10.0, u * u), Color.WHITE)
		node.draw_arc(p, lerpf(3.0, 10.0, u * u), 0, TAU, 20, Color(0.75, 0.1, 0.1), 1.5)
	elif burst > 0.0 and since >= stop and since < 0.9:
		var v := (since - stop) / 0.8
		var to := c + (Vector2(420, -380) if result == "foul" else Vector2(-420, -560) * (1.25 if result == "homerun" else 1.0))
		var head := c.lerp(to, 1.0 - pow(1.0 - v, 2.0))
		var tail := c.lerp(to, maxf(0.0, 1.0 - pow(1.0 - maxf(v - 0.12, 0.0), 2.0)))
		node.draw_line(tail, head, Color(1, 1, 1, 0.55 * (1.0 - v)), lerpf(14.0, 3.0, v))
		node.draw_circle(head, lerpf(10.0, 3.0, v), Color.WHITE)
	if burst > 0.0 and since >= 0.0 and since < 0.45:
		var k := since / 0.45
		var ring := lerpf(0.4, 2.6, 1.0 - pow(1.0 - k, 3.0)) * burst
		node.draw_set_transform(c, 0.0, Vector2(ring, ring))
		node.draw_texture(RING, -RING.get_size() * 0.5, Color(1, 1, 1, 1.0 - k))
		var pop := lerpf(0.9, 1.9, minf(1.0, k * 3.0)) * burst
		node.draw_set_transform(c, since * 2.0, Vector2(pop, pop))
		node.draw_texture(IMPACT, -IMPACT.get_size() * 0.5, Color(1, 1, 1, clampf(1.4 - k * 2.2, 0.0, 1.0)))
		node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for i in 16:
			var dir := Vector2.from_angle(TAU * i / 16.0 + 0.2)
			var r0 := lerpf(40.0, 180.0, k) * burst
			var r1 := r0 + lerpf(90.0, 30.0, k) * burst
			node.draw_line(c + dir * r0, c + dir * r1, Color(1, 0.95, 0.75, 0.9 * (1.0 - k)), lerpf(7.0, 2.0, k))
	_draw_dust(node, _wall - _plant, Vector2(-140, -4), 1.0)
	_draw_dust(node, since - stop, Vector2(66, -4), 0.7)


func _draw_dust(node: Node2D, age: float, at: Vector2, size_k: float) -> void:
	if age < 0.0 or age > 0.5:
		return
	var k := age / 0.5
	var grow := lerpf(0.5, 1.5, 1.0 - pow(1.0 - k, 2.0)) * size_k
	node.draw_set_transform(at + Vector2(0, -20.0 * k), 0.0, Vector2(grow, grow))
	node.draw_texture(DUST, -DUST.get_size() * Vector2(0.5, 0.8), Color(1, 1, 1, 0.9 * (1.0 - k)))
	node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Narrow screens put the phase strip on a second row under the title.
func _top() -> float:
	return 64.0 if size.x >= 1100.0 else 110.0


func _draw_hud() -> void:
	var title := "PB-ANIM-003-R2 · %s · %s×" % [MODE_LABELS[mode], ("%.2f" % speed).trim_suffix("0").trim_suffix(".0")]
	var top := _top()
	_hud.draw_rect(Rect2(0, 0, size.x, top - 4.0), Color(0.03, 0.05, 0.12, 0.92))
	_hud.draw_string(FONT, Vector2(16, 40), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)
	var row := top - 60.0
	# Phase strip: ready, load, burst, follow-through, recover; the current one lit.
	var current := ""
	for phase in _phases:
		if _motion >= float(phase[0]):
			current = phase[1]
	var x := size.x - 16.0
	for i in range(_phases.size() - 1, -1, -1):
		var name: String = _phases[i][1]
		var w := FONT.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 24.0
		x -= w
		var lit := name == current
		_hud.draw_rect(Rect2(x, row + 12, w - 6, 36), Color(1.0, 0.78, 0.2) if lit else Color(1, 1, 1, 0.12))
		_hud.draw_string(FONT, Vector2(x + 9, row + 38), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 22,
			Color(0.1, 0.08, 0.05) if lit else Color(1, 1, 1, 0.75))
	var bar_y := size.y - _bottom()
	_hud.draw_rect(Rect2(0, bar_y, size.x, size.y - bar_y), Color(0.03, 0.05, 0.12, 0.92))
	var status := "%s · 동작 %.3f초 · 히트스톱 %.3f초" % [impact()["label"], _motion, hit_stop()]
	_hud.draw_string(FONT, Vector2(16, size.y - 16), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.8))
	# Haptic marker (desktop has no motor): a ring that pulses for the pulse length, with its milliseconds.
	var state := "진동 %s · %s" % ["ON" if haptics.active() else "OFF", CONTEXTS[haptics.context]]
	var right := size.x - 16.0 - FONT.get_string_size(state, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	_hud.draw_string(FONT, Vector2(right, size.y - 16), state, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.8))
	var ms := (_wall - _contact) * 1000.0
	var pulse := pulse_at(ms)
	if haptics.active() and ms >= 0.0 and ms < 400.0 and not pulse.is_empty():
		var centre := Vector2(right - 34.0, size.y - 23.0)
		var on: bool = pulse["on"]
		_hud.draw_circle(centre, 13.0 + ms * 0.06, Color(1.0, 0.78, 0.2, 0.95 if on else 0.3))
		_hud.draw_string(FONT, centre + Vector2(-70, -24), "진동 %dms" % pulse["ms"], HORIZONTAL_ALIGNMENT_LEFT, -1, 18,
			Color.WHITE)


## The haptic step of the chosen result at `ms` after contact: {"on", "ms"} ({} for a whiff), for the HUD marker.
func pulse_at(ms: float) -> Dictionary:
	var hit: Dictionary = impact()
	var steps: Array = hit.get("pattern", [])
	if steps.is_empty():
		steps = [int(hit["haptic_ms"])]
	if int(steps[0]) <= 0:
		return {}
	var at := 0.0
	for i in steps.size():
		if ms < at + float(steps[i]):
			return {"on": i % 2 == 0, "ms": int(steps[i - (i % 2)])}
		at += float(steps[i])
	return {"on": false, "ms": int(steps[0])}
