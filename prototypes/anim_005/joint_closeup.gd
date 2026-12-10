extends SceneTree
## PB-ANIM-005-POC joint close-up (prototype only): the batter's left arm (generic and encore_r2 skins) bent to
## the same elbow angles on the mesh rig (one skinned drawing folded at the elbow) and on the rigid modular rig
## (variant E: two rigid pieces and a joint cap). One PNG, rows = rig x skin, columns = bend.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://prototypes/anim_005/joint_closeup.gd -- \
##     --out=/abs/closeup.png

const Variants := preload("res://prototypes/anim_005/variants.gd")
const MeshRig := preload("res://scripts/ui/characters/mesh/mesh_rig.gd")
const RIGID_RIG := "res://prototypes/anim_005/rigid_rig.gd"
const BENDS := [0.0, 45.0, 90.0, 120.0, 145.0]
const CELL := Vector2i(220, 240)
const ZOOM := 2.0

var _out := ""
var _frame := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	var rows := [["mesh", "generic"], ["rigid", "generic"], ["mesh", "encore_r2"], ["rigid", "encore_r2"]]
	var header := 34
	var size := Vector2i(CELL.x * BENDS.size() + 120, CELL.y * rows.size() + header)
	get_root().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(size)
	get_root().size = size
	var bg := ColorRect.new()
	bg.color = Color(0.30, 0.47, 0.30)
	bg.size = Vector2(size)
	bg.z_index = -100
	get_root().add_child(bg)
	for c in BENDS.size():
		_label("팔꿈치 %d°" % int(BENDS[c]), Vector2(120 + CELL.x * c + 60, 6), 18)
	for r in rows.size():
		var kind: String = rows[r][0]
		var skin: String = rows[r][1]
		_label(("메시 리그\n(현재)" if kind == "mesh" else "강체 모듈\n(E)") + "\n" + skin,
			Vector2(8, header + CELL.y * r + CELL.y * 0.35), 15)
		for c in BENDS.size():
			var made := Variants.make("a0", "batter", skin)
			var clip := Control.new()
			clip.clip_contents = true
			clip.position = Vector2(120 + CELL.x * c, header + CELL.y * r)
			clip.size = Vector2(CELL)
			get_root().add_child(clip)
			var holder := Node2D.new()
			clip.add_child(holder)
			var rig: Node2D = (load(RIGID_RIG) if kind == "rigid" else MeshRig).new()
			rig.skins_dir = made["skins_dir"]
			holder.add_child(rig)
			rig.setup(made["rig"], skin)
			var pose: Dictionary = made["driver"].pose_at(0.0)
			var elbow := _bend(pose, made["rig"], BENDS[c])
			holder.scale = Vector2.ONE * ZOOM
			holder.position = Vector2(CELL) * 0.5 - elbow * ZOOM
			rig.apply(pose)


## The left arm hanging forward from its shoulder, the forearm turned by `bend` degrees; returns the elbow.
func _bend(pose: Dictionary, rig: Dictionary, bend: float) -> Vector2:
	var bones: Dictionary = pose["bones"]
	var shoulder: Vector2 = (bones["arm_upper_l"] as Transform2D).origin
	var up_angle := deg_to_rad(80.0)
	var len_upper := 64.0
	var len_lower := 58.0
	var elbow := shoulder + Vector2.from_angle(up_angle) * len_upper
	var low_angle := up_angle - deg_to_rad(bend)
	bones["arm_upper_l"] = Transform2D(up_angle, shoulder)
	bones["arm_lower_l"] = Transform2D(low_angle, elbow)
	var tip := elbow + Vector2.from_angle(low_angle) * len_lower
	pose["hands"]["l"] = {"at": tip, "angle": low_angle}
	# Keep the bat and the other arm out of the close-up.
	pose["prop"] = (pose["prop"] as Dictionary).duplicate()
	pose["prop"]["grip"] = Vector2(4000, 4000)
	pose["hands"]["r"] = {"at": Vector2(4000, 4000), "angle": 0.0}
	pose["layers"] = (pose["layers"] as Dictionary).duplicate()
	pose["layers"]["arm_l"] = 20
	return elbow


func _label(text: String, at: Vector2, font: int) -> void:
	var label := Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_size_override("font_size", font)
	get_root().add_child(label)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 4:
		return false
	get_root().get_texture().get_image().save_png(_out)
	return true
