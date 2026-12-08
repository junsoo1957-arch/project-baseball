extends Node2D
## PB-CHAR-ASSET-002 batter of the direct batting screen: the player's own Skeleton2D character seen from behind
## (BallPlayerRig, close tier) with the swing streak, contact flash and the skin's own effects from
## data/characters/batting_styles.json. The batting field drives it with the same inputs that it judges with
## (pitch clock, swing input, recorded result), so it never decides anything: display only.
## The node sits in the field's world layer; positions are field pixels.

const Rig := preload("res://scripts/ui/characters/ball_player_rig.gd")
const Skins := preload("res://scripts/ui/characters/character_skins.gd")
const Library := preload("res://scripts/ui/characters/rig_library.gd")
const STYLES := "res://data/characters/batting_styles.json"
## Seconds before the ball reaches the plate when the load (leg kick) begins.
const LOAD_SECONDS := 0.45
## Seconds the swinging strike takes to reach the contact pose from the pose at input.
const WHIFF_BLEND := 0.095
## Share of the angle to an off-centre ball that the bat turns; the hands carry the rest.
const TURN_SHARE := 0.6
## Share of the hands' move that the upper body leans along, at most MAX_LEAN of the batter's height.
const LEAN_SHARE := 0.6
const MAX_LEAN := 0.14

static var _styles: Dictionary = {}

var rig: Rig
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
	rig = Rig.new()
	rig.name = "Rig"
	add_child(rig)
	_fx = Node2D.new()
	_fx.name = "Effects"
	add_child(_fx)
	_fx.draw.connect(_draw_fx)


## Dresses the batter as a player (original player id; any other id or "" gives the default skin) in a kit.
func setup(player: String, kit: Dictionary) -> void:
	player_id = player
	skin_id = Skins.stage_skin(player, "batter")
	style = style_for(skin_id)
	if rig.role.is_empty():
		rig.setup("batter", skin_id, kit, "close")
	else:
		rig.set_skin(skin_id, "close")
		rig.set_kit(kit)
	_textures.clear()
	for effect in style.get("effects", []):
		var path: String = effect["texture"]
		if not _textures.has(path) and ResourceLoader.exists(path):
			_textures[path] = load(path)
	var portrait: String = style.get("cut_in", {}).get("portrait", "")
	if not portrait.is_empty() and ResourceLoader.exists(portrait):
		_textures[portrait] = load(portrait)
	rig.pose(_clip("ready"), 0.0)


func _clip(kind: String) -> String:
	return style["clips"][kind]


func _contact_time() -> float:
	return Library.event_time(_clip("swing"), "contact", 0.42)


## Places the batter so that the bat's sweet spot meets the plate crossing at contact, `height` pixels tall.
func arrange(crossing: Vector2, zone_unit: Vector2, field_size: Vector2) -> void:
	_crossing = crossing
	_zone_unit = zone_unit
	_field_size = field_size
	_height = minf(field_size.y * float(style.get("height", 0.36)), field_size.x * float(style.get("max_width", 0.62)))
	rig.place(Vector2.ZERO, _height)
	rig.pose(_clip("swing"), _contact_time())
	rig.place(crossing - rig.bat_tip(), _height)
	rig.pose(_clip("ready"), 0.0)
	_trail.clear()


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
## units) and contact (contact point in field pixels).
func update(state: Dictionary) -> void:
	_state = state
	var swing := _clip("swing")
	var contact := _contact_time()
	var flight := float(state.get("flight", 0.0))
	var since_release := float(state.get("elapsed", 0.0)) - float(state.get("preparation", 0.0))
	var load_weight := clampf(1.0 + (since_release - flight) / LOAD_SECONDS, 0.0, 1.0)
	var windup := float(state.get("windup", 1.0 if since_release >= 0.0 else 0.0))
	var playback := float(state.get("playback", -1.0))
	var kind: String = state.get("kind", "")
	var reach := Vector2.ZERO
	var turn_share := 0.0
	if playback >= 0.0:
		match kind:
			"swinging_strike":
				var at_input := approach_time(1.0, float(state.get("input_time", flight)), flight)
				if playback < WHIFF_BLEND:
					rig.pose(swing, lerpf(at_input, contact, smoothstep(0.0, WHIFF_BLEND, playback)))
				else:
					rig.pose(_clip("whiff"), playback - WHIFF_BLEND)
			_:
				var finish := Library.event_time(swing, "finish", contact + 0.38) - contact
				if state.get("outcome", "") == "home_run" and playback >= finish:
					rig.pose(_clip("home_run"), playback - finish)
				else:
					rig.pose(swing, contact + playback)
				var offset: Vector2 = state.get("contact", _crossing) - _crossing
				reach = offset * (1.0 - smoothstep(0.01, 0.38, playback))
				turn_share = 1.0 - smoothstep(0.02, 0.2, playback)
	elif not kind.is_empty():
		var at_end := approach_time(1.0, float(state.get("input_time", flight)), flight)
		rig.pose(swing, at_end * (1.0 - smoothstep(0.0, 0.3, float(state.get("feedback", 0.0)))))
	elif windup > 0.0 or since_release >= 0.0:
		rig.pose(swing, approach_time(windup, since_release, flight))
		reach = Vector2(state.get("target", Vector2.ZERO)) * _zone_unit * load_weight * 0.35
	else:
		rig.pose(_clip("ready"), float(state.get("idle", 0.0)))
	_reach(reach, turn_share)
	_track(playback, kind)
	_fx.queue_redraw()
	queue_redraw()


