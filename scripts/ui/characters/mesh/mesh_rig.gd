extends Node2D
## 2.5D mesh rig (PB-ANIM-003/004, in the game since PB-INTEGRATION-007: direct batting and practice draw the
## batter and the pitcher with it; prototypes/anim_003 and anim_004 extend this file). One Skeleton2D and, per
## skin, one textured mesh per body part:
##   mesh   Polygon2D skinned by Godot (Skeleton2D weights): legs, arms, hair, ribbon. Joints bend inside one
##          continuous drawing, so knees and elbows never come apart.
##   twist  Polygon2D deformed here on the CPU: the torso drawing wrapped on a cylinder and turned by the turn
##          channel, then skinned like a mesh (pelvis, chest, coat tails). Each twist part belongs to a drawing slot
##          (back, side, later back34); the slot showing follows the turn. R1: across rig.slot_blend degrees
##          either side of a slot edge the next slot fades in over the previous one, which stays opaque below it
##          until the new one is whole (no see-through, no pop).
##   sprite rigid drawings that follow a shoulder (epaulette); hand: the fists, drawn just above the held prop.
##   prop   the held cello or bat, from the driver's grip, angle and foreshortening.
## Meshes are built from the texture: a grid of cells that hold paint, weighted to the part's bones by distance
## (inverse cube) with optional locks from rig.weights. set_skin() swaps all art on the same skeleton.
## R2 (skins/encore_r2, the approved part sheets):
##   - one atlas texture per skin (skin.atlas, part.region); px_per_unit may be [x, y] (the foreshortened arms).
##   - slot sets: skin.slot_sets names each set's source (torso: turn, head: head_turn), its slots and their base
##     angles; a part lists the slots it shows in. Without slot_sets a skin uses rig.slots (R1 skins).
##     A drawing fading out stays opaque under the one fading in; parts with "fade" (tails, ribbons) just fade.
##   - head drawings of another base angle (the side head) are skinned here on the CPU with the head's twist
##     taken relative to their base, so the side face is not narrowed by the turn already drawn into it.
##   - arms: the near (foreshortened) drawing fades in as the driver shortens the arm (pose.arm_share).
##   - grip fists (part.grip) turn with the cello; their drawn handle lies along it.
##   - cello stages (skin.prop_stages): the 70 % and 45 % drawings take over below their cello_len and are
##     scaled the rest of the way, so the length never jumps.
## PB-ANIM-004 (the front-view pitcher reuses this rig unchanged in its batter behaviour):
##   - skins_dir: the skins folder of the rig (assets/characters/mesh/batter|pitcher/skins in the game).
##   - skin.include: a loadout of part sets (body, face, cap, glove) merged in order; each part keeps its folder,
##     so a face or an item swaps by naming another set.
##   - per-part team masks (part.mask) for skins without an atlas.
##   - pose.layers may name any part (legs during the leg lift); without a held prop the fists follow their arms.
## PB-ANIM-004-R1 (the final common pitcher art):
##   - skin.atlas_dir: the folder of a shared atlas (every R1 part set and loadout uses skins/final_atlas), so a face,
##     glove or team swap keeps one texture and one material.
##   - part.ball_states: a hand drawing shows only while pose.ball.state is one of them (the grip hand with the
##     ball drawn in until the release, the open hand after it); part.ball_px / ball_radius_px: the drawn ball,
##     which gives the driver the exact release offset (ball_offset()) and the flight its size (ball_radius()).
##   - arms in two rigid pieces (arm_r_upper, arm_r_lower; one bone each): both hide together when the near
##     drawing takes over (every part named arm_<side>* follows the near share).

## PB-INTEGRATION-007: images come through load_image(): the game's skin folders are imported as Image resources
## (packed by the Android export), prototype folders (.gdignore) are read from the file; both are cached, so every
## rig of a skin shares one atlas texture. skin.team_values: the drawn value of the main / accent colour the team
## shader matches (generic batter); without it the B01 navy and gold.

const SKINS := "res://assets/characters/mesh/batter/skins/"
const TEAM_SHADER := preload("res://scripts/ui/characters/mesh/team_mask.gdshader")
## PB-ANIM-005-R1: most a grip fist turns off the handle's line toward its forearm (grip_angle()).
const GRIP_SLIP := 20.0
const Z := {"seat": -6, "leg": -5, "coat": 0, "epaulette": 1, "hair": 2, "ribbon": 3}

var rig: Dictionary = {}
var skin: Dictionary = {}
## Folder the skins are read from (set before setup()).
var skins_dir := SKINS
var skin_id := ""
var slot := "back"
## Opacity of each drawing slot in the last applied pose (R1 crossfade).
var slot_alpha: Dictionary = {}
var vertex_count := 0
var skeleton: Skeleton2D

