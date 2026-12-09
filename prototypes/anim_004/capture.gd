extends SceneTree
## PB-ANIM-004 capture tool (copy of anim_003/capture.gd for the pitch stage) (prototype only). Renders the stage at fixed wall-clock times into PNG frames.
##   godot --path . --rendering-driver opengl3 --resolution WxH --script res://prototypes/anim_004/capture.gd \
##     -- --mode=compare --buttons=0 --times=0,0.8,1.1 --out=/abs/dir --prefix=cmp
## or --range=<start>,<end>,<step> for video frames (<prefix>_<index>.png with four digits).
## Each frame: <out>/<prefix>_<index>.png (times are the stage's wall clock).

const STAGE := preload("res://prototypes/anim_004/pitch_stage.tscn")

var _stage: Control
var _times: Array = []
var _out := ""
var _prefix := "frame"
var _size := Vector2i(1280, 720)
var _index := -1
var _wait := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=")
		if pair.size() != 2:
			continue
		match pair[0]:
			"times":
				for v in pair[1].split(","):
					_times.append(float(v))
			"range":
				var r := pair[1].split(",")
				var t := float(r[0])
				while t <= float(r[1]) + 0.00001:
					_times.append(t)
					t += float(r[2])
			"out":
				_out = pair[1]
			"prefix":
				_prefix = pair[1]
			"size":
				var wh := pair[1].split("x")
				_size = Vector2i(int(wh[0]), int(wh[1]))
	DirAccess.make_dir_recursive_absolute(_out)
	get_root().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_root().content_scale_factor = 1.0
	DisplayServer.window_set_size(_size)
	get_root().size = _size
	_stage = STAGE.instantiate()
	_stage.fixed_time = 0.0
	_stage.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_stage.size = Vector2(_size)
	get_root().add_child(_stage)


func _process(_delta: float) -> bool:
	get_root().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_root().content_scale_factor = 1.0
	if _stage.size != Vector2(_size):
		_stage.size = Vector2(_size)
	if _wait > 0:
		_wait -= 1
		return false
	if _index >= 0:
		var image := get_root().get_texture().get_image()
		image.save_png("%s/%s_%s.png" % [_out, _prefix, ("%04d" if _times.size() > 99 else "%02d") % _index])
	_index += 1
	if _index >= _times.size():
		return true
	_stage.fixed_time = float(_times[_index])
	_wait = 2
	return false
