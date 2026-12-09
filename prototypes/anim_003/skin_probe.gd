extends SceneTree
## PB-ANIM-003 renderer probe (prototype only): does Polygon2D skinning deform on this renderer? A 2x9 strip on two
## bones; bone 2 turns 70 degrees, so the strip top must leave the straight line. Prints SKINNING_OK or SKINNING_FAIL.

var _frame := 0
var _bone2: Bone2D
var _out := ""

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	get_root().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_root().content_scale_factor = 1.0
	DisplayServer.window_set_size(Vector2i(400, 400))
	var root2d := Node2D.new()
	get_root().add_child(root2d)
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.1, 0.12)
	bg.size = Vector2(400, 400)
	root2d.add_child(bg)
	var skel := Skeleton2D.new()
	skel.name = "Skel"
	skel.position = Vector2(200, 360)
	root2d.add_child(skel)
	var b1 := Bone2D.new()
	b1.name = "B1"
	b1.rotation = -PI / 2
	skel.add_child(b1)
	b1.rest = b1.transform
	b1.set_autocalculate_length_and_angle(false)
	b1.set_length(150)
	_bone2 = Bone2D.new()
	_bone2.name = "B2"
	_bone2.position = Vector2(150, 0)
	b1.add_child(_bone2)
	_bone2.rest = _bone2.transform
	_bone2.set_autocalculate_length_and_angle(false)
	_bone2.set_length(150)
	var poly := Polygon2D.new()
	poly.position = skel.position
	root2d.add_child(poly)
	var pts := PackedVector2Array()
	var w1 := PackedFloat32Array()
	var w2 := PackedFloat32Array()
	var rows := 9
	for i in rows:
		var y := -300.0 * i / (rows - 1)
		for x in [-25.0, 25.0]:
			pts.append(Vector2(x, y))
			var u := clampf((-y - 110.0) / 80.0, 0.0, 1.0)
			w1.append(1.0 - u)
			w2.append(u)
	var polys := []
	for i in rows - 1:
		var a := i * 2
		polys.append(PackedInt32Array([a, a + 1, a + 3, a + 2]))
	poly.polygon = pts
	poly.polygons = polys
	poly.color = Color(0.9, 0.5, 0.2)
	poly.skeleton = poly.get_path_to(skel)
	poly.add_bone(NodePath("B1"), w1)
	poly.add_bone(NodePath("B1/B2"), w2)
	print("renderer=", RenderingServer.get_current_rendering_method(), " driver=", RenderingServer.get_current_rendering_driver_name(),
		" adapter=", RenderingServer.get_video_adapter_name())

func _process(_d: float) -> bool:
	get_root().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	_frame += 1
	if _frame == 3:
		_bone2.rotation = deg_to_rad(70)
	if _frame == 6:
		var img := get_root().get_texture().get_image()
		img.save_png(_out)
		# Bent strip: the top end should be far right of center (x>300), the straight strip would be at x=200.
		var right := 0
		var top := 0
		for y in range(0, 400, 4):
			for x in range(0, 400, 4):
				var c := img.get_pixel(x, y)
				if c.r > 0.7 and c.b < 0.4:
					if x > 280:
						right += 1
					if y < 120:
						top += 1
		print("orange_px_right_of_280=", right, " orange_px_above_120=", top)
		print("SKINNING_OK" if right > 20 and top < 10 else "SKINNING_FAIL")
		return true
	return false