var _bones: Dictionary = {}
var _rest: Dictionary = {}
var _order: Array = []
var _parent: Dictionary = {}
var _parts: Dictionary = {}
var _prop: Sprite2D
var _ghosts: Array = []
var _prop_info: Dictionary = {}
var _textures: Dictionary = {}
## Cello stage drawings: [{"node", "info", "below"}], longest first; _prop is stage 0.
var _stages: Array = []
var _atlas: Texture2D
var _atlas_image: Image
var _slot_sets: Dictionary = {}
## Opacity of each slot per slot set in the last applied pose ({"torso": {...}, "head": {...}}).
var set_alpha: Dictionary = {}
## Drawn share of each cello stage in the last pose (tests).
var stage_alpha: Array = []


func setup(rig_data: Dictionary, skin_name: String) -> void:
	rig = rig_data
	skeleton = Skeleton2D.new()
	skeleton.name = "Skeleton"
	add_child(skeleton)
	for bone_data in rig["bones"]:
		var name: String = bone_data[0]
		var head := Vector2(bone_data[2][0], bone_data[2][1])
		var tail := Vector2(bone_data[3][0], bone_data[3][1])
		var global := Transform2D((tail - head).angle(), head)
		_rest[name] = global
		_parent[name] = bone_data[1]
		_order.append(name)
		var bone := Bone2D.new()
		bone.name = name
		bone.set_autocalculate_length_and_angle(false)
		bone.set_length(head.distance_to(tail))
		bone.set_bone_angle(0.0)
		var local: Transform2D = global if bone_data[1] == "" else _rest[bone_data[1]].affine_inverse() * global
		bone.transform = local
		bone.rest = local
		(skeleton if bone_data[1] == "" else _bones[bone_data[1]]).add_child(bone)
		_bones[name] = bone
	set_skin(skin_name)


## Replaces every drawing with another skin's; the skeleton and its pose stay.
func set_skin(skin_name: String) -> void:
	for part in _parts.values():
		part["node"].queue_free()
	for ghost in _ghosts:
		ghost.queue_free()
	for stage in _stages:
		if is_instance_valid(stage["node"]):
			stage["node"].queue_free()
	_parts.clear()
	_ghosts.clear()
	_textures.clear()
	_stages.clear()
	_prop = null
	vertex_count = 0
	skin_id = skin_name
	skin = JSON.parse_string(FileAccess.get_file_as_string(skins_dir + skin_name + "/skin.json"))
	if skin.has("include"):
		# A loadout: the part sets' parts in order (a later set replaces a part of the same name), each from its
		# own folder; the loadout's own parts last.
		var merged := {}
		for set_name in skin["include"]:
			var part_set: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(skins_dir + set_name + "/skin.json"))
			for name in part_set["parts"]:
				var info: Dictionary = part_set["parts"][name]
				info["_dir"] = set_name
				merged[name] = info
		for name in skin.get("parts", {}):
			merged[name] = skin["parts"][name]
		skin["parts"] = merged
	_atlas = null
	_atlas_image = null
	if skin.has("atlas"):
		_atlas_image = load_image(_atlas_path(str(skin["atlas"])))
		_atlas = load_texture(_atlas_path(str(skin["atlas"])))
	_slot_sets = skin.get("slot_sets", {"torso": {"source": "turn", "slots": rig["slots"], "base": rig["slot_base"]}})
	for name in skin["parts"]:
		var info: Dictionary = skin["parts"][name]
		var image: Image
		var texture: Texture2D
		if _atlas != null:
			var r: Array = info["region"]
			image = _atlas_image.get_region(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])))
			texture = _atlas
		else:
			var path := skins_dir + str(info.get("_dir", skin_name)) + "/" + str(info["texture"])
			image = load_image(path)
			texture = load_texture(path)
		_textures[name] = texture
		match str(info["kind"]):
			"mesh", "twist":
				_build_mesh(name, info, image, texture)
			"sprite", "hand":
				_build_sprite(name, info, texture)
			"prop":
				_build_prop(info, texture)
	for stage_info in skin.get("prop_stages", []):
		if str(stage_info["part"]) != "cello" and skin["parts"].has(stage_info["part"]):
			_add_stage(skin["parts"][stage_info["part"]], float(stage_info["below"]))


## A file of the skin's atlas folder (skin.atlas_dir, else the skin's own folder).
func _atlas_path(file: String) -> String:
	return skins_dir + str(skin.get("atlas_dir", skin_id)) + "/" + file


## The drawn ball of the grip hand: its centre from the wrist in the forearm's frame (x along the forearm), rig
## units at hand scale 1 (the driver turns and scales it like the hand). Vector2.INF when no hand draws a ball.
func ball_offset() -> Vector2:
	for name in _parts:
		var info: Dictionary = _parts[name]["info"]
		if info.has("ball_px"):
			var bone: String = _parts[name]["bones"][0]
			var bind: Transform2D = _parts[name]["bind"]
			var inv: Transform2D = _rest[bone].affine_inverse()
			return inv * (bind * Vector2(info["ball_px"][0], info["ball_px"][1])) - inv * _tail(bone)
	return Vector2.INF


