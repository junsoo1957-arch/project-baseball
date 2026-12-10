extends SceneTree
## PB-ANIM-006-POC approach stage (prototype only, never exported): the live direct batting field of the game
## (BattingField, the same pitch as tests/batting_pose_capture.gd) with the batter drawn by one of four approaches
## and the pitcher by one of three. The game code is not changed: the stage hides rig parts and adds drawings after
## each field.render(), so judgement, input timing and the rig's motion stay exactly those of Build 29.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://prototypes/anim_006/approach_stage.gd -- \
##     --out=/abs/dir [--variant=a|b|c|d] [--pvariant=a|c|d] [--mode=video|stills|dump] [--fps=30] [--speed=1] [--jpeg]
##     [--premium | --r2-composite | --r3-linked] [--team-main=hex] [--team-accent=hex] [--encore] [--pitcher=test-rook] [--seed=7] [--tail=1.6] [--guides] [--pitcher_stills]
## Batter: a = Build 29 joint mesh as is; b = whole arms + fists + bat drawn per key pose, held between keys;
## c = hybrid: the rig's bat moves continuously, per-pose arm drawings hang from the rig's shoulders and are fitted
## (turned, stretched at most STRETCH) onto a per-pose two-fist grip drawing that rides the bat; d = whole-body key
## frames (assets/characters/r3/batter, four existing back-view drawings) on the feet.
## Pitcher: a = Build 29; c = the existing cocked-arm drawings of Pitcher_Sheet03 swapped in for the throwing arm
## from the hand break to the release; d = the four existing r3 front-view pitcher drawings.
## mode=video writes out/frame_00000.png ... (fps frames a second of video at speed) and out/frames.json (clip time
## and the drawing shown per frame); mode=dump writes out/keys_batter.json (rig poses at the key times of
## pose_art.json, the input of make_pose_art.py); mode=stills writes one PNG per batter key (--pitcher_stills: per
## pitcher_keys time), --guides draws the fitted joint layout (shoulder, elbow, wrist cuff, fists, bat line) on top.

const Practice = preload("res://scripts/domain/batting_practice.gd")
const Field = preload("res://scripts/ui/batting_field.gd")
const Skins = preload("res://scripts/ui/characters/character_skins.gd")
const CompositeBatter = preload("res://scripts/ui/characters/composite_batter.gd")
const LinkedBatter = preload("res://scripts/ui/characters/linked_batter.gd")
const DIR := "res://prototypes/anim_006/"
const STRETCH := 0.15

var _args := {"out": "", "variant": "a", "pvariant": "a", "mode": "video", "fps": "30", "speed": "1",
	"pitcher": "test-rook", "batter": "test-ash", "seed": "7", "tail": "1.6"}
var _art: Dictionary = {}
var _saved: Dictionary = {}
var _player: Node2D
var _sprites: Dictionary = {}
var _psprites: Dictionary = {}
var _textures: Dictionary = {}
var _log: Array = []
var _dump: Dictionary = {}
var _field: Control
var _fit := {"gap": 0.0, "stretch": 1.0}
var _guide: Node2D
var _guide_points: Dictionary = {}
var _arm_pick: Dictionary = {}
var _premium_body: Dictionary = {}
var _composite: CompositeBatter
var _apply_usec: Array[int] = []


## Re-applies the drawings after every frame's processing: the field's own _process re-applies the rig pose
## between two renders (the follow-through plays on by itself), which would undo the stage's changes.
class Hook extends Node:
	var run: Callable

	func _process(_delta: float) -> void:
		run.call()


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=", true, 1)
		_args[pair[0]] = pair[1] if pair.size() == 2 else "1"
	_art = JSON.parse_string(FileAccess.get_file_as_string(DIR + "pose_art.json"))
	_run.call_deferred()


