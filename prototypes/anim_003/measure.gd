extends SceneTree
## PB-ANIM-003 measurement (prototype only). CPU cost per frame of the PoC (driver + mesh apply) against the Build 26
## clip rig, mesh sizes, and draw calls / frame time of each alone on screen.
##   xvfb-run -a godot --path . --rendering-driver <opengl3|opengl3_es> --resolution 720x1280 \
##     --script res://prototypes/anim_003/measure.gd

const MeshRig := preload("res://prototypes/anim_003/mesh_rig.gd")
const Driver := preload("res://prototypes/anim_003/swing_driver.gd")
const OldRig := preload("res://scripts/ui/characters/ball_player_rig.gd")
const Palette := preload("res://scripts/ui/match/team_palette.gd")
const FRAMES := 600
## R2: the final Encore skin (one atlas) next to the R1 parts and the generic player.
const SKINS := ["encore", "encore_r2", "generic"]

var _rig_data: Dictionary
var _driver: Driver
var _subject: Node2D
var _phase := 0
var _frame := 0
var _gpu := {}
var _times: Array = []


func _initialize() -> void:
	get_root().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_root().content_scale_factor = 1.0
	_rig_data = JSON.parse_string(FileAccess.get_file_as_string("res://prototypes/anim_003/rig_back.json"))
	var motion: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://prototypes/anim_003/swing.json"))
	_driver = Driver.new(_rig_data, motion)
	print("renderer=", RenderingServer.get_current_rendering_driver_name(), " method=",
		RenderingServer.get_current_rendering_method(), " adapter=", RenderingServer.get_video_adapter_name())
	_cpu()


func _usec(callable: Callable, count: int) -> float:
	var start := Time.get_ticks_usec()
	for i in count:
		callable.call(i)
	return float(Time.get_ticks_usec() - start) / count


func _cpu() -> void:
	var step := 1.0 / 60.0
	var n := int(_driver.length / step)
	# Sequential playback (the springs advance 4 fixed steps per 60 Hz frame).
	var driver_us := _usec(func(i: int) -> void: _driver.pose_at(i * step), n)
	var poses := []
	for i in n:
		poses.append(_driver.pose_at(i * step))
	for skin in SKINS:
		var rig := MeshRig.new()
		get_root().add_child(rig)
		rig.setup(_rig_data, skin)
		var setup_us := _usec(func(_i: int) -> void: rig.set_skin(skin), 3)
		var apply_us := _usec(func(i: int) -> void: rig.apply(poses[i % n]), n * 3)
		print("cpu skin=%s driver_us=%.1f apply_us=%.1f set_skin_ms=%.1f vertices=%d parts=%d" % [skin, driver_us,
			apply_us, setup_us / 1000.0, rig.vertex_count, rig.part_names().size()])
		rig.queue_free()
	var old := OldRig.new()
	get_root().add_child(old)
	old.setup("batter", "encore", Palette.kit(Color("#1f3f8f"), Color("#f2f2f2")), "close")
	var old_us := _usec(func(i: int) -> void: old.pose("back/bat_swing", fmod(i * step, 1.4)), n * 3)
	print("cpu build26_clip_pose_us=%.1f" % old_us)
	old.queue_free()


func _make(kind: String) -> Node2D:
	var node: Node2D
	if kind == "build26":
		node = OldRig.new()
		get_root().add_child(node)
		node.setup("batter", "encore", Palette.kit(Color("#1f3f8f"), Color("#f2f2f2")), "close")
		node.place(Vector2(360, 1100), 760.0)
	else:
		node = MeshRig.new()
		get_root().add_child(node)
		node.setup(_rig_data, kind)
		node.position = Vector2(390, 1100)
		node.scale = Vector2(1.55, 1.55)
	return node


func _process(_delta: float) -> bool:
	get_root().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var kinds := ["build26"] + SKINS
	if _phase >= kinds.size():
		for k in kinds:
			print("gpu %s" % k, _gpu[k])
		return true
	var kind: String = kinds[_phase]
	if _subject == null:
		_subject = _make(kind)
		_frame = 0
		_times.clear()
	var t := fmod(_frame / 60.0, _driver.length)
	if kind == "build26":
		_subject.pose("back/bat_swing", fmod(_frame / 60.0, 1.4))
	else:
		_subject.apply(_driver.pose_at(t))
	_frame += 1
	if _frame > 20:
		_times.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	if _frame == 60:
		_gpu[kind] = {"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			"video_mem_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, 0.1)}
	if _frame >= FRAMES:
		_times.sort()
		_gpu[kind]["process_ms_median"] = snappedf(_times[_times.size() / 2], 0.01)
		_gpu[kind]["process_ms_p95"] = snappedf(_times[int(_times.size() * 0.95)], 0.01)
		_gpu[kind]["fps"] = Performance.get_monitor(Performance.TIME_FPS)
		_subject.queue_free()
		_subject = null
		_phase += 1
	return false