## Where the visible grip hand draws its ball now (this node's space, after apply()); Vector2.INF when no part with
## a drawn ball is showing.
func drawn_ball_point() -> Vector2:
	for name in _parts:
		var info: Dictionary = _parts[name]["info"]
		var node: CanvasItem = _parts[name]["node"]
		if info.has("ball_px") and node.visible:
			return (node as Node2D).transform * Vector2(info["ball_px"][0], info["ball_px"][1])
	return Vector2.INF


## Radius of the drawn ball in rig units (0 without one).
func ball_radius() -> float:
	for name in _parts:
		var info: Dictionary = _parts[name]["info"]
		if info.has("ball_radius_px"):
			return float(info["ball_radius_px"]) / _ppu(info).x
	return 0.0


## Atlas offset of a part (zero without an atlas).
func _region_offset(info: Dictionary) -> Vector2:
	if _atlas == null or not info.has("region"):
		return Vector2.ZERO
	return Vector2(float(info["region"][0]), float(info["region"][1]))


func _ppu(info: Dictionary) -> Vector2:
	var v: Variant = info["px_per_unit"]
	return Vector2(float(v[0]), float(v[1])) if v is Array else Vector2(float(v), float(v))


func _set_region(sprite: Sprite2D, info: Dictionary) -> void:
	if _atlas != null and info.has("region"):
		var r: Array = info["region"]
		sprite.region_enabled = true
		sprite.region_rect = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))


func _build_mesh(name: String, info: Dictionary, image: Image, texture: Texture2D) -> void:
	var ppu2 := _ppu(info)
	var ppu := ppu2.x
	var step := maxf(4.0, float(info["cell"]) * ppu)
	var size := image.get_size()
	var cols := ceili(size.x / step)
	var rows := ceili(size.y / step)
	var index := {}
	var uv := PackedVector2Array()
	var polygons := []
	for j in rows:
		for i in cols:
			var cell := Rect2i(int(i * step) - 1, int(j * step) - 1, int(step) + 3, int(step) + 3).intersection(
				Rect2i(Vector2i.ZERO, size))
			if cell.size.x <= 0 or cell.size.y <= 0 or image.get_region(cell).is_invisible():
				continue
			var quad := PackedInt32Array()
			for corner in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]:
				if not index.has(corner):
					index[corner] = uv.size()
					uv.append(Vector2(minf(corner.x * step, size.x), minf(corner.y * step, size.y)))
				quad.append(index[corner])
			polygons.append(quad)
	var anchor_px := Vector2(info["anchor_px"][0], info["anchor_px"][1])
	var anchor_unit := Vector2(info["anchor_unit"][0], info["anchor_unit"][1])
	var points := PackedVector2Array()
	for p in uv:
		points.append(anchor_unit + (p - anchor_px) / ppu2)
	var offset := _region_offset(info)
	if offset != Vector2.ZERO:
		for i in uv.size():
			uv[i] += offset
	var bones: Array = info["bones"]
	var weights := _weights(name, points, bones, info)
	var poly := Polygon2D.new()
	poly.name = name
	poly.texture = texture
	poly.polygon = points
	poly.uv = uv
	poly.polygons = polygons
	poly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(poly)
	var slot_set := str(info.get("slot_set", "torso"))
	var slots: Array = info.get("slots", [] if str(info.get("slot", "")) == "" else [info["slot"]])
	var part := {"node": poly, "info": info, "kind": info["kind"], "slot": "" if slots.is_empty() else str(slots[0]),
		"slots": slots, "set": slot_set, "rest": points, "bones": bones, "weights": weights, "cpu": false}
	# A head drawing of another base angle is skinned on the CPU (its twist is taken relative to that base).
	if info["kind"] == "mesh" and slot_set == "head" and not slots.is_empty() \
			and absf(_slot_base(slot_set, str(slots[0]))) > 0.5:
		part["cpu"] = true
	if info["kind"] == "mesh" and not part["cpu"]:
		poly.skeleton = poly.get_path_to(skeleton)
		for b in bones.size():
			poly.add_bone(skeleton.get_path_to(_bones[bones[b]]), weights[b])
	_parts[name] = part
	vertex_count += points.size()
	poly.z_index = _base_z(name, info)


func _slot_base(set_name: String, slot_name: String) -> float:
	return float(_slot_sets.get(set_name, {}).get("base", {}).get(slot_name, 0.0))


