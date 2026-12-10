extends "res://prototypes/anim_006/r2/composite_batter.gd"
## Staging only. High-resolution R2 bookends and the supplied low-resolution
## pose candidates stay as complete alpha images, each with one embedded bat.

const R3_DIR := "res://prototypes/anim_006/r3/"
const GUIDE := "res://docs/pb-anim-006-r2/guide_anchors.json"
const POSE_KEYS := ["ready", "acceleration", "contact", "followthrough", "finish", "return", "ready"]

var _guide: Dictionary
var _times: Array[float]
var _grips: Array[Vector2]


func setup(batter: Node2D) -> void:
	_guide = JSON.parse_string(FileAccess.get_file_as_string(GUIDE))["poses"]
	super.setup(batter)
	var candidates: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(R3_DIR + "candidates.json"))
	_poses.merge(candidates)
	for key in candidates:
		_nodes[key] = _build_pose(key)
	_times = [batter.driver.event("plant") + .015, batter.driver.event("launch") - .015, _contact_time,
		_contact_time + .11, _finish_time + .055, _finish_time + .50, _return_time]
	for key in POSE_KEYS:
		_grips.append(_canonical(_v(_poses[key]["grip"]), key))


func _texture_path(key: String) -> String:
	if key in ["ready", "contact"]:
		return super._texture_path(key)
	return R3_DIR + str(_poses[key]["file"])


func _canonical(point: Vector2, key: String) -> Vector2:
	if key == "contact":
		return super._canonical(point, key)
	var pose: Dictionary = _poses[key]
	var ground := _ground(pose)
	var scale := _source_scale if key == "ready" else 1135.0 / (ground.y - float(pose["helmet_top"][1]))
	var mapped := ORIGIN + (point - ground) * scale
	var grip := _v(pose["grip"])
	var goal := _v(_guide[key]["grip_px"]) if key in ["ready", "finish"] else _v(pose["goal"])
	var support := 1.0 - smoothstep(grip.y + 8.0, lerpf(grip.y, ground.y, .84), point.y)
	if key == "ready":
		# The knit and shoulder may deform slightly while the helmet and stance
		# retain their height. The full correction follows the painted gloves.
		var glove := smoothstep(367.0, 400.0, point.x)
		var above_helmet := 1.0 - smoothstep(95.0, 120.0, point.y)
		support *= 0.15 + 0.85 * maxf(glove, above_helmet)
	var drift := goal - (ORIGIN + (grip - ground) * scale)
	return mapped + drift * support


func show_time(time: float) -> String:
	var interval := 0
	while interval < _times.size() - 2 and time > _times[interval + 1]:
		interval += 1
	var blend := smoothstep(_times[interval], _times[interval + 1], time)
	var key: String = POSE_KEYS[interval]
	# The contact drawing takes over on the exact judgement frame. Keep it
	# there during the existing hitstop; the live rig already freezes its time.
	if interval == 1:
		key = "contact" if time >= _contact_time - 0.0001 else key
	elif blend >= .5:
		key = POSE_KEYS[interval + 1]
	var grip_path := _grips[interval].lerp(_grips[interval + 1], blend)
	var authored := _canonical(_v(_poses[key]["grip"]), key)
	_display(key, key, Vector2.ZERO, 0.0, (grip_path - authored) / PPU)
	return key
