extends SceneTree
## PB-ANIM-005-POC comparison stage (prototype only): variants of one role side by side, aligned on the contact
## (batter) or release (pitcher) event, as a PNG strip or as a numbered PNG sequence for a video.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://prototypes/anim_005/compare_stage.gd -- \
##     --role=batter --variants=a0,a,b,d,e --out=/abs/dir_or_file [--times=-0.3,-0.1,0] [--from=-0.6 --to=0.4]
##     [--fps=30] [--speed=1] [--cell=256x560] [--scale=0.62] [--skeleton=1] [--skin=generic] [--title=...]
## Times are seconds from the event. With --times one PNG holds a row per time (each variant a column); without
## it the clip from..to is written as out/frame_00000.png ... at fps frames per second of video, the motion
## played at speed (0.25 = quarter speed). --skeleton draws the solved bones with the elbow bend and wrist turn
## (red past the limits joint_metrics.gd reads as broken).

const Variants := preload("res://prototypes/anim_005/variants.gd")
const MeshRig := preload("res://scripts/ui/characters/mesh/mesh_rig.gd")
const Metrics := preload("res://prototypes/anim_005/joint_metrics.gd")
const RIGID_RIG := "res://prototypes/anim_005/rigid_rig.gd"

var _args := {"role": "batter", "variants": "a0,a,b", "out": "", "times": "", "from": "-0.9", "to": "0.6",
	"fps": "30", "speed": "1", "cell": "256x560", "scale": "0.62", "skeleton": "0", "skin": "", "title": "",
	"label": "1"}
var _columns: Array = []
var _times: Array = []
var _cell := Vector2i(256, 560)
var _frame := 0
var _shot := 0
var _shots := 0
var _wait := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=", true, 1)
		if pair.size() == 2:
			_args[pair[0]] = pair[1]
	var wh: PackedStringArray = str(_args["cell"]).split("x")
	_cell = Vector2i(int(wh[0]), int(wh[1]))
	var variants: PackedStringArray = str(_args["variants"]).split(",")
	if _args["times"] != "":
		for v in str(_args["times"]).split(","):
			_times.append(float(v))
	var rows := maxi(1, _times.size())
	var header := 40 if _args["title"] != "" else 0
	var size := Vector2i(_cell.x * variants.size(), _cell.y * rows + header)
	get_root().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(size)
	get_root().size = size
	var bg := ColorRect.new()
	bg.color = Color(0.30, 0.47, 0.30)
	bg.size = Vector2(size)
	bg.z_index = -100
	get_root().add_child(bg)
	if header > 0:
		_label(str(_args["title"]), Vector2(10, 6), 22, get_root())
	var role := str(_args["role"])
	for c in variants.size():
		var variant: String = variants[c]
		var made := Variants.make(variant, role, str(_args["skin"]))
		var event := float(made["driver"].event("contact" if role == "batter" else "release"))
		for r in rows:
			var origin := Vector2(_cell.x * (c + 0.5), header + _cell.y * (r + 1) - 34)
			var holder := Node2D.new()
			holder.position = origin
			holder.scale = Vector2.ONE * float(_args["scale"])
			get_root().add_child(holder)
			var rig: Node2D = (load(RIGID_RIG) if variant == "e" else MeshRig).new()
			rig.skins_dir = made["skins_dir"]
			holder.add_child(rig)
			rig.setup(made["rig"], made["skin"])
			if role == "pitcher" and rig.ball_offset() != Vector2.INF:
				made["driver"].ball_offset = rig.ball_offset()
			var overlay := Node2D.new()
			overlay.z_index = 200
			holder.add_child(overlay)
			var column := {"variant": variant, "made": made, "rig": rig, "event": event, "overlay": overlay,
				"pose": {}, "row": r}
			overlay.draw.connect(_draw_overlay.bind(column))
			_columns.append(column)
			if _args["label"] == "1":
				var text: String = Variants.LABELS.get(variant, variant)
				if r == 0 or _times.size() > 0:
					var line := text if _times.is_empty() else "%s  %+.2fs" % [text, _times[r]]
					_label(line, Vector2(_cell.x * c + 6, header + _cell.y * r + 4), 17, get_root())
	if _times.is_empty():
		var from := float(_args["from"])
		var to := float(_args["to"])
		_shots = int(ceil((to - from) / float(_args["speed"]) * float(_args["fps"]))) + 1
		DirAccess.make_dir_recursive_absolute(str(_args["out"]))
	else:
		_shots = 1
	_pose_shot(0)


