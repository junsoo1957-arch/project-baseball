extends Node2D
## PB-CHAR-ASSET-002 batter of the direct batting screen, seen from behind, with the swing streak, contact flash and
## the skin's own effects from data/characters/batting_styles.json. The batting field drives it with the same inputs
## that it judges with (pitch clock, swing input, recorded result), so it never decides anything: display only.
## The node sits in the field's world layer; positions are field pixels.
## PB-INTEGRATION-007: drawn by the 2.5D mesh rig (scripts/ui/characters/mesh): Encore in her final rig, every other
## batter in the common batter skin, all on the one swing (swing.json) in club colours. The swing clip maps onto the
## pitch clock: the batter gathers to the load while the pitcher's arm comes through, strides to the launch over the
## last LOAD_SECONDS before the plate and is at the contact pose at the input (playback 0), then plays the swing on at
## real time through the finish and recovery. A home run holds the finish for the ceremony. An off-centre ball is met
## by aiming the bat at it about the grip, the body leaning for what is left (a shear about the feet, at most
## MAX_LEAN of the height) and, at the corners of the zone, shifting the last bit.

const LinkedBatter := preload("res://scripts/ui/characters/linked_batter.gd")
const MeshRig := preload("res://scripts/ui/characters/mesh/mesh_rig.gd")
const SwingDriver := preload("res://scripts/ui/characters/mesh/swing_driver.gd")
const Cast := preload("res://scripts/ui/characters/mesh/mesh_cast.gd")
const Skins := preload("res://scripts/ui/characters/character_skins.gd")
const Library := preload("res://scripts/ui/characters/rig_library.gd")
const STYLES := "res://data/characters/batting_styles.json"
## Seconds before the ball reaches the plate when the stride (load to launch) begins.
const LOAD_SECONDS := 0.45
## PB-GAMEPLAY-002-R1: seconds before the plate when the front foot is down (the clip's plant). The stride eases in
## and out over LOAD_SECONDS..PLANT_AHEAD, then the hands load from the plant to the launch, gathering speed, over the
## last PLANT_AHEAD, so an early swing (up to the early window, 0.18 s) already starts from a planted front foot.
const PLANT_AHEAD := 0.2
## Seconds the swinging strike takes to reach the contact pose from the pose at input (accelerating).
const WHIFF_BLEND := 0.095
## PB-GAMEPLAY-002-R1: seconds the bat's sweep (from the pose at input to contact) stays on screen as a smear after a
## contact. The contact pose shows on the input frame (no added delay); the smear draws the path the bat took.
const SMEAR_SECONDS := 0.11
## Samples of the bat path in the smear.
const SMEAR_SAMPLES := 7
## PB-GAMEPLAY-002-R1: seconds a take (no swing) relaxes forward from the pose at the end of the pitch to the idle
## stance, and the longest a swing still under way takes to return to the stance when the next pitch is called.
const TAKE_SECONDS := 0.5
const RETURN_SECONDS := 0.55
## Bounds of the bat's length change when it aims at an off-centre ball (share of its drawn length).
const BAT_STRETCH := Vector2(0.8, 1.25)
## Share of the ball's offset that the bat aims toward during the approach.
const APPROACH_REACH := 0.35
## The lean is at most this share of the batter's height.
const MAX_LEAN := 0.14
## Idle sway: the clip from the stance to the end of the waggle, on two slow waves of unrelated periods so the
## waggle never repeats like a metronome (PB-GAMEPLAY-002-R1; was a pingpong at constant speed).
const IDLE_END := 0.46
const IDLE_WAVES := [[0.15, 2.9, 0.0], [0.07, 1.27, 1.7]]

static var _styles: Dictionary = {}