## Inverse-cube distance to each bone's bind segment, normalised; rig.weights[name].lock makes a bone own every
## vertex above a height, blending out over a band.
func _weights(name: String, points: PackedVector2Array, bones: Array, info: Dictionary = {}) -> Array:
	var out := []
	for b in bones:
		out.append(PackedFloat32Array())
		out[-1].resize(points.size())
	var rule: Dictionary = rig.get("weights", {}).get(name, {})
	if info.has("weights_lock"):
		rule = {"lock": info["weights_lock"]}
	for v in points.size():
		var p := points[v]
		var total := 0.0
		var raw := []
		for b in bones:
			var head: Vector2 = _rest[b].origin
			var tail: Vector2 = _tail(b)
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, head, tail))
			var w := 1.0 / pow(d + 3.0, 3.0)
			raw.append(w)
			total += w
		for b in bones.size():
			out[b][v] = raw[b] / total
		if rule.has("lock") and bones.has(rule["lock"][0]):
			var top := float(rule["lock"][1])
			var bottom := float(rule["lock"][2])
			var own := clampf((bottom - p.y) / (bottom - top), 0.0, 1.0)
			var locked := bones.find(rule["lock"][0])
			for b in bones.size():
				out[b][v] = out[b][v] * (1.0 - own) + (own if b == locked else 0.0)
	return out


func _tail(bone: String) -> Vector2:
	for b in rig["bones"]:
		if b[0] == bone:
			return Vector2(b[3][0], b[3][1])
	return _rest[bone].origin


func _build_sprite(name: String, info: Dictionary, texture: Texture2D) -> void:
	var sprite := Sprite2D.new()
	sprite.name = name
	sprite.texture = texture
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_set_region(sprite, info)
	var ppu := _ppu(info).x
	var anchor_px := Vector2(info["anchor_px"][0], info["anchor_px"][1])
	var anchor_unit := Vector2(info["anchor_unit"][0], info["anchor_unit"][1])
	var bind := Transform2D(0.0, Vector2.ONE / ppu, 0.0, anchor_unit - anchor_px / ppu)
	add_child(sprite)
	var slots: Array = info.get("slots", [] if str(info.get("slot", "")) == "" else [info["slot"]])
	_parts[name] = {"node": sprite, "info": info, "kind": info["kind"], "slot": "" if slots.is_empty() else str(slots[0]),
		"slots": slots, "set": str(info.get("slot_set", "torso")), "bind": bind, "bones": info["bones"]}
	sprite.z_index = _base_z(name, info)


func _build_prop(info: Dictionary, texture: Texture2D) -> void:
	_prop_info = info
	for i in 3:
		var ghost := Sprite2D.new()
		ghost.texture = texture
		ghost.centered = false
		ghost.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ghost.visible = false
		_set_region(ghost, info)
		add_child(ghost)
		_ghosts.append(ghost)
	_prop = Sprite2D.new()
	_prop.name = "prop"
	_prop.texture = texture
	_prop.centered = false
	_prop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_set_region(_prop, info)
	add_child(_prop)
	_stages.append({"node": _prop, "info": info, "below": 9.0, "len": 1.0, "width": 1.0})


## A shorter drawing of the held prop (cello 70 %, 45 %) that takes over below `below` cello_len.
func _add_stage(info: Dictionary, below: float) -> void:
	var sprite := Sprite2D.new()
	sprite.name = "prop_" + str(info.get("len", below))
	sprite.texture = _atlas
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_set_region(sprite, info)
	sprite.visible = false
	add_child(sprite)
	_stages.append({"node": sprite, "info": info, "below": below, "len": float(info["len"]),
		"width": float(info["width"])})


func _base_z(name: String, info: Dictionary) -> int:
	if info.has("z"):
		return int(info["z"])
	if name.begins_with("leg"):
		return Z["leg"]
	if name.begins_with("coat"):
		return Z["coat"]
	for key in Z:
		if name.begins_with(key):
			return Z[key]
	return int(info.get("layer", 0))