## PB-ANIM-001: swing-clip time before the input. The batter gathers to the clip's load (hands back, lead foot up)
## while the pitcher's arm comes through (windup 0..1 from the hand break to release), waits there, then strides
## and reaches launch over the last LOAD_SECONDS before the ball reaches the plate. Display only.
func approach_time(windup: float, since_release: float, flight: float) -> float:
	var swing := _clip("swing")
	var contact := _contact_time()
	var launch := Library.event_time(swing, "launch", contact * 0.85)
	var gathered := minf(Library.event_time(swing, "load", launch * 0.45), launch)
	var load_weight := clampf(1.0 + (since_release - flight) / LOAD_SECONDS, 0.0, 1.0)
	if since_release < 0.0:
		return gathered * smoothstep(0.0, 1.0, windup)
	return lerpf(gathered, launch, load_weight)


## Puts the sweet spot on an offset ball: the bat turns part of the way toward it (TURN_SHARE), the hands carry it
## the rest of the way and the upper body leans with them (LEAN_SHARE, capped), while the grip and feet stay put.
func _reach(offset: Vector2, turn_share: float) -> void:
	if offset == Vector2.ZERO:
		return
	var hands := rig.bone_point("hand_r")
	var bat := rig.bat_tip() - hands
	var turn := 0.0
	if turn_share > 0.0:
		turn = bat.angle_to(bat + offset) * TURN_SHARE * turn_share
	var moved := offset + bat - bat.rotated(turn)
	var lean := moved * LEAN_SHARE
	lean = lean.limit_length(_height * MAX_LEAN)
	rig.reach(moved / rig.scale, turn, lean / rig.scale)


func _track(playback: float, kind: String) -> void:
	if playback < 0.0 or kind == "":
		_trail.clear()
		return
	if not _trail.is_empty() and float(_trail[-1][1]) > playback:
		_trail.clear()
	_trail.append([rig.bat_tip(), playback])
	var keep := float(style["trail"].get("seconds", 0.16))
	while _trail.size() > 2 and playback - float(_trail[0][1]) > keep:
		_trail.pop_front()


## Bat tip, hands and feet in field pixels (for tests and effects).
func points() -> Dictionary:
	return {"tip": rig.bat_tip(), "hands": rig.bone_point("hand_r"), "grip": rig.bone_point("hand_l"),
		"feet": (rig.bone_point("foot_r") + rig.bone_point("foot_l")) * 0.5}


func _draw() -> void:
	# Ground shadow under the feet, below the character.
	var feet := rig.position + Vector2(0, -_height * 0.012)
	for band in range(3, 0, -1):
		var radius := Vector2(_height * 0.27, _height * 0.045) * (band / 3.0)
		var points := PackedVector2Array()
		for index in 20:
			points.append(feet + Vector2.from_angle(TAU * index / 20.0) * radius)
		draw_colored_polygon(points, Color(.1, .09, .07, .12))


func _draw_fx() -> void:
	if not effects_enabled or _state.is_empty():
		return
	var playback := float(_state.get("playback", -1.0))
	var kind: String = _state.get("kind", "")
	if playback < 0.0 or kind.is_empty():
		return
	var contact_kind := kind in ["foul", "ball_in_play"]
	_draw_trail(contact_kind)
	var flash: Dictionary = style.get("flash", {})
	if contact_kind and playback < float(flash.get("seconds", 0.1)):
		# A short white flash at contact, under the ball layer; brief so it never hides the ball.
		var strength := 1.0 - playback / float(flash.get("seconds", 0.1))
		_fx.draw_rect(Rect2(-_field_size * 0.1, _field_size * 1.2),
			Color(Color.html(flash.get("color", "#ffffff")), float(flash.get("alpha", 0.2)) * strength))
	var finish := Library.event_time(_clip("swing"), "finish", 0.8) - _contact_time()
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
