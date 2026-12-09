extends SceneTree
## PB-ANIM-003-R1 full-stage measurement (prototype only). Plays the PoC stage (mesh rig, smear, ghost cellos, impact
## effects, HUD) frame by frame at 60 Hz over three swing cycles and times, per frame:
##   update_us  the stage's _update(): driver pose, mesh apply, smear/ghost sampling, camera, haptic sync
##   draw_us    the stage's custom draw callbacks (smear fan, ball and burst, HUD), wrapped where they are connected
##   render     the viewport's measured render CPU and GPU time, draw calls
## Works on the PoC commit too (same scene path and _update()), so before/after use one script.
##   xvfb-run -a -s "-screen 0 720x1280x24" godot --path . --rendering-driver opengl3 --resolution 720x1280 \
##     --script res://prototypes/anim_003/measure_stage.gd -- --mode=poc --result=perfect --buttons=0

const STAGE := "res://prototypes/anim_003/poc_stage.tscn"
const CYCLES := 3
const WARMUP := 30

var _stage: Control
var _frame := 0
var _t := 0.0
var _frames := 0
var _update_us: Array = []
var _draw_us: Array = []
var _render_cpu: Array = []
var _render_gpu: Array = []
var _draw_calls: Array = []
var _draw_acc := 0
var _wrapped := false


func _initialize() -> void:
	get_root().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_root().content_scale_factor = 1.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(get_root().get_viewport_rid(), true)
	_stage = (load(STAGE) as PackedScene).instantiate()
	_stage.fixed_time = 0.0
	_stage.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_stage.size = Vector2(720, 1280)
	get_root().add_child(_stage)
	print("renderer=", RenderingServer.get_current_rendering_driver_name(), " adapter=",
		RenderingServer.get_video_adapter_name())


## Replaces each draw-signal connection of the stage's effect nodes with a timed call of the same callable.
func _wrap_draws() -> void:
	var nodes: Array = []
	for panel in _stage._panels:
		for key in ["smear", "fx"]:
			if panel.has(key) and is_instance_valid(panel[key]):
				nodes.append(panel[key])
	if is_instance_valid(_stage._hud):
		nodes.append(_stage._hud)
	for node in nodes:
		for c in (node as CanvasItem).draw.get_connections():
			var target: Callable = c["callable"]
			(node as CanvasItem).draw.disconnect(target)
			(node as CanvasItem).draw.connect(func() -> void:
				var start := Time.get_ticks_usec()
				target.call()
				_draw_acc += Time.get_ticks_usec() - start)


func _process(_delta: float) -> bool:
	get_root().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	if not _wrapped:
		if _stage._panels.is_empty():
			return false
		_wrap_draws()
		_stage.set_process(false)
		_frames = int(ceil(_stage.cycle_length() * 60.0)) * CYCLES
		_wrapped = true
	# Previous frame's draw time (draw callbacks run after this _process, before rendering).
	if _frame > WARMUP:
		_draw_us.append(_draw_acc)
		var vp := get_root().get_viewport_rid()
		_render_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
		_render_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		_draw_calls.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	_draw_acc = 0
	_t = fmod(_frame / 60.0, _stage.cycle_length())
	_stage.fixed_time = _t
	_stage._clock = _t
	var start := Time.get_ticks_usec()
	_stage._update()
	if _frame >= WARMUP:
		_update_us.append(Time.get_ticks_usec() - start)
	_frame += 1
	if _frame < _frames + WARMUP + 1:
		return false
	var total: Array = []
	for i in mini(_update_us.size(), _draw_us.size()):
		total.append(float(_update_us[i]) + float(_draw_us[i]))
	print("frames=%d cycle_s=%.3f" % [total.size(), _stage.cycle_length()])
	_report("update_us", _update_us)
	_report("draw_us", _draw_us)
	_report("stage_cpu_us", total)
	_report("render_cpu_ms", _render_cpu)
	_report("render_gpu_ms", _render_gpu)
	_report("draw_calls", _draw_calls)
	return true


func _report(name: String, values: Array) -> void:
	var sorted := values.duplicate()
	sorted.sort()
	var sum := 0.0
	for v in sorted:
		sum += float(v)
	print("%s median=%.2f p95=%.2f max=%.2f mean=%.2f" % [name, float(sorted[sorted.size() / 2]),
		float(sorted[int(sorted.size() * 0.95)]), float(sorted[-1]), sum / sorted.size()])
