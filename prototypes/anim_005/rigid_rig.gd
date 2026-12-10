extends "res://scripts/ui/characters/mesh/mesh_rig.gd"
## PB-ANIM-005-POC variant E (prototype only): the same skins drawn as rigid modular SD parts. Every limb drawing
## that one mesh bends across a joint (arm across the elbow, leg across the knee and ankle) is cut, from the same
## texture, into one rigid piece per bone; the pieces overlap a little at the joint and a round joint cap in the
## limb's own colour (with the art's outline) covers the seam, like a toy figure's ball joint. Nothing is redrawn:
## the cut follows the mesh's own weights, so any skin on the rig works.
## What it removes: the inverse-cube skinning folds the texture around a bent joint (the sleeve pinches on the
## inside of the elbow and stretches on the outside); a rigid piece only turns.

const LIMBS := ["arm_upper_r", "arm_lower_r", "arm_upper_l", "arm_lower_l", "leg_upper_r", "leg_lower_r", "foot_r",
	"leg_upper_l", "leg_lower_l", "foot_l"]
## A quad goes into every piece whose bone owns at least this share of it (the overlap band at a joint).
const OVERLAP := 0.42
## Joint caps: [part, bone whose origin is the joint, size against the limb's half width].
const CAPS := [["arm_r", "arm_lower_r", 0.78], ["arm_l", "arm_lower_l", 0.78], ["leg_r", "leg_lower_r", 0.84],
	["leg_l", "leg_lower_l", 0.84], ["arm_r_lower", "arm_lower_r", 0.78], ["arm_l_lower", "arm_lower_l", 0.78],
	["arm_r_near", "arm_lower_r", 0.78], ["arm_l_near", "arm_lower_l", 0.78]]
## Bones that stay softly skinned to another (the boot keeps a little give at the ankle under the trouser hem).
const MERGE := {"foot_r": "leg_lower_r", "foot_l": "leg_lower_l"}
const OUTLINE := Color(0.13, 0.12, 0.18)

var cut_parts: Array = []
var _caps: Array = []


func _build_mesh(name: String, info: Dictionary, image: Image, texture: Texture2D) -> void:
	super._build_mesh(name, info, image, texture)
	var part: Dictionary = _parts[name]
	var limb_bones := (part["bones"] as Array).filter(func(b: String) -> bool: return LIMBS.has(b))
	if part["kind"] != "mesh" or part["cpu"] or limb_bones.size() < 2 or limb_bones.size() != part["bones"].size():
		_add_cap(name, part, image, info)
		return
	_cut(part)
	cut_parts.append(name)
	_add_cap(name, part, image, info)


## Re-skins one mesh as rigid pieces: each quad joins every bone that owns OVERLAP of it, with its own copy of the
## vertices weighted 1 to that bone.
func _cut(part: Dictionary) -> void:
	var poly: Polygon2D = part["node"]
	var bones: Array = part["bones"]
	var weights: Array = part["weights"]
	var points: PackedVector2Array = poly.polygon
	var uv: PackedVector2Array = poly.uv
	var new_points := PackedVector2Array()
	var new_uv := PackedVector2Array()
	var new_polygons := []
	var owner_of := PackedInt32Array()
	var index := {}
	var group := []
	for b in bones.size():
		group.append(bones.find(MERGE.get(bones[b], bones[b])))
	for quad in poly.polygons:
		var share := []
		share.resize(bones.size())
		share.fill(0.0)
		for b in bones.size():
			var sum := 0.0
			for v in quad:
				sum += float(weights[b][v])
			share[group[b]] += sum / quad.size()
		var best := 0
		for b in bones.size():
			if share[b] > share[best]:
				best = b
		for b in bones.size():
			if b != best and share[b] < OVERLAP:
				continue
			var piece := PackedInt32Array()
			for v in quad:
				var key := Vector2i(v, b)
				if not index.has(key):
					index[key] = new_points.size()
					new_points.append(points[v])
					new_uv.append(uv[v])
					owner_of.append(b)
				piece.append(index[key])
			new_polygons.append(piece)
	# Pieces in bone order: the farther bone (upper) first, so the lower piece draws over the joint.
	new_polygons.sort_custom(func(a: PackedInt32Array, b: PackedInt32Array) -> bool: return owner_of[a[0]] < owner_of[b[0]])
	# A vertex follows its piece's bone only, or (a merged group) its original weights inside the group.
	var source := PackedInt32Array()
	source.resize(new_points.size())
	for key in index:
		source[index[key]] = key.x
	var new_weights := []
	for b in bones.size():
		new_weights.append(PackedFloat32Array())
		new_weights[b].resize(new_points.size())
	for v in new_points.size():
		var own := owner_of[v]
		var total := 0.0
		for b in bones.size():
			if group[b] == own:
				total += float(weights[b][source[v]])
		for b in bones.size():
			if group[b] == own:
				new_weights[b][v] = float(weights[b][source[v]]) / total if total > 0.0 else (1.0 if b == own else 0.0)
	poly.clear_bones()
	poly.polygons = []
	poly.polygon = new_points
	poly.uv = new_uv
	poly.polygons = new_polygons
	for b in bones.size():
		poly.add_bone(skeleton.get_path_to(_bones[bones[b]]), new_weights[b])
	part["rest"] = new_points
	part["weights"] = new_weights
	vertex_count += new_points.size() - points.size()