## Poses the skeleton and every drawing from a driver pose (swing_driver.gd pose_at()).
func apply(pose: Dictionary) -> void:
	var globals: Dictionary = pose["bones"]
	for name in _order:
		var parent: String = _parent[name]
		_bones[name].transform = globals[name] if parent == "" else globals[parent].affine_inverse() * globals[name]
	var turn := float(pose["turn"])
	set_alpha.clear()
	var set_order := {}
	for set_name in _slot_sets:
		var source := str(_slot_sets[set_name].get("source", "turn"))
		set_alpha[set_name] = slot_weights(float(pose.get(source, turn)), _slot_sets[set_name]["slots"],
			float(_slot_sets[set_name].get("blend", rig.get("slot_blend", 0.0))))
		set_order[set_name] = _sorted_slots(_slot_sets[set_name]["slots"])
	slot_alpha = set_alpha.get("torso", {})
	slot = ""
	for slot_name in slot_alpha:
		if slot == "" or float(slot_alpha[slot_name]) >= float(slot_alpha[slot]):
			slot = slot_name
	var layers: Dictionary = pose.get("layers", {})
	var near := _near_weights(pose)
	for name in _parts:
		var part: Dictionary = _parts[name]
		var node: CanvasItem = part["node"]
		var alpha := 1.0
		var weights: Dictionary = set_alpha.get(part["set"], {})
		var order: Array = set_order.get(part["set"], [])
		if not part["slots"].is_empty():
			alpha = 0.0
			for slot_name in part["slots"]:
				alpha += float(weights.get(slot_name, 0.0))
			alpha = minf(alpha, 1.0)
			# A slot fading out stays opaque under the one fading in; tails, ribbons and a lone drawing fade.
			if part["kind"] in ["twist", "mesh"] and not part["info"].get("fade", false) and alpha > 0.0 \
					and _covered(part["slots"][-1], order, weights):
				alpha = 1.0
		# A slot set with "swap" (PB-ANIM-004 pitcher) does not fade: the drawing of the strongest slot shows; a
		# "fill" drawing of another shown slot stays opaque beneath it, so no gap opens while the turn crosses over.
		var top_slot := ""
		if bool(_slot_sets.get(part["set"], {}).get("swap", false)) and not part["slots"].is_empty():
			top_slot = _strongest(weights)
			if part["slots"].has(top_slot):
				alpha = 1.0
			elif alpha > 0.0 and part["info"].get("fill", false):
				alpha = 1.0
			else:
				alpha = 0.0
		if part["info"].has("ball_states") and pose.has("ball"):
			if not (part["info"]["ball_states"] as Array).has(str(pose["ball"]["state"])):
				alpha = 0.0
		var arm := _arm_side(name)
		if arm != "" and near.has(arm):
			var share: float = near[arm]
			if str(name).ends_with("_near"):
				alpha *= share
			elif share >= 0.999:
				alpha = 0.0
		node.visible = alpha > 0.001
		node.modulate.a = alpha
		if not node.visible:
			continue
		# Back to the drawing's own order first, so a layer one key sets does not stick after it.
		if not part.has("z0"):
			part["z0"] = node.z_index
		node.z_index = part["z0"]
		match str(part["kind"]):
			"twist":
				_deform(part, globals, turn, float(pose["hips"]))
			"sprite":
				_place_shoulder_sprite(part, globals, pose)
			"hand":
				_place_hand(part, globals, pose)
			"mesh":
				if part["cpu"]:
					_skin_relative(part, globals, pose)
		if part["kind"] == "twist" and part["slot"] != "" and not part["info"].has("z"):
			node.z_index = Z["coat"] + order.find(part["slot"])
		if arm != "":
			node.z_index = int(layers.get("arm_" + arm, 6 if arm == "r" else -4))
		elif name.begins_with("hand_"):
			# On the handle (above the cello) and over its own sleeve; the top hand over the bottom one. Without a
			# held prop (the pitcher) a hand just stays over its own arm.
			var side: String = name.substr(5, 1)
			var prop_z := int(layers.get("cello", 5)) if is_instance_valid(_prop) else -1000
			node.z_index = maxi(prop_z, int(layers.get("arm_" + side, 6 if side == "r" else -4))) \
				+ (2 if side == "r" else 1)
		elif layers.has(name):
			node.z_index = int(layers[name])
		if top_slot != "":
			if part["kind"] == "twist" and not part["info"].has("z"):
				node.z_index = Z["coat"] + (order.size() if part["slots"].has(top_slot) else order.find(part["slot"]))
			elif not part["slots"].has(top_slot):
				node.z_index -= 1
	if is_instance_valid(_prop):
		_place_stages(pose["prop"], int(layers.get("cello", 5)))


func _strongest(weights: Dictionary) -> String:
	var best := ""
	for slot_name in weights:
		if best == "" or float(weights[slot_name]) > float(weights[best]):
			best = slot_name
	return best


func _arm_side(name: String) -> String:
	if name.begins_with("arm_r"):
		return "r"
	if name.begins_with("arm_l"):
		return "l"
	return ""


## Share of the near (foreshortened) arm drawing per side, from the driver's arm length share; empty when the skin
## has no near drawings.
func _near_weights(pose: Dictionary) -> Dictionary:
	var out := {}
	if not skin.has("arm_near") or not pose.has("arm_share"):
		return out
	var from := float(skin["arm_near"]["from"])
	var to := float(skin["arm_near"]["to"])
	for side in ["r", "l"]:
		if _parts.has("arm_%s_near" % side):
			out[side] = smoothstep(from, to, float(pose["arm_share"].get(side, 1.0)))
	return out


func _sorted_slots(slots: Dictionary) -> Array:
	var names: Array = slots.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return float(slots[a][0]) < float(slots[b][0]))
	return names


