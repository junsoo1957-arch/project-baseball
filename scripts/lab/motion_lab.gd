extends VBoxContainer
## A standalone choreography preview. All timestamps are seconds on one presentation clock.

const Rig := preload("res://scripts/lab/character_rig.gd")
const Timeline := preload("res://scripts/lab/motion_timeline.gd")
const Stadium := preload("res://scripts/ui/stadium_art.gd")
const Clubhouse := preload("res://scripts/ui/clubhouse_theme.gd")
const BatterKit := preload("res://assets/characters/motion_lab/cobalt_batter.glb")
const PitcherKit := preload("res://assets/characters/motion_lab/crimson_pitcher.glb")

var playhead := 0.0
var speed := 1.0
var paused := false
var pitcher: Rig
var batter: Rig
var ball: MeshInstance3D
var release_anchor := Vector3.ZERO
var contact_anchor := Vector3.ZERO
var _laid_out := false
var _shadows: Array[MeshInstance3D]

@onready var _field: Control = %Field
@onready var _world: Node3D = %World
@onready var _camera: Camera3D = %Camera


func _ready() -> void:
	_camera.look_at(Vector3(0, .88, -6.0))
	pitcher = _mount(PitcherKit, true, .82)
	batter = _mount(BatterKit, false, .85)
	ball = _make_ball()
	_shadows = [_shadow(.74), _shadow(.88)]
	%Normal.pressed.connect(_set_speed.bind(1.0))
	%Slow.pressed.connect(_set_speed.bind(.25))
	%Pause.pressed.connect(_pause)
	%Replay.pressed.connect(seek.bind(0.0))
	for button in [%Normal, %Slow, %Pause, %Replay]:
		Clubhouse.button(button, "Primary" if button == %Replay else "Neutral")
	%Render.size_changed.connect(_layout)
	_layout.call_deferred()


func _process(delta: float) -> void:
	if _laid_out and not paused:
		seek(fmod(playhead + delta * speed, Timeline.DURATION + .72))


func seek(time: float) -> void:
	playhead = time
	_apply_actors(time)
	ball.position = pitcher.release_point() if time < Timeline.RELEASE else ball_position_at(time)
	ball.visible = time < Timeline.CONTACT + .66
	%Event.text = _event_label(time)


func ball_position_at(time: float) -> Vector3:
	if time <= Timeline.CONTACT:
		var u := clampf(inverse_lerp(Timeline.RELEASE, Timeline.CONTACT, time), 0, 1)
		return release_anchor.lerp(contact_anchor, u) + Vector3.UP * (sin(u * PI) * .16)
	var travel := time - Timeline.CONTACT
	return contact_anchor + Vector3(6.1, 5.1 - 4.3 * travel, -19.5) * travel


func _layout() -> void:
	if _field.size.x < 2.0 or _field.size.y < 2.0:
		return
	var art := Stadium.cover(_field.size, 0)
	%Stadium.position = art.position
	%Stadium.size = art.size
	var plate := Stadium.point(art, Stadium.PLATES[0])
	var mound := Stadium.point(art, Stadium.MOUNDS[0])
	pitcher.position = _on_ground(mound + Vector2(0, art.size.y * .006))
	batter.position = _on_ground(plate + Vector2(-_field.size.x * .176, _field.size.y * .006))
	_shadows[0].position = pitcher.position + Vector3.UP * .008
	_shadows[1].position = batter.position + Vector3.UP * .008
	_apply_actors(Timeline.RELEASE)
	release_anchor = pitcher.release_point()
	_apply_actors(Timeline.CONTACT)
	contact_anchor = batter.contact_point()
	_laid_out = true
	seek(playhead)


func _on_ground(point: Vector2) -> Vector3:
	var render_point: Vector2 = point * (Vector2(%Render.size) / _field.size)
	var ray := _camera.project_ray_normal(render_point)
	var origin := _camera.project_ray_origin(render_point)
	return origin + ray * (-origin.y / minf(ray.y, -.04))


func _apply_actors(time: float) -> void:
	var p := Timeline.pose_at(Timeline.PITCH, time)
	pitcher.pose(p[0], p[1], p[2], [p[3], p[4]], p[5], p[6])
	var b := Timeline.pose_at(Timeline.BAT, time)
	batter.pose(b[0], b[1], b[2], [b[3], b[4]], b[5], Vector3.ZERO, b[6])


func _mount(model: PackedScene, throwing: bool, scale_factor: float) -> Rig:
	var actor := Rig.new()
	_world.add_child(actor)
	actor.scale = Vector3.ONE * scale_factor
	actor.mount(model, throwing)
	return actor


func _make_ball() -> MeshInstance3D:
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


func _set_speed(value: float) -> void:
	speed = value
	%Normal.set_pressed_no_signal(speed == 1.0)
	%Slow.set_pressed_no_signal(speed == .25)


func _pause() -> void:
	paused = not paused
	%Pause.text = "재생" if paused else "일시 정지"


static func _event_label(time: float) -> String:
	if time < .59:
		return "투구 준비"
	if time < Timeline.RELEASE:
		return "스트라이드 · 팔 가속"
	if time < Timeline.RELEASE + .11:
		return "공 릴리스"
	if time < Timeline.CONTACT:
		return "스윙 준비"
	if time < Timeline.CONTACT + .21:
		return "배트 접촉"
	return "팔로스루"