## A round joint cap over the seam: radius from the limb's width at the joint, colour from the texture there.
func _add_cap(name: String, part: Dictionary, image: Image, info: Dictionary) -> void:
	for cap in CAPS:
		if cap[0] != name or not (part["bones"] as Array).has(cap[1]):
			continue
		var joint: Vector2 = _rest[cap[1]].origin
		var along: Vector2 = Vector2.from_angle(_rest[cap[1]].get_rotation())
		var across := along.orthogonal()
		var half := 0.0
		for p in part["rest"]:
			var rel: Vector2 = p - joint
			if absf(rel.dot(along)) < 6.0:
				half = maxf(half, absf(rel.dot(across)))
		if half <= 0.0:
			continue
		var colour := _sample(image, info, joint, half * 0.5)
		var node := Node2D.new()
		node.name = name + "_cap"
		var radius := half * 0.92 * float(cap[2])
		node.draw.connect(func() -> void:
			node.draw_circle(Vector2.ZERO, radius, OUTLINE)
			node.draw_circle(Vector2.ZERO, radius - 1.6, colour))
		add_child(node)
		_caps.append({"node": node, "part": name, "bone": cap[1]})


## Mean colour of the opaque texture pixels within `radius` units of a rest point of the part.
func _sample(image: Image, info: Dictionary, point: Vector2, radius: float) -> Color:
	var ppu := _ppu(info)
	var anchor_px := Vector2(info["anchor_px"][0], info["anchor_px"][1])
	var anchor_unit := Vector2(info["anchor_unit"][0], info["anchor_unit"][1])
	var centre := anchor_px + (point - anchor_unit) * ppu
	var r := int(maxf(radius * ppu.x, 2.0))
	var sum := Color(0, 0, 0, 0)
	var count := 0
	for y in range(int(centre.y) - r, int(centre.y) + r + 1, 2):
		for x in range(int(centre.x) - r, int(centre.x) + r + 1, 2):
			if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
				continue
			var c := image.get_pixel(x, y)
			# Skip the outline and transparent pixels: the cap is the cloth colour.
			if c.a < 0.9 or c.get_luminance() < 0.18:
				continue
			sum += c
			count += 1
	if count == 0:
		return Color(0.9, 0.9, 0.9)
	return Color(sum.r / count, sum.g / count, sum.b / count, 1.0)


func apply(pose: Dictionary) -> void:
	super.apply(pose)
	var globals: Dictionary = pose["bones"]
	for cap in _caps:
		var part: Dictionary = _parts[cap["part"]]
		var node: Node2D = cap["node"]
		var limb: CanvasItem = part["node"]
		node.visible = limb.visible
		node.modulate.a = limb.modulate.a
		node.z_index = limb.z_index
		var t: Transform2D = globals[cap["bone"]]
		node.position = t.origin
		node.scale = Vector2.ONE * float(pose.get("scale", 1.0))
		# Above its own limb drawing, below anything drawn later on the same layer.
		var at := limb.get_index() + 1
		if node.get_index() != at and at < get_child_count():
			move_child(node, at)
