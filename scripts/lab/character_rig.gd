extends Node3D
## Articulates mesh parts in model coordinates. Marker transforms expose the visible bat and hand.

const DIRECTION_EPSILON := 0.0001

var _throwing := false
var _skeleton: Skeleton3D
var _bones: Dictionary
var _parts: Dictionary
var _ball_socket: Marker3D
var _bat_socket: Marker3D


func mount(model: PackedScene, pitcher: bool) -> void:
	_throwing = pitcher
	var kit := model.instantiate() as Node3D
	add_child(kit)
	for part in kit.get_children():
		if part is Node3D:
			_parts[part.name] = part
	_skeleton = kit.find_children("*", "Skeleton3D", true, false)[0]
	for i in _skeleton.get_bone_count():
		_bones[_skeleton.get_bone_name(i)] = i
	_parts["Bat"].visible = not pitcher
	_parts["Glove"].visible = pitcher
	_parts["HandL"].visible = not pitcher
	_ball_socket = Marker3D.new()
	_ball_socket.name = "BallRelease"
	_ball_socket.position = Vector3(0, .076, .026)
	_parts["HandR"].add_child(_ball_socket)
	_bat_socket = Marker3D.new()
	_bat_socket.name = "BatContact"
	_bat_socket.position = Vector3(0, 1.09, 0)
	_parts["Bat"].add_child(_bat_socket)


func release_point() -> Vector3:
	return _ball_socket.global_position


func contact_point() -> Vector3:
	return _bat_socket.global_position


func pose(hips: Vector3, turn: float, lean: float, feet: Array[Vector3],
		left_hand: Vector3, right_hand: Vector3, bat_axis: Vector3 = Vector3.ZERO, hip_turn: float = INF) -> void:
	var torso := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, lean)
	var facing := Basis(Vector3.UP, turn)
	# PB-ANIM-001: a separate hip yaw lets the pitcher's hips open ahead of the shoulders.
	var separate_hips := is_finite(hip_turn)
	var hips_facing := Basis(Vector3.UP, hip_turn if separate_hips else lerpf(0.0 if _throwing else PI, turn, .72))
	var knee_facing := hips_facing if separate_hips else facing
	_place(&"Torso", hips, torso)
	_place(&"Head", hips + torso * Vector3(0, .45, .035), Basis(Vector3.UP, lerpf(0.0 if _throwing else 2.48, turn, .36)) * Basis(Vector3.RIGHT, lean * .36))
	if bat_axis.length_squared() > DIRECTION_EPSILON:
		var axis := bat_axis.normalized()
		_place(&"Bat", left_hand - axis * .16, _limb_basis(axis, facing.z))
		right_hand = left_hand + axis * .14
	for index in 2:
		var suffix := "L" if index == 0 else "R"
		var side := 1.0 if index == 0 else -1.0
		var shoulder := hips + torso * Vector3(.27 * side, .386, 0)
		var wrist := left_hand if index == 0 else right_hand
		var elbow_pole := facing.x * side - Vector3.UP * .26 - facing.z * .12
		if not _throwing:
			elbow_pole += Vector3.UP * (-.48 if index == 0 else .32)
		var elbow := _joint(shoulder, wrist, .32, .31, elbow_pole)
		_limb("UpperArm" + suffix, shoulder, elbow, facing.z)
		_limb("Forearm" + suffix, elbow, wrist, facing.z)
		var hand := _limb_basis((wrist - elbow).normalized(), facing.z)
		_place("Hand" + suffix, wrist, hand)
		if index == 0:
			_place(&"Glove", wrist, hand)

		var hip := hips + hips_facing * Vector3(.15 * side, -.029, 0)
		var ankle := feet[index] + Vector3.UP * .11
		var knee := _joint(hip, ankle, .32, .28, knee_facing.z + knee_facing.x * side * .23)
		_limb("Thigh" + suffix, hip, knee, facing.z)
		_limb("Shin" + suffix, knee, ankle, facing.z)
		_place("Shoe" + suffix, feet[index], hips_facing)


func _place(part: StringName, center: Vector3, orientation: Basis) -> void:
	_parts[part].transform = Transform3D(orientation, center)


func _limb(part: StringName, origin: Vector3, end: Vector3, facing: Vector3) -> void:
	var delta := end - origin
	var axes := _limb_basis(delta.normalized(), facing)
	var id: int = _bones[part]
	var rest := _skeleton.get_bone_global_rest(id)
	var bind_length := .32
	if part.begins_with("Forearm"):
		bind_length = .31
	elif part.begins_with("Shin"):
		bind_length = .28
	axes.y *= delta.length() / bind_length
	_skeleton.set_bone_global_pose(id, Transform3D(axes * rest.basis, origin))


static func _limb_basis(axis: Vector3, forward: Vector3) -> Basis:
	var right := axis.cross(forward)
	if right.length_squared() < DIRECTION_EPSILON:
		right = axis.cross(Vector3.RIGHT)
	right = right.normalized()
	return Basis(right, axis, right.cross(axis).normalized())


static func _joint(origin: Vector3, end: Vector3, first: float, second: float, pole: Vector3) -> Vector3:
	var axis := end - origin
	var distance := axis.length()
	if distance < DIRECTION_EPSILON:
		return origin + pole.normalized() * first
	var direction := axis / distance
	var reach := minf(distance, first + second - DIRECTION_EPSILON)
	reach = maxf(reach, absf(first - second) + DIRECTION_EPSILON)
	var along := (first * first - second * second + reach * reach) / (2.0 * reach)
	var side := pole - direction * pole.dot(direction)
	if side.length_squared() < DIRECTION_EPSILON:
		side = direction.cross(Vector3.RIGHT if absf(direction.x) < .8 else Vector3.UP)
	return origin + direction * (along * distance / reach) + side.normalized() * sqrt(maxf(0.0, first * first - along * along))