## Cello stage weights for a length share: each shorter drawing takes over below its `below` (smoothstep over
## skin.prop_stage_blend either side). Returns one weight per stage (longest first, summing to 1).
func stage_weights(length: float) -> Array:
	var band := float(skin.get("prop_stage_blend", 0.05))
	var out := []
	var rest := 1.0
	for i in range(_stages.size() - 1, -1, -1):
		var below := float(_stages[i]["below"])
		var w := 1.0 if i == 0 else 1.0 - smoothstep(below - band, below + band, length)
		out.push_front(rest * w)
		rest *= 1.0 - w
	return out


## Places every cello stage: the drawing whose range holds the length shows; across a switch the newer one fades in
## over the older, which stays opaque until the new one is half in. Each stage is scaled from its own drawn length and
## width to the driver's, so the cello never jumps in size.
func _place_stages(prop: Dictionary, z: int) -> void:
	var length := float(prop["len"])
	if _stages.size() == 1:
		length = maxf(length, float(rig.get("prop_flat_min_len", 0.0)))
	var weights := stage_weights(length)
	stage_alpha = weights
	# Across a switch both drawings show at twice their weight: the longer (drawn first, below) stays opaque until
	# the shorter one (drawn later, above) is half in, then fades out under it.
	for i in _stages.size():
		var node: Sprite2D = _stages[i]["node"]
		var a := clampf(float(weights[i]) * 2.0, 0.0, 1.0)
		node.visible = a > 0.001
		if not node.visible:
			continue
		node.self_modulate.a = a
		node.transform = _stage_transform(prop, i, length)
		node.z_index = z


func _stage_transform(prop: Dictionary, index: int, length: float) -> Transform2D:
	var stage: Dictionary = _stages[index]
	var info: Dictionary = stage["info"]
	var p := prop.duplicate()
	p["len"] = length / float(stage["len"])
	p["width"] = float(prop.get("width", 1.0)) / float(stage["width"])
	return _prop_matrix(p, info)


## Opacity per drawing slot for a turn: slots in order of their start angle; inside rig.slot_blend degrees of
## an edge the upper slot fades in (smoothstep). `slots` defaults to rig.slots (the torso), `band` to rig.slot_blend
## (a slot set may give its own "blend").
func slot_weights(turn: float, slots: Dictionary = {}, band: float = -1.0) -> Dictionary:
	if slots.is_empty():
		slots = rig["slots"]
	if band < 0.0:
		band = float(rig.get("slot_blend", 0.0))
	var names := _sorted_slots(slots)
	var out := {}
	for i in names.size():
		var span: Array = slots[names[i]]
		var start := float(span[0])
		var end := float(span[1])
		var fade_in := 1.0 if i == 0 or band <= 0.0 else smoothstep(start - band, start + band, turn)
		var fade_out := 1.0 if i == names.size() - 1 or band <= 0.0 else 1.0 - smoothstep(end - band, end + band, turn)
		if band <= 0.0:
			fade_in = 1.0 if i == 0 or turn >= start else 0.0
			fade_out = 1.0 if i == names.size() - 1 or turn < end else 0.0
		out[names[i]] = clampf(minf(fade_in, fade_out), 0.0, 1.0)
	return out


## True when the slot after `slot_name` is partly shown (so this one stays opaque beneath it).
func _covered(slot_name: String, order: Array, weights: Dictionary) -> bool:
	var i := order.find(slot_name)
	return i >= 0 and i + 1 < order.size() and float(weights[order[i + 1]]) > 0.0 \
		and float(weights[order[i + 1]]) < 1.0


## A fist on its grip point (pose.hands), turned as the driver says; without pose.hands, rigid on the forearm.
func _place_hand(part: Dictionary, globals: Dictionary, pose: Dictionary) -> void:
	var bone: String = part["bones"][0]
	var rigid: Transform2D = globals[bone] * _rest[bone].affine_inverse() * part["bind"]
	var side: String = str(part["node"].name).substr(5, 1)
	if not pose.has("hands") or not pose["hands"].has(side):
		part["node"].transform = rigid
		return
	var hand: Dictionary = pose["hands"][side]
	var wrist_bind: Vector2 = _tail(bone)
	# The rest pose of the fist about the forearm end, turned to the driver's angle, placed on the grip.
	var about: Transform2D = _rest[bone].affine_inverse() * part["bind"]
	var angle := float(hand["angle"])
	if part["info"].get("grip", false):
		angle = grip_angle(part["info"], hand, pose["prop"])
	var turn := Transform2D(angle, Vector2.ONE * float(hand.get("scale", 1.0)), 0.0, hand["at"])
	var pivot := Transform2D(0.0, -((_rest[bone] as Transform2D).affine_inverse() * wrist_bind))
	part["node"].transform = turn * pivot * about


