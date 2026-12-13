extends "res://scripts/ui/characters/composite_batter.gd"
## Build 30 generic batter review skin. High-resolution R2 bookends and the supplied low-resolution
## pose candidates stay as complete alpha images, each with one embedded bat.

const CANDIDATES := "res://data/characters/batter_review_candidates.json"
const READY_GRIP := Vector2(837, 513)
const FINISH_GRIP := Vector2(376, 505)
const POSE_KEYS := ["ready", "acceleration", "contact", "followthrough", "finish", "return", "ready"]

var _times: Array[float]
var _grips: Array[Vector2]
var _heads: Array[Vector2]
var _impact_offset := Vector2.ZERO


func setup(batter: Node2D) -> void:
	super.setup(batter)
	var candidates: Dictionary = Cast.json(CANDIDATES)
	_poses.merge(candidates)
	for key in candidates:
		_nodes[key] = _build_pose(key)
	_times = [batter.driver.event("plant") + .015, batter.driver.event("launch") - .015, _contact_time,
		_contact_time + .11, _finish_time + .055, _finish_time + .50, _return_time]
	for key in POSE_KEYS:
		_grips.append(_canonical(_v(_poses[key]["grip"]), key))
		_heads.append(_canonical(_v(_poses[key]["helmet_top"]), key))


func _texture_path(key: String) -> String:
	if key in ["ready", "contact"]:
		return super._texture_path(key)
	return ART + str(_poses[key]["file"])


func _canonical(point: Vector2, key: String) -> Vector2:
	if key == "contact":
		return super._canonical(point, key)
	var pose: Dictionary = _poses[key]
	var ground := _ground(pose)
	var scale := _source_scale if key == "ready" else 1135.0 / (ground.y - float(pose["helmet_top"][1]))
	var mapped := ORIGIN + (point - ground) * scale
	var grip := _v(pose["grip"])
	var goal := READY_GRIP if key == "ready" else (FINISH_GRIP if key == "finish" else _v(pose["goal"]))
	var support := 1.0 - smoothstep(grip.y + 8.0, lerpf(grip.y, ground.y, .84), point.y)
	if key == "ready":
		# The knit and shoulder may deform slightly while the helmet and stance
		# retain their height. The full correction follows the painted gloves.
		var glove := smoothstep(373.0, 403.0, point.x)
		support *= 0.15 + 0.85 * glove
	var drift := goal - (ORIGIN + (grip - ground) * scale)
	return mapped + drift * support


func show_time(time: float, sweet_target := Vector2.INF) -> String:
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
	var grip_adjustment := (grip_path - authored) / PPU
	var head_path := _heads[interval].lerp(_heads[interval + 1], blend)
	var helmet_adjustment := (head_path - _canonical(_v(_poses[key]["helmet_top"]), key)) / PPU
	if time < _contact_time:
		_impact_offset = Vector2.ZERO
	var visible_target := sweet_target
	if key == "contact":
		var nominal := (_sweet_goal - ORIGIN) / PPU
		if sweet_target.is_finite():
			_impact_offset = sweet_target - nominal
		elif _impact_offset != Vector2.ZERO:
			# Keep the off-centre reach on the painted barrel as hitstop ends.
			visible_target = nominal + grip_adjustment + _impact_offset * (1.0 - smoothstep(_contact_time, _contact_time + .065, time))
	_display(key, key, Vector2.ZERO, 0.0, grip_adjustment, visible_target, helmet_adjustment)
	return key