func _run() -> void:
	if (_args.has("r2-composite") or _args.has("r3-linked")) and (
			_args["variant"] != "c" or _args.has("premium") or _args.has("encore")):
		printerr("Linked composites are available only for the generic C stage without --premium.")
		quit(2)
		return
	if _args.has("premium") and (_args["variant"] != "c" or _args.has("encore")):
		printerr("The premium skin is only available for the generic C batter.")
		quit(2)
		return
	var out := str(_args["out"])
	DirAccess.make_dir_recursive_absolute(out)
	if _args.has("encore"):
		Skins.register({"players": {_args["batter"]: "encore"}})
	var size := Vector2i(720, 1280)
	root.size = size
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
	var home := {"main": Color("#1d4f91"), "accent": Color.WHITE, "pants": Color("#d8d8d8")}
	var away := {"main": Color("#8a1c24"), "accent": Color.WHITE, "pants": Color("#d8d8d8")}
	var field := Field.new()
	field.live_framing = true
	field.clip_contents = true
	field.size = Vector2(size)
	root.add_child(field)
	await process_frame
	field.dress(home, away)
	field.set_pitcher(str(_args["pitcher"]), away)
	field.batter().set_review_art_enabled(false)
	field.set_batter(str(_args["batter"]), home)
	var game := Practice.new()
	game.begin(config, {"batter_skills": {"contact": 60, "power": 60, "discipline": 60},
		"pitcher_skills": {"velocity": 60, "control": 60, "stamina": 60}, "seed": int(_args["seed"]),
		"pitch_type": "fastball"})
	game.next_pitch()
	game.pitch["target"] = Vector2.ZERO
	field.begin_pitch(false)
	_build_batter_layer(field.batter())
	_build_pitcher_layer(field.pitcher())
	_field = field
	var hook := Hook.new()
	hook.process_priority = 100000
	hook.run = _reapply
	root.add_child(hook)
	var input: float = game.preparation() + float(game.pitch["flight"])
	var end := input + float(_args["tail"])
	var dump: bool = _args["mode"] == "dump"
	var stills: bool = _args["mode"] == "stills"
	var step := 1.0 / 120.0 if dump or stills else float(_args["speed"]) / float(_args["fps"])
	var elapsed := 0.0
	var swung := -1.0
	var frame_suffix := "jpg" if _args.has("jpeg") else "png"
	var frame := 0
	while elapsed <= end + 0.0001:
		game.advance(elapsed)
		if swung < 0.0 and elapsed >= input - 0.0001:
			game.swing(input)
			swung = input
			game.advance(elapsed)
		var feedback := maxf(0.0, elapsed - swung) if swung >= 0.0 else 0.0
		_fit = {"gap": 0.0, "stretch": 1.0}
		field.render(game, elapsed, feedback, (elapsed - swung) if swung >= 0.0 else -1.0)
		var before := Time.get_ticks_usec()
		var shown_b := _apply_batter(field.batter())
		_apply_usec.append(Time.get_ticks_usec() - before)
		var shown_p := _apply_pitcher(field.pitcher())
		if dump:
			_record(field.batter())
		elif stills:
			var due := _due_pitcher_still(field.pitcher().shown) if _args.has("pitcher_stills") \
				else _due_still(field.batter()._shown, elapsed >= input)
			if due != "":
				game.paused = true
				await process_frame
				await process_frame
				game.paused = false
				root.get_texture().get_image().save_png("%s/%s.png" % [out, due])
				# Where the figures are on screen (the live framing moves the camera): for crops.
				var spots := {}
				for role in ["batter", "pitcher"]:
					var r: Node2D = field.batter().rig if role == "batter" else field.pitcher().rig
					var xf: Transform2D = r.get_global_transform_with_canvas()
					spots[role] = {"origin": _a(xf.origin), "scale": snappedf(xf.get_scale().x, 0.0001)}
				var meta_file := FileAccess.open("%s/%s.json" % [out, due], FileAccess.WRITE)
				meta_file.store_string(JSON.stringify(spots) + "\n")
		else:
			game.paused = true
			await process_frame
			await process_frame
			game.paused = false
			var capture := root.get_texture().get_image()
			var path := "%s/frame_%05d.%s" % [out, frame, frame_suffix]
			if frame_suffix == "jpg":
				capture.save_jpg(path, 0.92)
			else:
				capture.save_png(path)
			_log.append({"frame": frame, "elapsed": snappedf(elapsed, 0.0001), "input": snappedf(input, 0.0001),
				"batter_clip": snappedf(field.batter()._shown, 0.0001), "batter_drawing": shown_b,
				"fit_gap": snappedf(float(_fit["gap"]), 0.001), "fit_stretch": snappedf(float(_fit["stretch"]), 0.001),
				"arm_pick": _arm_pick.duplicate(), "points": _points(field.batter()),
				"composite": _composite.telemetry() if _composite != null else {},
				"pitcher_clip": snappedf(field.pitcher().shown, 0.0001), "pitcher_drawing": shown_p})
		frame += 1
		elapsed += step
	if dump:
		var file := FileAccess.open(out + "/keys_batter.json", FileAccess.WRITE)
		file.store_string(JSON.stringify(_dump, "  ", false) + "\n")
	else:
		var file := FileAccess.open(out + "/frames.json", FileAccess.WRITE)
		file.store_string(JSON.stringify({"variant": _args["variant"], "pvariant": _args["pvariant"],
			"encore": _args.has("encore"), "premium": _args.has("premium"), "r2_composite": _args.has("r2-composite"), "r3_linked": _args.has("r3-linked"), "fps": float(_args["fps"]), "speed": float(_args["speed"]),
			"apply_usec": _apply_usec, "result": game.last, "frames": _log}, " ", false) + "\n")
	print("ANIM006_STAGE mode=%s variant=%s pvariant=%s frames=%d result=%s/%s" % [_args["mode"], _args["variant"],
		_args["pvariant"], frame, game.last.get("kind", ""), game.last.get("timing", "")])
	quit()