## A grip fist (drawn around the handle, handle up the texture, toward the cello) turns with the cello. PB-ANIM-005-R1:
## where that turn bends the wrist past the driver's hand angle (constrained arms give hand.bat_turn), the fist
## slips toward its forearm by at most GRIP_SLIP degrees: the handle crosses the fist a little off its drawn line
## instead of the wrist folding.
static func grip_angle(info: Dictionary, hand: Dictionary, prop: Dictionary) -> float:
	var slip := clampf(float(hand.get("bat_turn", 0.0)), -deg_to_rad(GRIP_SLIP), deg_to_rad(GRIP_SLIP))
	return (prop["axis"] as Vector2).angle() + PI + deg_to_rad(float(info.get("grip_turn", 0.0))) - slip


## Positions the held prop: grip on the hands, texture axis along the cello angle, shortened along its axis.
func _place_prop(prop: Dictionary, sprite: Sprite2D) -> void:
	sprite.transform = prop_transform(prop)


func prop_transform(prop: Dictionary) -> Transform2D:
	return _prop_matrix(prop, _prop_info)


func _prop_matrix(prop: Dictionary, info: Dictionary) -> Transform2D:
	var ppu := _ppu(info).x
	var grip_px := Vector2(info["grip_px"][0], info["grip_px"][1])
	var axis_tex := Vector2(info["axis"][0], info["axis"][1])
	var world_axis: Vector2 = prop["axis"]
	var align := Transform2D(-axis_tex.angle(), Vector2.ZERO)
	var stretch := Transform2D(Vector2(float(prop["len"]), 0), Vector2(0, float(prop.get("width", 1.0))), Vector2.ZERO)
	var place := Transform2D(world_axis.angle(), prop["grip"])
	return place * stretch * align * Transform2D(0.0, Vector2.ONE / ppu, 0.0, -grip_px / ppu)


## Rig-unit point of a texture pixel of the prop (tip, sweet spot) for a driver pose.
func prop_point(prop: Dictionary, key: String) -> Vector2:
	var p: Array = _prop_info[key]
	return prop_transform(prop) * Vector2(p[0], p[1])


## Ghost copies of the prop for the smear frames: poses are older driver poses, strength 0..1.
func set_ghosts(props: Array, strength: float) -> void:
	for i in _ghosts.size():
		var ghost: Sprite2D = _ghosts[i]
		ghost.visible = strength > 0.01 and i < props.size()
		if not ghost.visible:
			continue
		# A ghost copies the stage drawing its own length would show.
		var length := float(props[i]["len"])
		var weights := stage_weights(length)
		var pick := 0
		for k in weights.size():
			if weights[k] > weights[pick]:
				pick = k
		var info: Dictionary = _stages[pick]["info"]
		if _atlas != null and info.has("region"):
			_set_region(ghost, info)
		ghost.transform = _stage_transform(props[i], pick, length) if _stages.size() > 1 else prop_transform(props[i])
		ghost.z_index = _prop.z_index
		ghost.self_modulate = Color(1.0, 0.96, 0.85, strength * (0.5 - 0.14 * i))


func _place_shoulder_sprite(part: Dictionary, globals: Dictionary, pose: Dictionary) -> void:
	var chest: Transform2D = globals["chest"] * _rest["chest"].affine_inverse()
	var side := "r" if str(part["node"].name).ends_with("_r") else "l"
	var bind_shoulder: Vector2 = _rest["arm_upper_" + side].origin
	var now: Vector2 = pose["shoulders"][side]
	var shift := Transform2D(0.0, now - chest * bind_shoulder)
	var narrow := Transform2D(0.0, Vector2(lerpf(0.7, 1.0, absf(cos(deg_to_rad(float(pose["turn"]))))), 1.0), 0.0,
		Vector2.ZERO)
	var about := Transform2D(0.0, bind_shoulder)
	part["node"].transform = shift * chest * about * narrow * about.affine_inverse() * part["bind"]


## The torso turn: every rest vertex is wrapped on a cylinder about the spine and turned (the chest by the
## shoulder turn, the pelvis and coat tails by the hips), then skinned on the CPU.
func _deform(part: Dictionary, globals: Dictionary, turn: float, hips: float) -> void:
	var base := float(rig["slot_base"].get(part["slot"], 0.0))
	var radius := float(rig["torso_radius"])
	var centre: float = _rest["chest"].origin.x
	var rest: PackedVector2Array = part["rest"]
	var bones: Array = part["bones"]
	var weights: Array = part["weights"]
	var chest_index := bones.find("chest")
	var skins := []
	for b in bones:
		skins.append(globals[b] * _rest[b].affine_inverse())
	var turn_rad := deg_to_rad(turn - base)
	var hips_rad := deg_to_rad(hips - base)
	var out := PackedVector2Array()
	out.resize(rest.size())
	for v in rest.size():
		var p := rest[v]
		var share: float = weights[chest_index][v] if chest_index >= 0 else 0.0
		var angle := lerpf(hips_rad, turn_rad, share)
		var rel := p.x - centre
		var around := asin(clampf(rel / radius, -1.0, 1.0))
		var excess := rel - radius * sin(around)
		var turned := Vector2(centre + radius * sin(clampf(around + angle, -PI * 0.5, PI * 0.5)) + excess * cos(angle), p.y)
		var q := Vector2.ZERO
		for b in bones.size():
			var w: float = weights[b][v]
			if w > 0.0005:
				q += (skins[b] * turned) * w
		out[v] = q
	part["node"].polygon = out


