extends SceneTree
## PB-ANIM-004 measurement (prototype only): the pitcher alone, per loadout (R1: the final art, final_a / final_b).
## Driver cost per 60 Hz frame (springs included), mesh apply, set_skin, parts and vertices; then each loadout on
## screen alone for draw calls and video memory, and the pitcher together with the Encore batter (both rigs, no stage).
##   xvfb-run -a godot --path . --rendering-driver <opengl3|opengl3_es> --resolution 720x1280 \
##     --script res://prototypes/anim_004/measure.gd

const MeshRig := preload("res://prototypes/anim_003/mesh_rig.gd")
const Driver := preload("res://prototypes/anim_004/pitch_driver.gd")
const SwingDriver := preload("res://prototypes/anim_003/swing_driver.gd")
const SKINS := "res://prototypes/anim_004/skins/"
const LOADOUTS := ["final_a", "final_b"]
const FRAMES := 300

var _rig: Dictionary
var _driver: Driver
var _phase := 0
var _frame := 0
var _subject: Node2D
var _samples: Array = []
var _labels := []


func _initialize() -> void:
	get_root().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	_rig = JSON.parse_string(FileAccess.get_file_as_string("res://prototypes/anim_004/rig_pitcher.json"))
	_driver = Driver.new(_rig, Driver.load_motion("res://prototypes/anim_004/pitch.json"))
	print("renderer=", RenderingServer.get_current_rendering_driver_name(), " adapter=",
		RenderingServer.get_video_adapter_name())
	var step := 1.0 / 60.0
	var n := int(_driver.length / step)
	var start := Time.get_ticks_usec()
	var poses := []
	for i in n:
		poses.append(_driver.pose_at(i * step))
	var driver_us := float(Time.get_ticks_usec() - start) / n
	start = Time.get_ticks_usec()
	for i in n:
		_driver.hand_at(i * step)
	var hand_us := float(Time.get_ticks_usec() - start) / n
	print("cpu driver_us=%.1f hand_at_us=%.1f (one smear sample)" % [driver_us, hand_us])
	for loadout in LOADOUTS:
		var rig := MeshRig.new()
		rig.skins_dir = SKINS
		get_root().add_child(rig)
		rig.setup(_rig, loadout)
		start = Time.get_ticks_usec()
		for i in 3:
			rig.set_skin(loadout)
		var skin_ms := float(Time.get_ticks_usec() - start) / 3000.0
		start = Time.get_ticks_usec()
		for i in n * 3:
			rig.apply(poses[i % n])
		var apply_us := float(Time.get_ticks_usec() - start) / (n * 3)
		print("cpu loadout=%s apply_us=%.1f set_skin_ms=%.1f vertices=%d parts=%d" % [loadout, apply_us, skin_ms,
			rig.vertex_count, rig.part_names().size()])
		rig.queue_free()
	_labels = LOADOUTS.duplicate()
	_labels.append("final_a+encore_r2")


func _make(label: String) -> void:
	if is_instance_valid(_subject):
		_subject.queue_free()
	_subject = Node2D.new()
	get_root().add_child(_subject)
	var holder := Node2D.new()
	holder.position = Vector2(360, 900)
	holder.scale = Vector2.ONE * 1.2
	_subject.add_child(holder)
	var rig := MeshRig.new()
	rig.skins_dir = SKINS
	holder.add_child(rig)
	rig.setup(_rig, label.split("+")[0])
	rig.apply(_driver.pose_at(1.0))
	if label.contains("+"):
		var batter_rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://prototypes/anim_003/rig_back.json"))
		var swing := SwingDriver.new(batter_rig, JSON.parse_string(FileAccess.get_file_as_string("res://prototypes/anim_003/swing.json")))
		var b_holder := Node2D.new()
		b_holder.position = Vector2(300, 1250)
		b_holder.scale = Vector2.ONE * 1.4
		_subject.add_child(b_holder)
		var batter := MeshRig.new()
		b_holder.add_child(batter)
		batter.setup(batter_rig, "encore_r2")
		batter.apply(swing.pose_at(1.0))


func _process(_delta: float) -> bool:
	if _phase >= _labels.size():
		return true
	if _frame == 0:
		_make(_labels[_phase])
		_samples.clear()
	_frame += 1
	if _frame > 10:
		_samples.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	if _frame >= 40:
		var vram := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
		print("gpu %s draw_calls=%d video_mem_mb=%.1f" % [_labels[_phase], _samples.max(), vram])
		_phase += 1
		_frame = 0
	return false