## Name of the still to save now: the first frame at or past a batter key time (keys after the contact only once
## the swing has started, so the approach does not take them), or "".
func _due_still(t: float, swung: bool) -> String:
	for key in _art["batter_keys"]:
		var at := float(_art["batter_keys"][key]["t"])
		if _saved.has(key) or t < at or t > at + 0.05:
			continue
		if at > 1.0 and not swung:
			continue
		_saved[key] = true
		return "%d-%s" % [_saved.size(), key]
	return ""


func _reapply() -> void:
	if _field != null:
		_apply_batter(_field.batter())
		_apply_pitcher(_field.pitcher())


func _due_pitcher_still(t: float) -> String:
	for key in _art["pitcher_keys"]:
		if _saved.has(key) or t < float(_art["pitcher_keys"][key]):
			continue
		_saved[key] = true
		return "%d-%s" % [_saved.size(), key]
	return ""


# --- batter -------------------------------------------------------------------------------------------------------

func _build_batter_layer(batter: Node2D) -> void:
	if _args.has("r2-composite") or _args.has("r3-linked"):
		_composite = LinkedBatter.new() if _args.has("r3-linked") else CompositeBatter.new()
		_composite.setup(batter)
		return
	var rig: Node2D = batter.rig
	var variant: String = str(_args["variant"])
	if variant == "d":
		# Whole-body frames: drawn instead of the rig, on the rig's ground point (feet), in rig units.
		_player = Node2D.new()
		_player.z_index = rig.z_index
		rig.get_parent().add_child(_player)
		for key in _art["d_batter"]["frames"]:
			var info: Dictionary = _art["d_batter"]["frames"][key]
			_sprites[key] = _sprite(_player, str(info["texture"]), 0)
		return
	if variant not in ["b", "c"]:
		return
	if _args.has("guides"):
		_guide = Node2D.new()
		_guide.z_index = 200
		rig.add_child(_guide)
		_guide.draw.connect(_draw_guide)
	var art_dir := "premium/" if _args.has("premium") else "art/"
	if _args.has("premium"):
		_premium_body["head"] = _sprite(rig, art_dir + "helmet_head.png", 4)
		_premium_body["jersey"] = _sprite(rig, art_dir + "jersey.png", 0)
		for name in ["seat", "leg_l", "leg_r"]:
			var mesh: Polygon2D = rig._parts[name]["node"]
			var texture_path: String = art_dir + name + ".png"
			mesh.texture = _load_stage_texture(texture_path)
			mesh.material = _palette_material(texture_path)
	for key in _art["batter_keys"]:
		var parts := {}
		for side in ["r", "l"]:
			parts["arm_" + side] = _sprite(rig, art_dir + "batter_%s_arm_%s.png" % [key, side], 0)
		parts["grip"] = _sprite(rig, art_dir + "batter_%s_grip.png" % key, 0)
		if variant == "b":
			parts["bat"] = _sprite(rig, "res://assets/characters/mesh/batter/skins/generic/bat.png", 0)
		_sprites[key] = parts


