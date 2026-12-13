extends RefCounted
## Review art: each displayed pose contains exactly one baked-in bat.
## The live rig still advances and supplies the gameplay contact reference.

const ART := "res://assets/characters/batter_review/"
const ANCHORS := "res://data/characters/batter_review_anchors.json"
const Cast := preload("res://scripts/ui/characters/mesh/mesh_cast.gd")
const ORIGIN := Vector2(512, 1440)
const PPU := 3.384
const IMPACT_GRIP := Vector2(892, 767)
const IMPACT_HOLD := 0.10

var _poses: Dictionary
var _nodes: Dictionary
var _rest_vertices: Dictionary
var _deform_weights: Dictionary
var _last_geometry: Array
var _head_weights: Dictionary
var _active_key := ""
var _rendered_sweet := Vector2.INF
var _rig: Node2D
var _source_scale: float
var _sweet_goal: Vector2
var _telemetry: Dictionary
var _contact_time: float
var _finish_time: float
var _return_time: float


func setup(batter: Node2D) -> void:
	_rig = batter.rig
	_poses = Cast.json(ANCHORS).duplicate()
	_contact_time = batter.driver.event("contact")
	_finish_time = batter.driver.event("finish")
	_return_time = batter.driver.length
	var contact: Dictionary = _poses["contact"]
	_source_scale = (ORIGIN.y - IMPACT_GRIP.y) / (_ground(contact).y - _v(contact["grip"]).y)
	_sweet_goal = ORIGIN + Vector2(batter._contact_sweet) * PPU
	for key in ["ready", "contact"]:
		_nodes[key] = _build_pose(key)


func _texture_path(key: String) -> String:
	return ART + "batter_%s_composite.png" % key


func _build_pose(key: String) -> Polygon2D:
	var tex := load(_texture_path(key)) as Texture2D
	var node := Polygon2D.new()
	node.texture = tex
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	node.z_index = _rig.z_index
	var pose: Dictionary = _poses[key]
	var width := tex.get_width()
	var height := tex.get_height()
	var spacing := 12 if height < 300 else 32
	var xs := _axis(width, spacing)
	var ys := _axis(height, spacing)
	for name in ["left_sole", "right_sole", "helmet_top", "neck", "belt", "left_knee", "right_knee", "grip"]:
		_insert(xs, float(pose[name][0]))
		_insert(ys, float(pose[name][1]))
	if key == "contact":
		_insert(xs, float(pose["barrel_seam_x"]))
		_insert(xs, float(pose["barrel_sweet"][0]))
		_insert(ys, float(pose["barrel_sweet"][1]))
		_insert(ys, float(pose["barrel_clear_y"]))
	xs.sort()
	ys.sort()
	var vertices := PackedVector2Array()
	var weights := PackedVector2Array()
	var head_weights := PackedFloat32Array()
	var uv := PackedVector2Array()
	var faces: Array[PackedInt32Array] = []
	for y in ys:
		for x in xs:
			var source := Vector2(x, y)
			uv.append(source)
			var vertex := (_canonical(source, key) - ORIGIN) / PPU
			vertices.append(vertex)
			var barrel := _barrel_influence(source, pose) if key == "contact" else 0.0
			weights.append(Vector2(smoothstep(6.0, 125.0, -vertex.y), barrel))
			head_weights.append(_helmet_influence(source, pose))
	var stride := xs.size()
	for row in range(ys.size() - 1):
		for column in range(stride - 1):
			var a := row * stride + column
			faces.append(PackedInt32Array([a, a + 1, a + stride + 1, a + stride]))
	_rest_vertices[key] = vertices
	_deform_weights[key] = weights
	_head_weights[key] = head_weights
	node.polygon = vertices
	node.uv = uv
	node.polygons = faces
	node.hide()
	_rig.get_parent().add_child(node)
	return node


## Only the upper part of the contact image is re-registered. The visible barrel
## is calibrated after the hand shift; the feet retain the original spacing.
func _canonical(point: Vector2, key: String) -> Vector2:
	var pose: Dictionary = _poses[key]
	var mapped := _ground_fit(point, pose)
	if key == "ready":
		return mapped
	var shift := IMPACT_GRIP - _ground_fit(_v(pose["grip"]), pose)
	var hips := smoothstep(float(pose["hips_blend_from_y"]), float(pose["hips_blend_to_y"]), point.y)
	mapped += shift * (1.0 - hips)
	var sweet := _v(pose["barrel_sweet"])
	return mapped + (_sweet_goal - _ground_fit(sweet, pose) - shift) * _barrel_influence(point, pose)


func _barrel_influence(point: Vector2, pose: Dictionary) -> float:
	var sweet := _v(pose["barrel_sweet"])
	var seam := float(pose["barrel_seam_x"])
	var along := maxf(0.0, (point.x - seam) / (sweet.x - seam))
	var clear := 1.0 - smoothstep(sweet.y, float(pose["barrel_clear_y"]), point.y)
	return along * clear


