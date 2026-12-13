extends Control
## Lobby hero batter with a calm waiting idle: breathing, a slow weight shift and a small bat
## waggle about the feet, plus a ground shadow. Drawn in this control's rect; feet sit on the
## bottom edge. Motion pauses while the lobby is hidden.

@export var texture: Texture2D
## Feet position in the texture as a fraction of its size (pivot for the idle motion).
@export var feet := Vector2(0.47, 0.985)
@export var breathe := 0.014
@export var sway_degrees := 0.9
@export var shift := 3.0
## Seconds of idle time; public so captures and tests can pose the batter deterministically.
var phase := 0.0
var animate := true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visibility_changed.connect(func() -> void: set_process(is_visible_in_tree() and animate))
	set_process(animate)


func _process(delta: float) -> void:
	phase += delta
	queue_redraw()


## Current idle offsets: x weight shift in pixels, y scale for breathing, sway in radians.
func idle_pose() -> Vector3:
	var breath := sin(phase * TAU / 3.2)
	var sway := sin(phase * TAU / 2.4 + 0.6)
	return Vector3(sin(phase * TAU / 5.0) * shift, 1.0 + breathe * (breath * 0.5 + 0.5), deg_to_rad(sway_degrees) * sway)


func _draw() -> void:
	if texture == null or size.x <= 0.0:
		return
	var pose := idle_pose()
	var foot := Vector2(size.x * feet.x, size.y * feet.y)
	# Ground shadow stays on the floor and narrows slightly when the batter rises on the breath.
	var shadow_width := size.x * 0.62 * (1.0 - (pose.y - 1.0) * 2.0)
	draw_set_transform(foot + Vector2(pose.x * 0.5, 0), 0.0, Vector2(1.0, 0.22))
	draw_circle(Vector2.ZERO, shadow_width * 0.5, Color(0.0, 0.02, 0.06, 0.38))
	draw_circle(Vector2.ZERO, shadow_width * 0.33, Color(0.0, 0.02, 0.06, 0.22))
	draw_set_transform(foot + Vector2(pose.x, 0), pose.z, Vector2(1.0 - (pose.y - 1.0) * 0.4, pose.y))
	draw_texture_rect(texture, Rect2(-foot, size), false)
	draw_set_transform_matrix(Transform2D.IDENTITY)