func _load_stage_texture(path: String) -> Texture2D:
	var full := path if path.begins_with("res://") else DIR + path
	if not _textures.has(full):
		_textures[full] = ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(full)))
	return _textures[full]


func _palette_material(path: String) -> ShaderMaterial:
	if not path.begins_with("premium/") or not _args.has("team-main"):
		return null
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/ui/characters/mesh/team_mask.gdshader")
	material.set_shader_parameter("team_mask", _load_stage_texture(path.get_basename() + "_mask.png"))
	material.set_shader_parameter("main_color", Color.html(str(_args["team-main"])))
	material.set_shader_parameter("accent_color", Color.html(str(_args.get("team-accent", "e6b655"))))
	material.set_shader_parameter("navy_value", 0.40)
	return material


func _sprite(parent: Node2D, path: String, z: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = _load_stage_texture(path)
	sprite.material = _palette_material(path)
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprite.visible = false
	sprite.z_index = z
	parent.add_child(sprite)
	return sprite


## Prototype-only rigid modules. The navy helmet keeps a rear-three-quarter eye line; the
## body follows the C rig's chest and hip motion. The existing deforming meshes drive the lower body.
func _pose_premium_body(rig: Node2D, pose: Dictionary) -> void:
	for name in ["hair", "coat_back", "coat_side"]:
		rig._parts[name]["node"].hide()
	var head: Transform2D = pose["bones"]["head"]
	var chest: Transform2D = pose["bones"]["chest"]
	var pelvis: Transform2D = pose["bones"]["pelvis"]
	var head_sprite: Sprite2D = _premium_body["head"]
	var jersey_sprite: Sprite2D = _premium_body["jersey"]
	var facing := cos(deg_to_rad(float(pose["turn"]) - 30.0))
	var neck := head.origin + Vector2(0.0, 4.0)
	var torso_scale := Vector2(lerpf(0.78, 1.0, absf(facing)), 1.0) * (139.0 / 389.0)
	head_sprite.transform = Transform2D(head.get_rotation() + PI * .5, Vector2.ONE * (153.0 / 402.0), 0.0, neck) \
		* Transform2D(0.0, -Vector2(237, 362))
	jersey_sprite.transform = Transform2D(chest.get_rotation() + PI * .5, torso_scale, 0.0, pelvis.origin) \
		* Transform2D(0.0, -Vector2(199, 344))
	head_sprite.show()
	jersey_sprite.show()


## The key drawing shown at clip time `t`: the nearest key in clip time (a swap at the midpoint between two keys).
func _key_at(t: float, keys: Dictionary) -> String:
	var best := ""
	for key in keys:
		if best == "" or absf(float(keys[key]["t"]) - t) < absf(float(keys[best]["t"]) - t):
			best = key
	return best


func _apply_batter(batter: Node2D) -> String:
	if _composite != null:
		return _composite.show_time(batter._shown)
	var variant: String = str(_args["variant"])
	var rig: Node2D = batter.rig
	var pose: Dictionary = batter._pose
	var t: float = batter._shown
	if variant == "a":
		return ""
	if variant == "d":
		rig.visible = false
		_player.transform = rig.transform
		var frames: Dictionary = _art["d_batter"]["frames"]
		var key := _key_at(t, frames)
		for name in frames:
			_sprites[name].visible = name == key
		var info: Dictionary = frames[key]
		var ground: Vector2 = Vector2(pose["bones"]["foot_r"].origin + pose["bones"]["foot_l"].origin) * 0.5
		var scale := float(_art["d_batter"]["units_per_px"])
		var feet := Vector2(info["feet_px"][0], info["feet_px"][1])
		_sprites[key].transform = Transform2D(0.0, Vector2.ONE * scale, 0.0, ground - feet * scale)
		return key
	if not _premium_body.is_empty():
		_pose_premium_body(rig, pose)
	for name in ["arm_r", "arm_l", "hand_r", "hand_l"]:
		rig._parts[name]["node"].visible = false
	for ghost in rig._ghosts:
		ghost.visible = false
	var key := _key_at(t, _art["batter_keys"])
	if t > 2.3:
		key = "ready"  # the clip's return ends in the stance
	for name in _sprites:
		for part in _sprites[name]:
			_sprites[name][part].visible = false
	var parts: Dictionary = _sprites[key]
	var spec: Dictionary = _art["batter_keys"][key]
	var meta: Dictionary = _art_meta(key)
	var lay: Dictionary = meta["layout"]
	var chest: Vector2 = pose["bones"]["chest"].origin
	var shoulders := {"r": Vector2(pose["shoulders"]["r"]), "l": Vector2(pose["shoulders"]["l"])}
	var h := float(meta["grip"]["h_units"])
	var sweet_units := (625.344 - 98.24) / float(_art["px_per_unit"])
	var mid: Vector2
	var axis: Vector2
	var bat_len: float
	if variant == "b":
		# Held key pose: arms, gloves and bat exactly as drawn for the key, moved with the chest (no turn).
		var shift: Vector2 = chest - _v(lay["chest"])
		mid = _v(lay["mid"]) + shift
		axis = _v(lay["axis"])
		bat_len = float(lay["bat_len"])
		shoulders = {"r": _v(lay["shoulders"]["r"]) + shift, "l": _v(lay["shoulders"]["l"]) + shift}
		rig._prop.visible = false
	else:
		# Hybrid: the gloves sit where the drawings put them (eased between the keys, from the chest). Up to the
		# contact the rig's bat is re-aimed from them to the rig's own sweet spot, so it meets the ball as in
		# Build 29; after it the bat eases to the drawn direction.
		mid = chest + _grip_offset(t)
		var sweet: Vector2 = rig.prop_point(pose["prop"], "sweet_px")
		axis = (sweet - mid).normalized()
		for i in 3:
			axis = (sweet - (mid + axis * h)).normalized()
		bat_len = clampf((sweet - (mid + axis * h)).length() / sweet_units, 0.45, 1.05)
		var drawn: Array = _drawn_bat(t)
		axis = Vector2.from_angle(lerp_angle(axis.angle(), float(drawn[1]), float(drawn[0])))
		bat_len = lerpf(bat_len, float(drawn[2]), float(drawn[0]))
	var top := mid + axis * h
	var held := {"grip": top, "axis": axis, "len": bat_len, "width": 1.0, "angle": axis.angle()}
	if variant == "b":
		var bat: Sprite2D = parts["bat"]
		bat.transform = rig.prop_transform(held)
		bat.z_index = int(spec.get("z_bat", 5))
		bat.visible = true
	else:
		rig._prop.transform = rig.prop_transform(held)
		rig._prop.z_index = int(spec.get("z_bat", 5))
	# Grip unit: the two gloves drawn for this pose, centred between the hands, handle along the bat.
	var grip: Sprite2D = parts["grip"]
	var g: Dictionary = meta["grip"]
	var ppu := float(_art["px_per_unit"])
	grip.transform = Transform2D(axis.angle() + PI * 0.5, Vector2.ONE / ppu, 0.0, mid) \
		* Transform2D(0.0, -Vector2(g["mid_px"][0], g["mid_px"][1]))
	grip.z_index = int(spec.get("z_grip", 8))
	grip.visible = true
	# Arms: the drawn shoulder and cuff points fitted onto the rig's shoulder and the glove's cuff (turned, and
	# stretched along the arm by at most STRETCH; the width is kept).
	for side in ["r", "l"]:
		var cuff: Vector2 = grip.transform * Vector2(g["cuff_" + side + "_px"][0], g["cuff_" + side + "_px"][1])
		var want: Vector2 = cuff - Vector2(shoulders[side])
		# Hybrid: of the arm drawings of this key and its neighbours in time, the one whose drawn reach fits the
		# wanted reach best (kept unless another fits clearly better, so it does not flicker); B: the key's own.
		var pick := key if variant == "b" else _pick_arm(side, key, want.length())
		var arm: Sprite2D = _sprites[pick]["arm_" + side]
		var m: Dictionary = _art_meta(pick)["arm_" + side]
		var s_px := Vector2(m["shoulder_px"][0], m["shoulder_px"][1])
		var w_px := Vector2(m["wrist_px"][0], m["wrist_px"][1])
		var drawn := (w_px - s_px) / ppu
		var stretch := clampf(want.length() / maxf(drawn.length(), 0.001), 1.0 - STRETCH, 1.0 + STRETCH)
		var along := drawn.normalized()
		var basis := Transform2D(along, along.orthogonal(), Vector2.ZERO)
		var squash := basis * Transform2D(Vector2(stretch, 0), Vector2(0, 1), Vector2.ZERO) * basis.affine_inverse()
		arm.transform = Transform2D(drawn.angle_to(want), Vector2(shoulders[side])) * squash \
			* Transform2D(0.0, Vector2.ONE / ppu, 0.0, -s_px / ppu)
		_arm_pick[side] = pick
		arm.z_index = int(spec["z_arm_" + side])
		arm.visible = true
		# Fit check: how far the fitted drawing's wrist stays from the glove cuff (0 unless the stretch limit hit).
		var wrist: Vector2 = arm.transform * w_px
		_fit["gap"] = maxf(float(_fit["gap"]), (wrist - cuff).length())
		if absf(stretch - 1.0) > absf(float(_fit["stretch"]) - 1.0):
			_fit["stretch"] = stretch
		_guide_points["shoulder_" + side] = Vector2(shoulders[side])
		_guide_points["elbow_" + side] = arm.transform * Vector2(m["elbow_px"][0], m["elbow_px"][1])
		_guide_points["wrist_" + side] = cuff
	_guide_points["fist_r"] = mid + axis * h
	_guide_points["fist_l"] = mid - axis * h
	_guide_points["sweet"] = mid + axis * (h + bat_len * sweet_units)
	if _guide != null:
		_guide.queue_redraw()
	return key


## Arm drawing for `side`: among the keys next to `key` in clip time, the drawing whose shoulder-to-wrist reach
## needs the least stretch for `reach` units; the current pick stays unless another needs 5 % less.
func _pick_arm(side: String, key: String, reach: float) -> String:
	var order: Array = _art["batter_keys"].keys()
	order.sort_custom(func(a, b): return float(_art["batter_keys"][a]["t"]) < float(_art["batter_keys"][b]["t"]))
	var at := order.find(key)
	var best := ""
	var best_cost := INF
	var current: String = _arm_pick.get(side, "")
	var current_cost := INF
	for i in range(maxi(at - 1, 0), mini(at + 2, order.size())):
		var m: Dictionary = _art_meta(order[i])["arm_" + side]
		var drawn := (Vector2(m["wrist_px"][0], m["wrist_px"][1]) - Vector2(m["shoulder_px"][0], m["shoulder_px"][1])) \
			.length() / float(_art["px_per_unit"])
		var cost := absf(log(reach / maxf(drawn, 0.001)))
		if order[i] == key:
			cost -= 0.02  # the key's own drawing wins a tie
		if cost < best_cost:
			best_cost = cost
			best = order[i]
		if order[i] == current:
			current_cost = cost
	return current if current_cost <= best_cost + 0.05 else best


## [weight of the drawn bat direction, its angle, its length] at clip time t: 0 on "aim" keys, 1 on keys with a
## drawn bat, eased between keys like the gloves.
func _drawn_bat(t: float) -> Array:
	var keys: Array = []
	for key in _art["batter_keys"]:
		var spec: Dictionary = _art["batter_keys"][key]
		var lay: Dictionary = _art_meta(key)["layout"]
		var aim: bool = str(spec["bat"]) == "aim"
		keys.append([float(spec["t"]), 0.0 if aim else 1.0, _v(lay["axis"]).angle(), float(lay["bat_len"])])
	keys.sort_custom(func(a, b): return a[0] < b[0])
	for i in range(1, keys.size()):
		if t <= keys[i][0]:
			var w := smoothstep(keys[i - 1][0], keys[i][0], t) if t > keys[i - 1][0] else 0.0
			return [lerpf(keys[i - 1][1], keys[i][1], w), lerp_angle(keys[i - 1][2], keys[i][2], w),
				lerpf(keys[i - 1][3], keys[i][3], w)]
	return [0.0, 0.0, 1.0]


## Glove centre from the chest at clip time t: the drawings' offsets eased key to key (smoothstep), back to the
## stance offset after the last key. Between keys the hands travel on an arc about the neck (angle and distance
## eased), as a swing carries them round the head, not on a straight line through the shoulders.
func _grip_offset(t: float) -> Vector2:
	var keys: Array = []
	for key in _art["batter_keys"]:
		keys.append([float(_art["batter_keys"][key]["t"]), _v(_art["batter_keys"][key]["grip_offset"])])
	keys.sort_custom(func(a, b): return a[0] < b[0])
	keys.append([2.5, keys[0][1]])
	if t <= keys[0][0]:
		return keys[0][1]
	var neck := Vector2(0.0, float(_art.get("arc_pivot_y", -50.0)))
	for i in range(1, keys.size()):
		if t <= keys[i][0]:
			var w := smoothstep(keys[i - 1][0], keys[i][0], t)
			var a: Vector2 = keys[i - 1][1] - neck
			var b: Vector2 = keys[i][1] - neck
			return neck + Vector2.from_angle(lerp_angle(a.angle(), b.angle(), w)) * lerpf(a.length(), b.length(), w)
	return keys[-1][1]


## Joint layout markers (deliverable 4 guides): shoulder, elbow, wrist cuff, fist centres and the bat line, in
## rig units on top of the fitted drawings.
func _draw_guide() -> void:
	var p := _guide_points
	if p.is_empty():
		return
	var colours := {"r": Color(1.0, 0.3, 0.25), "l": Color(0.2, 0.75, 1.0)}
	for side in ["r", "l"]:
		var c: Color = colours[side]
		_guide.draw_polyline(PackedVector2Array([p["shoulder_" + side], p["elbow_" + side], p["wrist_" + side]]), c, 2.5)
		for joint in ["shoulder_", "elbow_", "wrist_"]:
			_guide.draw_circle(p[joint + side], 4.5, c)
		_guide.draw_circle(p["fist_" + side], 3.5, Color.YELLOW)
	_guide.draw_line(p["fist_l"], p["sweet"], Color(1.0, 0.85, 0.2, 0.9), 2.0)
	_guide.draw_circle(p["sweet"], 5.0, Color(1.0, 0.85, 0.2))


## Joint points shown this frame (rig units): the rig's own for A, the fitted drawings' for B / C (D has none).
func _points(batter: Node2D) -> Dictionary:
	if _composite != null:
		return {"sweet": _a(batter.rig.prop_point(batter._pose["prop"], "sweet_px"))}
	var out := {}
	match str(_args["variant"]):
		"a":
			var pose: Dictionary = batter._pose
			for side in ["r", "l"]:
				out["elbow_" + side] = _a(pose["bones"]["arm_lower_" + side].origin)
				out["fist_" + side] = _a(pose["hands"][side]["at"])
			out["sweet"] = _a(batter.rig.prop_point(pose["prop"], "sweet_px"))
		"b", "c":
			for name in ["elbow_r", "elbow_l", "wrist_r", "wrist_l", "fist_r", "fist_l", "sweet"]:
				if _guide_points.has(name):
					out[name] = _a(_guide_points[name])
	return out


func _art_meta(key: String) -> Dictionary:
	if not _art.has("_meta"):
		_art["_meta"] = JSON.parse_string(FileAccess.get_file_as_string(DIR + "art/meta.json"))
	return _art["_meta"][key]


func _v(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


func _record(batter: Node2D) -> void:
	var t: float = batter._shown
	for key in _art["batter_keys"]:
		var want := float(_art["batter_keys"][key]["t"])
		if _dump.has(key) and absf(float(_dump[key]["clip"]) - want) <= absf(t - want):
			continue
		if absf(t - want) > 0.03:
			continue
		var pose: Dictionary = batter._pose
		var prop: Dictionary = pose["prop"]
		var entry := {"clip": snappedf(t, 0.0001), "turn": snappedf(float(pose["turn"]), 0.01)}
		for name in ["chest", "pelvis", "head"]:
			entry[name] = _a(pose["bones"][name].origin)
		entry["shoulders"] = {"r": _a(pose["shoulders"]["r"]), "l": _a(pose["shoulders"]["l"])}
		entry["hands"] = {"r": _a(pose["hands"]["r"]["at"]), "l": _a(pose["hands"]["l"]["at"])}
		entry["elbows"] = {"r": _a(pose["bones"]["arm_lower_r"].origin), "l": _a(pose["bones"]["arm_lower_l"].origin)}
		entry["grip"] = _a(prop["grip"])
		entry["axis"] = _a(prop["axis"])
		entry["len"] = snappedf(float(prop["len"]), 0.0001)
		entry["tip"] = _a(batter.rig.prop_point(prop, "tip_px"))
		entry["feet"] = _a((pose["bones"]["foot_r"].origin + pose["bones"]["foot_l"].origin) * 0.5)
		entry["layers"] = pose.get("layers", {})
		_dump[key] = entry


func _a(v: Vector2) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01)]


