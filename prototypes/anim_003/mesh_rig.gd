extends Node2D
## PB-ANIM-003 PoC mesh rig (prototype only; matches never load it). One Skeleton2D for the back-view batter and,
## per skin, one textured mesh per body part:
##   mesh   Polygon2D skinned by Godot (Skeleton2D weights): legs, arms, hair, ribbon. Joints bend inside one
##          continuous drawing, so knees and elbows never come apart.
##   twist  Polygon2D deformed here on the CPU: the torso drawing wrapped on a cylinder and turned by the turn
##          channel, then skinned like a mesh (pelvis, chest, coat tails). Each twist part belongs to a drawing slot
##          (back, side); the slot showing follows the turn.
##   sprite rigid drawings that follow a shoulder (epaulette); hand: the fists, drawn just above the held prop.
##   prop   the held cello or bat, from the driver's grip, angle and foreshortening.
## Meshes are built from the texture: a grid of cells that hold paint, weighted to the part's bones by distance
## (inverse cube) with optional locks from rig.weights. set_skin() swaps all art on the same skeleton.

const SKINS := "res://prototypes/anim_003/skins/"
const Z := {"seat": -6, "leg": -5, "coat": 0, "epaulette": 1, "hair": 2, "ribbon": 3}

var rig: Dictionary = {}
var skin: Dictionary = {}
var skin_id := ""
var slot := "back"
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
	if is_instance_valid(_prop):
		_prop.queue_free()
	_parts.clear()
	_ghosts.clear()
	_textures.clear()
	vertex_count = 0
	skin_id = skin_name
	skin = JSON.parse_string(FileAccess.get_file_as_string(SKINS + skin_name + "/skin.json"))
	for name in skin["parts"]:
		var info: Dictionary = skin["parts"][name]
		var image := Image.load_from_file(ProjectSettings.globalize_path(SKINS + skin_name + "/" + info["texture"]))
		var texture := ImageTexture.create_from_image(image)
		_textures[name] = texture
		match str(info["kind"]):
			"mesh", "twist":
				_build_mesh(name, info, image, texture)
			"sprite", "hand":
				_build_sprite(name, info, texture)
			"prop":
				_build_prop(info, texture)


func _build_mesh(name: String, info: Dictionary, image: Image, texture: Texture2D) -> void:
	var ppu := float(info["px_per_unit"])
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
		points.append(anchor_unit + (p - anchor_px) / ppu)
	var bones: Array = info["bones"]
	var weights := _weights(name, points, bones)
	var poly := Polygon2D.new()
	poly.name = name
	poly.texture = texture
	poly.polygon = points
	poly.uv = uv
	poly.polygons = polygons
	poly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(poly)
	var part := {"node": poly, "info": info, "kind": info["kind"], "slot": str(info.get("slot", "")),
		"rest": points, "bones": bones, "weights": weights}
	if info["kind"] == "mesh":
		poly.skeleton = poly.get_path_to(skeleton)
		for b in bones.size():
			poly.add_bone(skeleton.get_path_to(_bones[bones[b]]), weights[b])
	_parts[name] = part
	vertex_count += points.size()
	poly.z_index = _base_z(name, info)


## Inverse-cube distance to each bone's bind segment, normalised; rig.weights[name].lock makes a bone own every
## vertex above a height, blending out over a band.
func _weights(name: String, points: PackedVector2Array, bones: Array) -> Array:
	var out := []
	for b in bones:
		out.append(PackedFloat32Array())
		out[-1].resize(points.size())
	var rule: Dictionary = rig.get("weights", {}).get(name, {})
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
	var ppu := float(info["px_per_unit"])
	var anchor_px := Vector2(info["anchor_px"][0], info["anchor_px"][1])
	var anchor_unit := Vector2(info["anchor_unit"][0], info["anchor_unit"][1])
	var bind := Transform2D(0.0, Vector2.ONE / ppu, 0.0, anchor_unit - anchor_px / ppu)
	add_child(sprite)
	_parts[name] = {"node": sprite, "info": info, "kind": info["kind"], "slot": str(info.get("slot", "")),
		"bind": bind, "bones": info["bones"]}
	sprite.z_index = _base_z(name, info)


func _build_prop(info: Dictionary, texture: Texture2D) -> void:
	_prop_info = info
	for i in 3:
		var ghost := Sprite2D.new()
		ghost.texture = texture
		ghost.centered = false
		ghost.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ghost.visible = false
		add_child(ghost)
		_ghosts.append(ghost)
	_prop = Sprite2D.new()
	_prop.name = "prop"
	_prop.texture = texture
	_prop.centered = false
	_prop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_prop)


func _base_z(name: String, info: Dictionary) -> int:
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
	slot = "back"
	for slot_name in rig["slots"]:
		var span: Array = rig["slots"][slot_name]
		if turn >= float(span[0]) and turn < float(span[1]):
			slot = slot_name
	var layers: Dictionary = pose.get("layers", {})
	for name in _parts:
		var part: Dictionary = _parts[name]
		var node: CanvasItem = part["node"]
		node.visible = part["slot"] == "" or part["slot"] == slot
		if not node.visible:
			continue
		match str(part["kind"]):
			"twist":
				_deform(part, globals, turn, float(pose["hips"]))
			"sprite":
				_place_shoulder_sprite(part, globals, pose)
			"hand":
				var bone: String = part["bones"][0]
				node.transform = globals[bone] * _rest[bone].affine_inverse() * part["bind"]
		if name.begins_with("arm_"):
			node.z_index = int(layers.get(name, 6 if name == "arm_r" else -4))
		elif name.begins_with("hand_"):
			node.z_index = int(layers.get("cello", 5)) + 2
	if is_instance_valid(_prop):
		_place_prop(pose["prop"], _prop)
		_prop.z_index = int(layers.get("cello", 5))


## Positions the held prop: grip on the hands, texture axis along the cello angle, shortened along its axis.
func _place_prop(prop: Dictionary, sprite: Sprite2D) -> void:
	sprite.transform = prop_transform(prop)


func prop_transform(prop: Dictionary) -> Transform2D:
	var info := _prop_info
	var ppu := float(info["px_per_unit"])
	var grip_px := Vector2(info["grip_px"][0], info["grip_px"][1])
	var axis_tex := Vector2(info["axis"][0], info["axis"][1])
	var world_axis: Vector2 = prop["axis"]
	var align := Transform2D(-axis_tex.angle(), Vector2.ZERO)
	var stretch := Transform2D(Vector2(float(prop["len"]), 0), Vector2(0, 1), Vector2.ZERO)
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
		ghost.transform = prop_transform(props[i])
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


func bone_global(name: String) -> Transform2D:
	return _bones[name].get_relative_transform_to_parent(skeleton) if _bones.has(name) else Transform2D.IDENTITY


func part_names() -> Array:
	return _parts.keys()


func has_prop() -> bool:
	return is_instance_valid(_prop)
