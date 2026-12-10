extends RefCounted
## Review-only art: each displayed pose contains exactly one baked-in bat.
## The live rig still advances and supplies the gameplay contact reference.

const DIR := "res://prototypes/anim_006/r2/"
const ORIGIN := Vector2(512, 1440)
const PPU := 3.384
const IMPACT_GRIP := Vector2(892, 767)
const IMPACT_HOLD := 0.10

var _poses: Dictionary
var _nodes: Dictionary
var _rest_vertices: Dictionary
var _rig: Node2D
var _source_scale: float
var _sweet_goal: Vector2
var _telemetry: Dictionary
var _contact_time: float
var _finish_time: float
var _return_time: float


func setup(batter: Node2D) -> void:
	_rig = batter.rig
	_poses = JSON.parse_string(FileAccess.get_file_as_string(DIR + "composite_anchors.json"))
	_contact_time = batter.driver.event("contact")
	_finish_time = batter.driver.event("finish")
	_return_time = batter.driver.length
	var contact: Dictionary = _poses["contact"]
	_source_scale = (ORIGIN.y - IMPACT_GRIP.y) / (_ground(contact).y - _v(contact["grip"]).y)
	_sweet_goal = ORIGIN + Vector2(batter._contact_sweet) * PPU
	for key in ["ready", "contact"]:
		_nodes[key] = _build_pose(key)


func _texture_path(key: String) -> String:
	return DIR + "art/batter_%s_composite.png" % key


func _build_pose(key: String) -> Polygon2D:
	var tex := ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(_texture_path(key))))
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
	var uv := PackedVector2Array()
	var faces: Array[PackedInt32Array] = []
	for y in ys:
		for x in xs:
			var source := Vector2(x, y)
			uv.append(source)
			vertices.append((_canonical(source, key) - ORIGIN) / PPU)
	var stride := xs.size()
	for row in range(ys.size() - 1):
		for column in range(stride - 1):
			var a := row * stride + column
			faces.append(PackedInt32Array([a, a + 1, a + stride + 1, a + stride]))
	_rest_vertices[key] = vertices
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
	var seam := float(pose["barrel_seam_x"])
	var along := maxf(0.0, (point.x - seam) / (sweet.x - seam))
	var clear := 1.0 - smoothstep(sweet.y, float(pose["barrel_clear_y"]), point.y)
	return mapped + (_sweet_goal - _ground_fit(sweet, pose) - shift) * along * clear


func show_time(time: float) -> String:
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


func _display(key: String, phase: String, shift: Vector2, tilt: float, grip_adjustment: Vector2) -> void:
	_rig.hide()
	for name in _nodes:
		var node: Polygon2D = _nodes[name]
		node.visible = name == key
	var pose: Dictionary = _poses[key]
	var grip := _canonical(_v(pose["grip"]), key)
	var pelvis := (_canonical(_v(pose["belt"]), key) - ORIGIN) / PPU
	var lean := Transform2D(tilt, pelvis + shift - pelvis.rotated(tilt))
	var active: Polygon2D = _nodes[key]
	var rest: PackedVector2Array = _rest_vertices[key]
	var animated := rest.duplicate()
	for i in animated.size():
		animated[i] = _draw_point(rest[i], lean, grip_adjustment)
	active.polygon = animated
	active.transform = _rig.transform
	_telemetry = {"art": key, "phase": phase,
		"grip_px": _pair(ORIGIN + _draw_point((grip - ORIGIN) / PPU, lean, grip_adjustment) * PPU),
		"ground_fit_grip_px": _pair(_ground_fit(_v(pose["grip"]), pose)),
		"ground_px": _pair(_canonical(_ground(pose), key))}
	if key == "contact":
		var drawn := _draw_point((_canonical(_v(pose["barrel_sweet"]), key) - ORIGIN) / PPU, lean, grip_adjustment)
		_telemetry["sweet_rig"] = _pair(drawn)


## Full movement above the knee band, diminishing to zero at the soles.
## This shifts weight without translating the planted feet.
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