func _label(text: String, at: Vector2, font: int, parent: Node) -> void:
	var label := Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_size_override("font_size", font)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 4)
	parent.add_child(label)


## Clip time of a stage time (seconds from the event) for a column: each variant meets its own event together.
func _clip_time(column: Dictionary, from_event: float) -> float:
	return clampf(column["event"] + from_event, 0.0, float(column["made"]["driver"].length))


func _pose_shot(index: int) -> void:
	for column in _columns:
		var from_event: float
		if _times.is_empty():
			from_event = float(_args["from"]) + index / float(_args["fps"]) * float(_args["speed"])
		else:
			from_event = _times[column["row"]]
		var pose: Dictionary = column["made"]["driver"].pose_at(_clip_time(column, from_event))
		column["pose"] = pose
		column["rig"].apply(pose)
		column["overlay"].queue_redraw()


func _process(_delta: float) -> bool:
	_wait += 1
	if _wait < 3:
		return false
	var image := get_root().get_texture().get_image()
	if _times.is_empty():
		image.save_png(str(_args["out"]).path_join("frame_%05d.png" % _shot))
	else:
		image.save_png(str(_args["out"]))
	_shot += 1
	if _shot >= _shots:
		return true
	_pose_shot(_shot)
	_wait = 1
	return false


## Solved bones over the drawing: limbs, joints, and the elbow / wrist readings (red past the limits).
func _draw_overlay(column: Dictionary) -> void:
	if _args["skeleton"] != "1" or column["pose"].is_empty():
		return
	var overlay: Node2D = column["overlay"]
	var pose: Dictionary = column["pose"]
	var rig: Dictionary = column["made"]["rig"]
	var bones: Dictionary = pose["bones"]
	var width := 3.0 / float(_args["scale"])
	for chain in [["leg_upper_r", "leg_lower_r"], ["leg_upper_l", "leg_lower_l"], ["arm_upper_r", "arm_lower_r"],
			["arm_upper_l", "arm_lower_l"]]:
		var colour := Color(0.2, 0.9, 1.0) if chain[0].begins_with("arm") else Color(1.0, 0.85, 0.2)
		for name in chain:
			var t: Transform2D = bones[name]
			var tip: Vector2 = t * Vector2(Metrics.bone_length(rig, name), 0.0)
			overlay.draw_line(t.origin, tip, colour, width)
			overlay.draw_circle(t.origin, width * 1.6, colour)
	var spine_from: Vector2 = (bones["pelvis"] as Transform2D).origin
	var spine_to: Vector2 = (bones["chest"] as Transform2D).origin
	overlay.draw_line(spine_from, spine_to, Color(1, 1, 1, 0.8), width)
	var wrap0 := {}
	var reading := Metrics.read(pose, rig, str(_args["role"]), wrap0)
	var font := ThemeDB.fallback_font
	var size := int(15 / float(_args["scale"]))
	for side in ["r", "l"]:
		var lower: Transform2D = bones["arm_lower_" + side]
		var elbow := absf(float(reading["elbow_" + side]))
		var wrist := absf(float(reading["wrist_" + side]))
		var bad := elbow > Metrics.ELBOW_LIMIT or wrist > Metrics.WRIST_LIMIT or float(reading["stretch_" + side]) > 1.1
		var colour := Color(1.0, 0.25, 0.25) if bad else Color(0.7, 1.0, 0.7)
		var text := "E%d W%d" % [roundi(elbow), roundi(wrist)]
		if float(reading["stretch_" + side]) > 1.05:
			text += " x%.2f" % float(reading["stretch_" + side])
		var at := lower.origin + Vector2(8 if side == "r" else -8 - size * 4.2, -6)
		overlay.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.9))
		overlay.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, colour)
