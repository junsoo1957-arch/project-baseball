extends SceneTree
## PB-ANIM-004 pose strip (prototype only): the pitcher at several motion times side by side, one PNG.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://prototypes/anim_004/pose_strip.gd -- \
##     --times=0,0.62,0.94,1.02,1.1 --skin=pitcher_a --out=/abs/strip.png [--cell=300x460] [--scale=0.8] [--team=0]
## Labels carry the key pose name and time; the ball (pose.ball) is drawn where the driver holds it.

const MeshRig := preload("res://prototypes/anim_003/mesh_rig.gd")
const Driver := preload("res://prototypes/anim_004/pitch_driver.gd")
const SKINS := "res://prototypes/anim_004/skins/"
## Team colour previews (main, accent) for --team=<index>.
const TEAMS := [[Color("#22304e"), Color("#fac642")], [Color("#b3202e"), Color("#f4f4f8")],
	[Color("#1d6b45"), Color("#f2d16b")], [Color("#5a2a86"), Color("#ff9f43")]]

var _times: Array = []
var _out := ""
var _skin := "pitcher_a"
var _cell := Vector2i(300, 460)
var _scale := 0.8
var _team := -1
var _frame := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=")
		if pair.size() != 2:
			continue
		match pair[0]:
			"times":
				for v in pair[1].split(","):
					_times.append(float(v))
			"out":
				_out = pair[1]
			"skin":
				_skin = pair[1]
			"cell":
				var wh := pair[1].split("x")
				_cell = Vector2i(int(wh[0]), int(wh[1]))
			"scale":
				_scale = float(pair[1])
			"team":
				_team = int(pair[1])
	var size := Vector2i(_cell.x * _times.size(), _cell.y)
	get_root().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(size)
	get_root().size = size
	var bg := ColorRect.new()
	bg.color = Color(0.34, 0.52, 0.32)
	bg.size = Vector2(size)
	bg.z_index = -100
	get_root().add_child(bg)
	var rig_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://prototypes/anim_004/rig_pitcher.json"))
	var motion: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://prototypes/anim_004/pitch.json"))
	var driver := Driver.new(rig_data, motion)
	var ball := Image.load_from_file(ProjectSettings.globalize_path(SKINS + "ball.png"))
	var ball_tex := ImageTexture.create_from_image(ball)
	var order: Array = range(_times.size())
	order.sort_custom(func(a: int, b: int) -> bool: return _times[a] < _times[b])
	for i in order:
		var t: float = _times[i]
		var holder := Node2D.new()
		holder.position = Vector2(_cell.x * (i + 0.5), _cell.y - 40)
		holder.scale = Vector2.ONE * _scale
		get_root().add_child(holder)
		var rig := MeshRig.new()
		rig.skins_dir = SKINS
		holder.add_child(rig)
		rig.setup(rig_data, _skin)
		if _team >= 0:
			rig.set_team(TEAMS[_team][0], TEAMS[_team][1])
		var pose: Dictionary = driver.pose_at(t)
		rig.apply(pose)
		var held: Dictionary = pose["ball"]
		if held["state"] == "hand":
			var sprite := Sprite2D.new()
			sprite.texture = ball_tex
			sprite.position = held["at"]
			sprite.scale = Vector2.ONE * 16.0 / 64.0 * float(pose.get("scale", 1.0))
			sprite.z_index = int(pose["layers"].get("arm_r", 6)) + 3
			holder.add_child(sprite)
		var label := Label.new()
		var name := ""
		for key in motion["keys"]:
			if float(key["t"]) <= t + 0.0001:
				name = str(key.get("pose", name))
		label.text = "%s %.2f" % [name, t]
		label.position = Vector2(_cell.x * i + 8, 6)
		label.add_theme_font_size_override("font_size", 20)
		get_root().add_child(label)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 4:
		return false
	get_root().get_texture().get_image().save_png(_out)
	return true