func show_time(time: float, _sweet_target := Vector2.INF) -> String:
	var phase := "stance"
	var key := "ready"
	var shift := Vector2.ZERO
	var tilt := 0.0
	if time < _contact_time:
		var load := smoothstep(0.24, _contact_time, time)
		shift = Vector2(-8.0, 5.0) * load
		tilt = deg_to_rad(-3.0) * load
	elif time < _finish_time + IMPACT_HOLD:
		key = "contact"
		phase = "impact" if time <= _contact_time + IMPACT_HOLD else "hold"
		var settle := smoothstep(_contact_time + IMPACT_HOLD, _finish_time + IMPACT_HOLD, time)
		shift = Vector2(-7.0, 2.0) * settle
		tilt = deg_to_rad(-3.0) * settle
	else:
		phase = "reset"
		var restored := smoothstep(_finish_time + IMPACT_HOLD, _return_time, time)
		shift = Vector2(-7.0, 2.0) * (1.0 - restored)
		tilt = deg_to_rad(-3.0) * (1.0 - restored)
	_display(key, phase, shift, tilt, Vector2.ZERO)
	return phase


func _display(key: String, phase: String, shift: Vector2, tilt: float, grip_adjustment: Vector2,
		sweet_target := Vector2.INF, helmet_adjustment := Vector2.INF) -> void:
	if _active_key != key:
		if not _active_key.is_empty():
			_nodes[_active_key].hide()
		_nodes[key].show()
		_active_key = key
	_rig.hide()
	var active: Polygon2D = _nodes[key]
	active.transform = _rig.transform
	var geometry := [key, shift, tilt, grip_adjustment, sweet_target, helmet_adjustment]
	if _last_geometry == geometry:
		return
	_last_geometry = geometry
	var pose: Dictionary = _poses[key]
	var grip := _canonical(_v(pose["grip"]), key)
	var pelvis := (_canonical(_v(pose["belt"]), key) - ORIGIN) / PPU
	var lean := Transform2D(tilt, pelvis + shift - pelvis.rotated(tilt))
	var barrel_shift := Vector2.ZERO
	if key == "contact":
		var nominal := (_canonical(_v(pose["barrel_sweet"]), key) - ORIGIN) / PPU
		_rendered_sweet = _draw_point(nominal, lean, grip_adjustment)
		if sweet_target.is_finite():
			barrel_shift = sweet_target - _rendered_sweet
			_rendered_sweet = sweet_target
	else:
		_rendered_sweet = Vector2.INF
	var rest: PackedVector2Array = _rest_vertices[key]
	var weights: PackedVector2Array = _deform_weights[key]
	var helmets: PackedFloat32Array = _head_weights[key]
	var animated := rest.duplicate()
	for i in animated.size():
		var point := rest[i]
		var weight := weights[i]
		var support := grip_adjustment * weight.x
		if helmet_adjustment.is_finite():
			support = support.lerp(helmet_adjustment, helmets[i])
		animated[i] = point.lerp(lean * point, weight.x) + support + barrel_shift * weight.y
	active.polygon = animated
	_telemetry = {"art": key, "phase": phase,
		"grip_px": _pair(ORIGIN + _draw_point((grip - ORIGIN) / PPU, lean, grip_adjustment) * PPU),
		"ground_fit_grip_px": _pair(_ground_fit(_v(pose["grip"]), pose)),
		"ground_px": _pair(_canonical(_ground(pose), key))}
	if key == "contact":
		_telemetry["sweet_rig"] = _pair(_rendered_sweet)


func _helmet_influence(source: Vector2, pose: Dictionary) -> float:
	var top := _v(pose["helmet_top"])
	var neck := _v(pose["neck"])
	var height := maxf(neck.y - top.y, 1.0)
	var from_side := absf(source.x - top.x)
	var from_grip := source.distance_to(_v(pose["grip"]))
	return (1.0 - smoothstep(neck.y - height * .13, neck.y + height * .17, source.y)) \
		* (1.0 - smoothstep(height * .46, height * .71, from_side)) \
		* smoothstep(height * .24, height * .55, from_grip)


func detach() -> void:
	for node: Polygon2D in _nodes.values():
		node.hide()
		node.queue_free()
	_nodes.clear()
	_rig.show()


func _draw_point(point: Vector2, lean: Transform2D, grip_adjustment: Vector2) -> Vector2:
	var supported := smoothstep(6.0, 125.0, -point.y)
	return point.lerp(lean * point, supported) + grip_adjustment * supported


func telemetry() -> Dictionary:
	return _telemetry


func _ground_fit(point: Vector2, pose: Dictionary) -> Vector2:
	return ORIGIN + (point - _ground(pose)) * _source_scale


func _ground(pose: Dictionary) -> Vector2:
	var left := _v(pose["left_sole"])
	var right := _v(pose["right_sole"])
	return Vector2((left.x + right.x) * 0.5, maxf(left.y, right.y))


func _v(point: Array) -> Vector2:
	return Vector2(float(point[0]), float(point[1]))


func _pair(point: Vector2) -> Array[float]:
	return [snappedf(point.x, 0.001), snappedf(point.y, 0.001)]


func _axis(limit: int, spacing: int) -> Array[float]:
	var coordinates: Array[float] = [0.0, float(limit)]
	for value in range(spacing, limit, spacing):
		coordinates.append(float(value))
	return coordinates


func _insert(coordinates: Array[float], value: float) -> void:
	if not coordinates.has(value):
		coordinates.append(value)