## CPU skinning of a head drawing of base angle B: every bone of the head's subtree gets the narrowing for
## (head_turn - B) instead of head_turn (pose.head_twist from the driver), with the same sideways shift.
func _skin_relative(part: Dictionary, globals: Dictionary, pose: Dictionary) -> void:
	var info: Dictionary = pose.get("head_twist", {})
	var fix := Transform2D.IDENTITY
	if not info.is_empty():
		var base := deg_to_rad(_slot_base(part["set"], part["slot"]))
		var centre := float(info["centre"])
		var angle := float(info["angle"])
		var radius := float(info["radius"])
		# Narrowed for the turn left beyond its base, but carried sideways exactly like the back drawing, so the
		# two sit on each other while they cross-fade.
		var squeeze := cos(clampf(angle - base, -1.4, 1.4))
		var relative := Transform2D(Vector2(squeeze, 0), Vector2(0, 1),
			Vector2(centre + radius * sin(angle) - centre * squeeze, 0))
		fix = relative * twist(centre, angle, radius).affine_inverse()
	var rest: PackedVector2Array = part["rest"]
	var bones: Array = part["bones"]
	var weights: Array = part["weights"]
	var skins := []
	for b in bones:
		skins.append(fix * globals[b] * _rest[b].affine_inverse())
	var out := PackedVector2Array()
	out.resize(rest.size())
	for v in rest.size():
		var q := Vector2.ZERO
		for b in bones.size():
			var w: float = weights[b][v]
			if w > 0.0005:
				q += (skins[b] * rest[v]) * w
		out[v] = q
	part["node"].polygon = out


## Same affine stand-in for a turn about a vertical axis as the driver's (swing_driver.gd twist()).
static func twist(centre: float, angle: float, radius: float) -> Transform2D:
	var squeeze := cos(clampf(angle, -1.4, 1.4))
	return Transform2D(Vector2(squeeze, 0), Vector2(0, 1), Vector2(centre + radius * sin(angle) - centre * squeeze, 0))


## Team colours on the coat and trim (skins with a mask atlas only): one shared material, so batching holds.
func set_team(main: Color, accent: Color) -> bool:
	if _atlas == null:
		return _set_part_masks(main, accent)
	if not skin.has("mask"):
		return false
	var material := _team_material(load_texture(_atlas_path(str(skin["mask"]))), main, accent)
	for part in _parts.values():
		part["node"].material = material
	for stage in _stages:
		stage["node"].material = material
	return true


## Skins without an atlas: each part with its own mask (part.mask, same size as its texture) gets a material.
func _set_part_masks(main: Color, accent: Color) -> bool:
	var any := false
	for name in _parts:
		var info: Dictionary = _parts[name]["info"]
		if not info.has("mask"):
			continue
		var path := skins_dir + str(info.get("_dir", skin_id)) + "/" + str(info["mask"])
		_parts[name]["node"].material = _team_material(load_texture(path), main, accent)
		any = true
	return any


func _team_material(mask: Texture2D, main: Color, accent: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = TEAM_SHADER
	material.set_shader_parameter("team_mask", mask)
	material.set_shader_parameter("main_color", main)
	material.set_shader_parameter("accent_color", accent)
	var values: Array = skin.get("team_values", [])
	if values.size() == 2:
		material.set_shader_parameter("navy_value", float(values[0]))
		material.set_shader_parameter("gold_value", float(values[1]))
	return material


static var _images: Dictionary = {}
static var _image_textures: Dictionary = {}


## An image of a skin folder: an imported Image resource (game skins), else the file itself (prototype skins).
static func load_image(path: String) -> Image:
	if not _images.has(path):
		var image: Image = null
		if ResourceLoader.exists(path):
			var resource := load(path)
			image = resource if resource is Image else (resource as Texture2D).get_image()
		else:
			image = Image.load_from_file(ProjectSettings.globalize_path(path))
		_images[path] = image
	return _images[path]


## One texture per image path, shared by every rig of the skin (one atlas upload, batching across rigs).
static func load_texture(path: String) -> Texture2D:
	if not _image_textures.has(path):
		_image_textures[path] = ImageTexture.create_from_image(load_image(path))
	return _image_textures[path]


func bone_global(name: String) -> Transform2D:
	return _bones[name].get_relative_transform_to_parent(skeleton) if _bones.has(name) else Transform2D.IDENTITY


func part_names() -> Array:
	return _parts.keys()


func has_prop() -> bool:
	return is_instance_valid(_prop)