var rig: MeshRig
var driver: SwingDriver
## The mesh skin drawn (mesh_characters.json).
var mesh_skin := ""
var style: Dictionary = {}
var skin_id := ""
var player_id := ""
var effects_enabled := true
var _fx: Node2D
var _textures: Dictionary = {}
var _height := 300.0
var _field_size := Vector2.ONE
var _crossing := Vector2.ZERO
var _zone_unit := Vector2.ONE
## Bat tip path for the streak: [Vector2 position, float playback].
var _trail: Array = []
var _state: Dictionary = {}
var _lean: Node2D
var _kit: Dictionary = {}
var _contact_sweet := Vector2.ZERO
## Swing-clip time shown and its pose.
var _shown := 0.0
var _pose: Dictionary = {}
var _last_idle := 0.0
var _gather_from := -1.0
## PB-GAMEPLAY-002-R1: a forward blend from a held clip time toward what the batter is doing now (a take relaxing,
## a swing returning): {from, clock, span}, empty when none.
var _transition: Dictionary = {}
var _take_seen := false
## Bat path [grip, tip] in field pixels from the pose at the input to contact, for the smear.
var _smear: Array = []
var _last_playback := -1.0
var _review_art: LinkedBatter
var _review_art_enabled := true


## The style for a skin: default merged with the skin's own entry (one level deep).
static func style_for(skin: String) -> Dictionary:
	if _styles.is_empty():
		_styles = JSON.parse_string(FileAccess.get_file_as_string(STYLES))
	var result: Dictionary = _styles["default"].duplicate(true)
	for chain_skin in Skins.chain(skin):
		var own: Dictionary = _styles["styles"].get(chain_skin, {})
		if not own.is_empty():
			for key in own:
				result[key] = own[key].duplicate(true) if own[key] is Dictionary or own[key] is Array else own[key]
			break
	return result


