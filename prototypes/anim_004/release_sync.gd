extends SceneTree
## PB-ANIM-004 release sync check (prototype only). Renders the pitcher (or game) view around the release and writes,
## per frame, the screen points of the ball the hand holds (pose.ball) and of the flying ball (stage.ball_at) with the
## frame PNG, so a sheet can mark them:
##   xvfb-run -a -s "-screen 0 720x1280x24" godot --path . --rendering-driver opengl3 --resolution 720x1280 \
##     --script res://prototypes/anim_004/release_sync.gd -- --mode=pitcher --out=/abs/dir
## Output: <out>/sync_<index>.png and <out>/sync.json ({time, offset, state, hand, ball, radius, gap} per frame;
## held_radius: the drawn ball's on-screen radius while an R1 grip hand holds it).

const STAGE := preload("res://prototypes/anim_004/pitch_stage.tscn")
## Frame offsets from the release in seconds: the 60 Hz frames before and after and the last instant in the hand.
const OFFSETS := [-0.05, -0.0333333, -0.0166667, -0.00001, 0.0, 0.0166667, 0.0333333, 0.05, 0.0833333]

var _stage: Control
var _out := ""
var _mode := "pitcher"
var _index := -1
var _wait := 0
var _rows: Array = []


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=")
		if pair.size() == 2 and pair[0] == "out":
			_out = pair[1]
		elif pair.size() == 2 and pair[0] == "mode":
			_mode = pair[1]
	DirAccess.make_dir_recursive_absolute(_out)
	get_root().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_root().content_scale_factor = 1.0
	_stage = STAGE.instantiate()
	_stage.mode = _mode
	_stage.buttons = false
	_stage.fixed_time = 0.0
	_stage.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_stage.size = Vector2(720, 1280)
	get_root().add_child(_stage)


func _process(_delta: float) -> bool:
	if _wait > 0:
		_wait -= 1
		return false
	if _index >= 0:
		get_root().get_texture().get_image().save_png("%s/sync_%02d.png" % [_out, _index])
		_rows.append(_measure(float(_stage.fixed_time), float(OFFSETS[_index])))
	_index += 1
	if _index >= OFFSETS.size():
		var file := FileAccess.open(_out + "/sync.json", FileAccess.WRITE)
		file.store_string(JSON.stringify(_rows, " "))
		for row: Dictionary in _rows:
			print("offset %+.4f state %-5s gap %s" % [row["offset"], row["state"], row["gap"]])
		return true
	_stage.fixed_time = _stage.driver.event("release") + float(OFFSETS[_index])
	_wait = 2
	return false


## Screen points of this frame: the held ball (while in the hand) and the flight's point (from the release on).
func _measure(t: float, offset: float) -> Dictionary:
	var panel: Dictionary = _stage._panels[0]
	var to_screen: Transform2D = Transform2D(0.0, panel["clip"].position) * panel["camera"].transform
	var pose: Dictionary = panel["pose"]
	var hand_field: Vector2 = panel["holder"].transform * _stage.driver.ball_in_hand(_stage.driver.solve(
		_stage.driver.state_at(t)))
	var row := {"time": t, "offset": offset, "state": pose["ball"]["state"], "hand": _xy(to_screen * hand_field)}
	var release: float = _stage.driver.event("release")
	if pose["ball"]["state"] == "hand":
		# R1: the final grip hand draws the ball itself (no ball sprite): where that drawing sits, and its size.
		var rig: Node2D = panel["rig"]
		var in_hand: Vector2 = rig.drawn_ball_point() if panel["drawn_ball"] else (panel["ball"] as Sprite2D).position
		row["ball"] = _xy(to_screen * (panel["holder"].transform * in_hand))
		if panel["drawn_ball"]:
			row["held_radius"] = rig.ball_radius() * float(pose.get("scale", 1.0)) * panel["holder"].transform.get_scale().x \
				* panel["camera"].transform.get_scale().x
	if t >= release - 0.00002:
		var flown: Dictionary = _stage.ball_at(panel, maxf(t, release))
		var flown_screen: Vector2 = to_screen * flown["at"]
		row["flight"] = _xy(flown_screen)
		row["radius"] = flown["radius"] * panel["camera"].transform.get_scale().x
		if row.has("ball"):
			row["gap"] = "%.4f" % Vector2(row["ball"][0], row["ball"][1]).distance_to(flown_screen)
	if not row.has("gap"):
		row["gap"] = "-"
	return row


func _xy(v: Vector2) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001)]