# --- pitcher ------------------------------------------------------------------------------------------------------

func _build_pitcher_layer(pitcher: Node2D) -> void:
	var rig: Node2D = pitcher.rig
	match str(_args["pvariant"]):
		"c":
			_psprites["pitcher_arm"] = _sprite(rig, str(_art["c_pitcher"]["texture"]), int(_art["c_pitcher"]["z"]))
		"d":
			var holder := Node2D.new()
			holder.name = "PitcherFrames"
			rig.get_parent().add_child(holder)
			_psprites["pitcher_holder"] = holder
			for key in _art["d_pitcher"]["frames"]:
				_psprites["pitcher_" + key] = _sprite(holder, str(_art["d_pitcher"]["frames"][key]["texture"]), 0)


func _apply_pitcher(pitcher: Node2D) -> String:
	var rig: Node2D = pitcher.rig
	var t: float = pitcher.shown
	match str(_args["pvariant"]):
		"c":
			var spec: Dictionary = _art["c_pitcher"]
			var arm: Sprite2D = _psprites["pitcher_arm"]
			var on := t >= float(spec["from"]) and t <= float(spec["to"])
			arm.visible = on
			if not on:
				return ""
			for name in rig._parts:
				if str(name).begins_with("arm_r") or str(name).begins_with("hand_r"):
					rig._parts[name]["node"].visible = false
			var pose: Dictionary = pitcher._pose
			var shoulder: Vector2 = pose["bones"]["arm_upper_r"].origin
			var hand: Vector2 = pose["bones"]["arm_lower_r"] * Vector2(58.0, 0.0)
			var ppu := float(spec["px_per_unit"])
			var s_px := _v(spec["shoulder_px"])
			var drawn := (_v(spec["ball_px"]) - s_px) / ppu
			var turn := clampf(drawn.angle_to(hand - shoulder), -deg_to_rad(float(spec["max_turn"])),
				deg_to_rad(float(spec["max_turn"])))
			arm.transform = Transform2D(turn, shoulder) * Transform2D(0.0, Vector2.ONE / ppu, 0.0, -s_px / ppu)
			return "cocked_arm"
		"d":
			rig.visible = false
			var holder: Node2D = _psprites["pitcher_holder"]
			holder.transform = rig.transform
			var frames: Dictionary = _art["d_pitcher"]["frames"]
			var key := _key_at(t, frames)
			var scale := float(_art["d_pitcher"]["units_per_px"])
			for name in frames:
				var sprite: Sprite2D = _psprites["pitcher_" + name]
				sprite.visible = name == key
				var feet := _v(frames[name]["feet_px"])
				sprite.transform = Transform2D(0.0, Vector2.ONE * scale, 0.0, -feet * scale)
			return key
	return ""