## Errors in a styles file (empty when usable).
static func validate(data: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	if int(data.get("schema_version", 0)) != 1 or not data.get("default") is Dictionary:
		errors.append("schema_version 1 and a default style are required")
		return errors
	for clip_kind in ["ready", "swing", "whiff", "home_run"]:
		var name: String = data["default"].get("clips", {}).get(clip_kind, "")
		if Library.clip(name).is_empty():
			errors.append("default clip %s (%s) is not in the clip library" % [clip_kind, name])
	if Library.clip(data["default"]["clips"].get("swing", "")).get("events", {}).get("contact") == null:
		errors.append("the swing clip needs a contact event")
	for skin in data.get("styles", {}):
		if skin.begins_with("_"):
			continue
		var entry: Dictionary = data["styles"][skin]
		for effect in entry.get("effects", []):
			if not ResourceLoader.exists(str(effect.get("texture", ""))):
				errors.append("%s effect texture %s is missing" % [skin, effect.get("texture")])
			if not effect.get("on") in ["contact", "whiff", "home_run"]:
				errors.append("%s effect on must be contact, whiff or home_run" % skin)
			if not effect.get("at") in ["contact", "hands", "tip", "feet"]:
				errors.append("%s effect at must be contact, hands, tip or feet" % skin)
		var portrait: String = entry.get("cut_in", {}).get("portrait", "")
		if not portrait.is_empty() and not ResourceLoader.exists(portrait):
			errors.append("%s cut-in portrait %s is missing" % [skin, portrait])
	return errors


func _init() -> void:
	_lean = Node2D.new()
	_lean.name = "Lean"
	add_child(_lean)
	_fx = Node2D.new()
	_fx.name = "Effects"
	add_child(_fx)
	_fx.draw.connect(_draw_fx)


## Dresses the batter as a player (original player id; any other id or "" gives the default skin) in a kit.
func setup(player: String, kit: Dictionary) -> void:
	player_id = player
	skin_id = Skins.stage_skin(player, "batter")
	style = style_for(skin_id)
	var info: Dictionary = Cast.data()["batter"]
	var wanted := Cast.batter_skin(player)
	if rig == null:
		rig = MeshRig.new()
		rig.name = "Rig"
		rig.skins_dir = info["skins_dir"]
		_lean.add_child(rig)
		driver = SwingDriver.new(Cast.json(info["rig"]), Cast.json(info["motion"]))
		driver.continuous = true
		rig.setup(Cast.json(info["rig"]), wanted)
	elif wanted != mesh_skin:
		rig.set_skin(wanted)
	mesh_skin = wanted
	# Each skin's bat has its own sweet spot: the one at the contact pose sits on the plate crossing.
	_contact_sweet = rig.prop_point(driver.solve(driver.state_at(driver.event("contact")))["prop"], "sweet_px")
	_refresh_review_art()
	set_kit(kit)
	_textures.clear()
	for effect in style.get("effects", []):
		var path: String = effect["texture"]
		if not _textures.has(path) and ResourceLoader.exists(path):
			_textures[path] = load(path)
	var portrait: String = style.get("cut_in", {}).get("portrait", "")
	if not portrait.is_empty() and ResourceLoader.exists(portrait):
		_textures[portrait] = load(portrait)
	_show(0.0)


## The lab can select its own demonstration layer over the live rig.
func set_review_art_enabled(enabled: bool) -> void:
	_review_art_enabled = enabled
	if rig != null:
		_refresh_review_art()
		_update_review_art()


func _refresh_review_art() -> void:
	var use_review := (_review_art_enabled and mesh_skin == "generic" and skin_id == Skins.default_skin()
		and not player_id.begins_with("signature-"))
	if use_review and _review_art == null:
		_review_art = LinkedBatter.new()
		_review_art.setup(self)
	elif not use_review and _review_art != null:
		_review_art.detach()
		_review_art = null


func _update_review_art() -> void:
	if _review_art == null:
		return
	var target := Vector2.INF
	if is_equal_approx(_shown, _contact_time()):
		target = rig.prop_point(_pose["prop"], "sweet_px")
	_review_art.show_time(_shown, target)


## Club colours on the drawn team areas (Encore's coat and trim, the common batter's helmet, sleeves and socks).
func set_kit(kit: Dictionary) -> void:
	_kit = kit
	if rig != null and kit.has("main"):
		rig.set_team(kit["main"], kit.get("accent", kit["main"]))


func kit() -> Dictionary:
	return _kit


func _contact_time() -> float:
	return driver.event("contact")


## Places the batter so that the bat's sweet spot meets the plate crossing at contact, `height` pixels tall.
func arrange(crossing: Vector2, zone_unit: Vector2, field_size: Vector2) -> void:
	_crossing = crossing
	_zone_unit = zone_unit
	_field_size = field_size
	_height = minf(field_size.y * float(style.get("height", 0.36)), field_size.x * float(style.get("max_width", 0.62)))
	var unit := _height / float(Cast.data()["batter"]["units"])
	rig.scale = Vector2(unit, unit)
	rig.position = crossing - _contact_sweet * unit
	_lean.transform = Transform2D.IDENTITY
	_trail.clear()
	_show(_shown)


## The home-run cut-in art of this batter's skin: {texture, region, accent}, or empty.
func cut_in_art() -> Dictionary:
	var info: Dictionary = style.get("cut_in", {})
	var path: String = info.get("portrait", "")
	if path.is_empty() or not _textures.has(path):
		return {}
	var region: Array = info.get("region", [])
	var texture: Texture2D = _textures[path]
	return {"texture": texture, "region": Rect2(region[0], region[1], region[2], region[3]) if region.size() == 4
		else Rect2(Vector2.ZERO, texture.get_size()), "accent": Color.html(str(info.get("accent", "#ffd679")))}


func ceremony_seconds() -> float:
	return float(style.get("ceremony_seconds", 2.9))


## Poses the batter for one frame. state: elapsed (s since the pitch began), preparation, flight, playback (s since
## the swing input after hitstop, or -1), kind and outcome of the recorded pitch ("" before), input_time (ball
## flight time at the input), feedback (s since the result), idle (free-running clock), target (pitch target in zone
## units), contact (contact point in field pixels) and windup (the pitcher's arm from hand break to release, 0..1).
func update(state: Dictionary) -> void:
	_state = state
	var idle := float(state.get("idle", 0.0))
	var delta := clampf(idle - _last_idle, 0.0, 0.1)
	_last_idle = idle
	var contact := _contact_time()
	var flight := float(state.get("flight", 0.0))
	var since_release := float(state.get("elapsed", -1.0)) - float(state.get("preparation", 0.0))
	var load_weight := clampf(1.0 + (since_release - flight) / LOAD_SECONDS, 0.0, 1.0)
	var windup := float(state.get("windup", 1.0 if since_release >= 0.0 else 0.0))
	var playback := float(state.get("playback", -1.0))
	var kind: String = state.get("kind", "")
	var reach := Vector2.ZERO
	var time := _shown
	if float(state.get("elapsed", -1.0)) < 0.0:
		windup = 0.0
		since_release = -1.0
	if playback >= 0.0:
		_gather_from = -1.0
		_take_seen = false
		_transition.clear()
		var at_input := approach_time(1.0, float(state.get("input_time", flight)), flight)
		if playback < _last_playback or _last_playback < 0.0:
			_smear = _bat_path(at_input, contact) if kind in ["foul", "ball_in_play"] else []
		if kind == "swinging_strike":
			if playback < WHIFF_BLEND:
				# The bat gathers speed into the swing (ease in), it does not glide to a stop at the contact pose.
				var u := playback / WHIFF_BLEND
				time = lerpf(at_input, contact, u * u)
			else:
				time = contact + playback - WHIFF_BLEND
		else:
			time = contact + playback
			if state.get("outcome", "") == "home_run":
				time = minf(time, _hold_time())
			var offset: Vector2 = state.get("contact", _crossing) - _crossing
			reach = offset * (1.0 - smoothstep(0.01, 0.38, playback))
	elif not kind.is_empty():
		# A take: the batter relaxes forward from the pose at the end of the pitch to the idle stance (no rewind).
		if not _take_seen:
			_take_seen = true
			_start_transition(approach_time(1.0, float(state.get("input_time", flight)), flight), TAKE_SECONDS)
		time = idle_time(idle)
	elif since_release >= 0.0 or windup > 0.0:
		_take_seen = false
		if _gather_from < 0.0:
			# The gather starts from the idle sway where it is (from the stance if a swing was still recovering).
			_gather_from = _shown if _shown <= IDLE_END + 0.001 else 0.0
		time = approach_time(windup, since_release, flight)
		reach = Vector2(state.get("target", Vector2.ZERO)) * _zone_unit * load_weight * APPROACH_REACH
	else:
		_take_seen = false
		_gather_from = -1.0
		if _transition.is_empty() and _shown > IDLE_END + 0.001:
			# A swing still under way (or just ended in the stance) when the next pitch was called: it eases forward
			# into the idle sway instead of fast-forwarding the rest of the clip.
			_start_transition(_shown, clampf((driver.length - _shown) * 0.5, 0.25, RETURN_SECONDS))
		time = idle_time(idle) if not _transition.is_empty() else move_toward(_shown, idle_time(idle), delta * 1.2)
	_last_playback = playback
	if not _transition.is_empty():
		_transition["clock"] = float(_transition["clock"]) + delta
		var w := smoothstep(0.0, float(_transition["span"]), float(_transition["clock"]))
		if w < 1.0:
			_show_blend(float(_transition["from"]), time, w, delta, reach)
			_track(playback, kind)
			_fx.queue_redraw()
			queue_redraw()
			return
		_transition.clear()
	_show(time, reach)
	_track(playback, kind)
	_fx.queue_redraw()
	queue_redraw()


## Clip time of the idle sway at the free-running clock `idle`, inside the stance-to-waggle part of the clip.
static func idle_time(idle: float) -> float:
	var time := IDLE_END * 0.5
	for wave: Array in IDLE_WAVES:
		time += float(wave[0]) * sin(idle * TAU / float(wave[1]) + float(wave[2]))
	return clampf(time, 0.0, IDLE_END)


func _start_transition(from: float, span: float) -> void:
	_transition = {"from": from, "clock": 0.0, "span": span}


## A frame of a forward blend from clip time `from` to clip time `to` at weight w (see SwingDriver.pose_between).
func _show_blend(from: float, to: float, w: float, seconds: float, reach := Vector2.ZERO) -> void:
	_pose = driver.pose_between(from, to, w, seconds)
	_shown = float(_pose["time"])
	rig.apply(_pose)
	_lean_toward(Vector2.ZERO, _crossing)
	_update_review_art()


## The bat's path from clip time `from` to `to` as [grip, tip] pairs in field pixels (prop only, no body solve).
func _bat_path(from: float, to: float) -> Array:
	var path := []
	for i in SMEAR_SAMPLES:
		var prop := driver.prop_at(lerpf(from, to, float(i) / float(SMEAR_SAMPLES - 1)))
		path.append([_to_field(prop["grip"]), _to_field(rig.prop_point(prop, "tip_px"))])
	return path


## Poses the swing at clip `time`; `reach` (field pixels) moves the sweet spot toward an off-centre ball: the bat turns
## about the grip and lengthens or shortens a little (BAT_STRETCH) to aim at it, and the body leans for the rest.
func _show(time: float, reach := Vector2.ZERO) -> void:
	_shown = clampf(time, 0.0, driver.length)
	_pose = driver.pose_at(_shown)
	var rest := Vector2.ZERO
	var at := _crossing
	if reach != Vector2.ZERO and rig.scale.x > 0.0:
		var prop: Dictionary = _pose["prop"]
		var grip: Vector2 = prop["grip"]
		var sweet := rig.prop_point(prop, "sweet_px")
		var target := sweet + reach / rig.scale.x
		var turn := (sweet - grip).angle_to(target - grip)
		var stretch := clampf((target - grip).length() / maxf((sweet - grip).length(), 1.0), BAT_STRETCH.x, BAT_STRETCH.y)
		prop["angle"] = float(prop["angle"]) + turn
		prop["axis"] = Vector2(sin(prop["angle"]), -cos(prop["angle"]))
		prop["len"] = float(prop["len"]) * stretch
		at = rig.transform * rig.prop_point(prop, "sweet_px")
		rest = (target - rig.prop_point(prop, "sweet_px")) * rig.scale.x
		# PB-ANIM-005-R1: the arms follow the aimed bat (both fists stay on the handle, the wrists within limit).
		driver.reaim(_pose, prop)
	rig.apply(_pose)
	_lean_toward(rest, at)
	_update_review_art()


## Swing-clip time the batter holds through a home run's ceremony (the "hold" key, else the finish).
func _hold_time() -> float:
	for key in Cast.json(Cast.data()["batter"]["motion"])["keys"]:
		if str(key.get("pose", "")) == "hold":
			return float(key["t"])
	return driver.event("finish")


## Swing-clip time before the input. The batter gathers to the clip's load while the pitcher's arm comes through
## (windup 0..1 from the hand break to release), waits there, then strides and reaches launch over the last
## LOAD_SECONDS before the ball reaches the plate. Display only.
func approach_time(windup: float, since_release: float, flight: float) -> float:
	var gathered := driver.event("load")
	var plant := driver.event("plant")
	var launch := driver.event("launch")
	if since_release < 0.0:
		return lerpf(maxf(_gather_from, 0.0), gathered, smoothstep(0.0, 1.0, windup))
	var to_plate := flight - since_release
	if to_plate > PLANT_AHEAD:
		# The stride: the front foot lifts, travels and sets down (ease in and out), no constant-speed slide.
		return lerpf(gathered, plant, smoothstep(LOAD_SECONDS, PLANT_AHEAD, to_plate))
	# Foot down: the hips fire and the hands load toward the launch, gathering speed into the plate. PB-ANIM-005-R1:
	# a cubic ease in, so the clip leaves the plant slowly (the weight settles on the front foot) and reaches the
	# launch faster than real time (3 x (launch - plant) / PLANT_AHEAD: 1.1x on the R1 swing) instead of arriving at
	# a third of it: the explosion is seen before the contact pose of the input frame.
	var u := clampf(1.0 - to_plate / PLANT_AHEAD, 0.0, 1.0)
	return lerpf(plant, launch, u * u * u)


## Leans the body toward what is left of an off-centre ball after the bat's aim: a shear about the feet that moves
## the crossing height by the offset (capped at MAX_LEAN, the feet planted), then a shift for any remainder.
func _lean_toward(offset: Vector2, at: Vector2) -> void:
	if offset == Vector2.ZERO:
		_lean.transform = Transform2D.IDENTITY
		return
	# Past MAX_LEAN (a ball at the corner of the zone) the whole batter shifts the rest of the way, briefly.
	var lean := offset.limit_length(_height * MAX_LEAN)
	var slide := offset - lean
	var feet := _feet()
	var rise := maxf(feet.y - at.y, 1.0)
	# p' = p + lean * (feet.y - p.y) / rise: feet fixed, the point `at` (the sweet spot) moved by the whole lean.
	var y_axis := Vector2(-lean.x / rise, 1.0 - lean.y / rise)
	_lean.transform = Transform2D(Vector2(1, 0), y_axis, lean * feet.y / rise + slide)


func _to_field(point: Vector2) -> Vector2:
	return _lean.transform * (rig.transform * point)


func _feet() -> Vector2:
	return rig.transform * ((rig.bone_global("foot_r").origin + rig.bone_global("foot_l").origin) * 0.5)


func _track(playback: float, kind: String) -> void:
	if playback < 0.0 or kind == "":
		_trail.clear()
		return
	if not _trail.is_empty() and float(_trail[-1][1]) > playback:
		_trail.clear()
	_trail.append([points()["tip"], playback])
	var keep := float(style["trail"].get("seconds", 0.16))
	while _trail.size() > 2 and playback - float(_trail[0][1]) > keep:
		_trail.pop_front()


## Bat tip, sweet spot, hands and feet in field pixels (for tests and effects).
func points() -> Dictionary:
	var hands := _to_field(_pose["prop"]["grip"])
	return {"tip": _to_field(rig.prop_point(_pose["prop"], "tip_px")),
		"sweet": _to_field(rig.prop_point(_pose["prop"], "sweet_px")), "hands": hands, "grip": hands,
		"feet": _lean.transform * _feet()}


func _draw() -> void:
	# Ground shadow under the feet, below the character.
	var feet := _feet() + Vector2(0, -_height * 0.012)
	for band in range(3, 0, -1):
		var radius := Vector2(_height * 0.27, _height * 0.045) * (band / 3.0)
		var points := PackedVector2Array()
		for index in 20:
			points.append(feet + Vector2.from_angle(TAU * index / 20.0) * radius)
		draw_colored_polygon(points, Color(.1, .09, .07, .12))


func _draw_fx() -> void:
	if _state.is_empty():
		return
	var playback := float(_state.get("playback", -1.0))
	var kind: String = _state.get("kind", "")
	if playback < 0.0 or kind.is_empty():
		return
	var contact_kind := kind in ["foul", "ball_in_play"]
	# The bat's sweep into the contact: part of the motion, so it draws with the effects off too (fainter).
	if contact_kind and playback < SMEAR_SECONDS and _smear.size() >= 2:
		_draw_smear((1.0 - playback / SMEAR_SECONDS) * (1.0 if effects_enabled else 0.6))
	if not effects_enabled:
		return
	_draw_trail(contact_kind)
	var flash: Dictionary = style.get("flash", {})
	if contact_kind and playback < float(flash.get("seconds", 0.1)):
		# A short white flash at contact, under the ball layer; brief so it never hides the ball.
		var strength := 1.0 - playback / float(flash.get("seconds", 0.1))
		_fx.draw_rect(Rect2(-_field_size * 0.1, _field_size * 1.2),
			Color(Color.html(flash.get("color", "#ffffff")), float(flash.get("alpha", 0.2)) * strength))
	var finish := driver.event("finish") - _contact_time()
	for effect in style.get("effects", []):
		var on: String = effect["on"]
		var time := playback
		if on == "contact" and not contact_kind or on == "whiff" and kind != "swinging_strike":
			continue
		if on == "home_run":
			if _state.get("outcome", "") != "home_run":
				continue
			time = playback - finish
		_draw_effect(effect, time - float(effect.get("start", 0.0)))


## The swept area of the bat from the pose at the input to contact: quads between successive [grip, tip] samples,
## clear at the start of the sweep and strongest at the contact end, fading as the follow-through plays.
func _draw_smear(strength: float) -> void:
	var colour := Color.html(style["trail"].get("color", "#ffffff"))
	for i in range(1, _smear.size()):
		var share := float(i) / float(_smear.size() - 1)
		var quad := PackedVector2Array([_smear[i - 1][0], _smear[i - 1][1], _smear[i][1], _smear[i][0]])
		var tint := Color(colour, 0.42 * share * share * strength)
		# Drawn as a primitive (two triangles, no triangulation): a quad of the sweep may be thin or crossed.
		_fx.draw_primitive(quad, PackedColorArray([tint, tint, tint, tint]), PackedVector2Array())
	var last: Array = _smear[-1]
	_fx.draw_line(_smear[-2][1], last[1], Color(colour, 0.7 * strength), _height * 0.012, true)


func _draw_trail(contact_kind: bool) -> void:
	if _trail.size() < 2:
		return
	var info: Dictionary = style["trail"]
	var colour := Color.html(info.get("color", "#ffffff"))
	var width := _height / float(style.get("height", 0.36)) * float(info.get("width", 0.016))
	var newest := float(_trail[-1][1])
	var keep := float(info.get("seconds", 0.16))
	for index in range(1, _trail.size()):
		var age := newest - float(_trail[index][1])
		var weight := clampf(1.0 - age / keep, 0.0, 1.0) * (1.0 if contact_kind else 0.55)
		if weight <= 0.0:
			continue
		_fx.draw_line(_trail[index - 1][0], _trail[index][0], Color(colour, 0.55 * weight), width * (0.35 + 0.65 * weight), true)


func _draw_effect(effect: Dictionary, time: float) -> void:
	var seconds := float(effect.get("seconds", 0.5))
	if time < 0.0 or time > seconds:
		return
	var texture: Texture2D = _textures.get(effect["texture"])
	if texture == null:
		return
	# Effect sizes follow the batter (a field height at the style's share), so a width-capped batter keeps them in scale.
	var field_height := _height / float(style.get("height", 0.36))
	var points := points()
	var anchor: Vector2
	match effect["at"]:
		"contact":
			anchor = _state.get("contact", _crossing)
		"hands":
			anchor = (points["hands"] + points["grip"]) * 0.5
		"tip":
			anchor = points["tip"]
		_:
			anchor = points["feet"]
	var offset: Array = effect.get("offset", [0, 0])
	anchor += Vector2(float(offset[0]), float(offset[1]) - float(effect.get("rise", 0.0)) * time) * field_height
	var progress := time / seconds
	var scales: Array = effect.get("scale", [1.0, 1.0])
	var grow := lerpf(float(scales[0]), float(scales[1]), ease(progress, 0.35))
	var fade: Array = effect.get("fade", [0.0, 0.2])
	var alpha := clampf(time / maxf(float(fade[0]), 0.001), 0.0, 1.0) * clampf((seconds - time) / maxf(float(fade[1]), 0.001), 0.0, 1.0)
	var art := texture.get_size()
	var tall := float(effect.get("size", 0.1)) * field_height * grow
	var draw_size := Vector2(art.x / art.y * tall, tall)
	var source := Rect2(Vector2.ZERO, art)
	var wipe := float(effect.get("wipe", 0.0))
	var flip := bool(effect.get("flip", false))
	if wipe > 0.0 and time < wipe:
		# Reveal like a stroke: from the art's right end (left end when flipped) toward the other.
		var share := clampf(time / wipe, 0.02, 1.0)
		source = Rect2(Vector2(art.x * (1.0 - share), 0), Vector2(art.x * share, art.y))
	var angle := deg_to_rad(float(effect.get("spin", 0.0))) * time
	_fx.draw_set_transform(anchor, angle, Vector2(-1.0 if flip else 1.0, 1.0))
	var shown := Vector2(draw_size.x * source.size.x / art.x, draw_size.y)
	var left := -draw_size.x * 0.5 + (draw_size.x - shown.x)
	_fx.draw_texture_rect_region(texture, Rect2(Vector2(left, -draw_size.y * 0.5), shown), source, Color(1, 1, 1, alpha))
	_fx.draw_set_transform_matrix(Transform2D.IDENTITY)
