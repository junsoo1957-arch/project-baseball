extends SubViewport
## Transparent, fixed-camera characters composited between the stadium and gameplay ball.
const Rig := preload("res://scripts/lab/character_rig.gd")
const Timeline := preload("res://scripts/lab/motion_timeline.gd")
const BatterKit := preload("res://assets/characters/motion_lab/cobalt_batter.glb")
const PitcherKit := preload("res://assets/characters/motion_lab/crimson_pitcher.glb")

var pitcher: Rig
var batter: Rig
var release_anchor := Vector3.ZERO
var contact_anchor := Vector3.ZERO
var area := Vector2.ONE
var _shadows: Array[MeshInstance3D]
@onready var _camera: Camera3D = %Camera
@onready var _world: Node3D = %World


func _ready() -> void:
	_camera.look_at(Vector3(0, .88, -6))
	pitcher = _mount(PitcherKit, true, .82)
	batter = _mount(BatterKit, false, .70)
	_shadows = [_shadow(.74), _shadow(.88)]


## PB-CHAR-ASSET-002: the direct screen draws its batter as a 2D character; the 3D batter stays for the contact
## anchor only and is hidden with its shadow.
func show_batter(shown: bool) -> void:
	batter.visible = shown
	_shadows[1].visible = shown
	render_target_update_mode = SubViewport.UPDATE_ONCE


func screen_point(point: Vector3) -> Vector2:
	return _camera.unproject_position(point) * area / Vector2(size)


func _at_depth(pixel: Vector2, point: Vector3) -> Vector3:
	return _camera.project_position(pixel * Vector2(size) / area, -_camera.to_local(point).z)


func arrange(field_size: Vector2, mound: Vector2, crossing: Vector2) -> void:
	area = field_size
	# Pin the pitcher to the rubber and the sweet spot to the actual plate crossing.
	pitcher.position = _camera.project_position(mound * Vector2(size) / area, 10.5)
	batter.position = _camera.project_position(crossing * Vector2(size) / area, 5.3)
	animate(Timeline.RELEASE, Timeline.CONTACT)
	var socket := batter.contact_point()
	batter.position += _at_depth(crossing, socket) - socket
	contact_anchor = batter.contact_point()
	release_anchor = pitcher.release_point()
	_shadows[0].position = pitcher.position + Vector3.UP * .008
	_shadows[1].position = batter.position + Vector3.UP * .008


func animate(pitch_time: float, bat_time: float, reach := Vector2.ZERO, follow_lift := 0.0) -> void:
	var p := Timeline.pose_at(Timeline.PITCH, pitch_time)
	pitcher.pose(p[0], p[1], p[2], [p[3], p[4]], p[5], p[6], Vector3.ZERO, p[7])
	var b := Timeline.pose_at(Timeline.BAT, bat_time)
	if reach != Vector2.ZERO:
		# Move the hands in the camera plane while leaving the planted shoes fixed.
		var desired := _at_depth(screen_point(contact_anchor) + reach, contact_anchor)
		b[5] += batter.global_basis.inverse() * (desired - contact_anchor)
	b[5].y += follow_lift
	batter.pose(b[0], b[1], b[2], [b[3], b[4]], b[5], Vector3.ZERO, b[6])


## PB-ART-003: repaints the jersey and piping surfaces in club colours. The imported materials stay shared and
## untouched; each actor gets its own override copies.
func dress(batter_kit: Dictionary, pitcher_kit: Dictionary) -> void:
	for pair in [[batter, batter_kit], [pitcher, pitcher_kit]]:
		var kit: Dictionary = pair[1]
		if kit.is_empty():
			continue
		for mesh in (pair[0] as Node).find_children("*", "MeshInstance3D", true, false):
			for surface in mesh.mesh.get_surface_count():
				var source := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
				if source == null:
					continue
				var name := source.resource_name.to_lower()
				var colour: Variant = kit["main"] if name.contains("jersey") else (kit["accent"] if name.contains("piping") else null)
				if colour == null:
					continue
				var paint := source.duplicate() as BaseMaterial3D
				paint.albedo_color = colour
				mesh.set_surface_override_material(surface, paint)
	render_target_update_mode = SubViewport.UPDATE_ONCE


func _mount(model: PackedScene, throwing: bool, scale_factor: float) -> Rig:
	var actor := Rig.new()
	_world.add_child(actor)
	actor.scale = Vector3.ONE * scale_factor
	actor.mount(model, throwing)
	return actor


func make_ball() -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = .063
	mesh.height = .126
	mesh.radial_segments = 16
	mesh.rings = 8
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#fff1d8")
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	instance.mesh = mesh
	_world.add_child(instance)
	return instance


func _shadow(width: float) -> MeshInstance3D:
	var shadow := MeshInstance3D.new()
	var plate := PlaneMesh.new()
	plate.size = Vector2(width * 1.5, width * .75)
	var edge := Gradient.new()
	edge.colors = PackedColorArray([Color("#102638b0"), Color("#10263800")])
	var texture := GradientTexture2D.new()
	texture.width = 32
	texture.height = 32
	texture.gradient = edge
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(.5, .5)
	texture.fill_to = Vector2(1, .5)
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plate.material = material
	shadow.mesh = plate
	_world.add_child(shadow)
	return shadow
