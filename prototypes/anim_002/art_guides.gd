extends SceneTree
## PB-ANIM-002-R1 art spec tool (not used by matches). From the approved prototype key poses (motions.json) it writes,
## for each full-body key pose the art team draws:
##   anchors.json  - feet, hands, bat and ball points in rig units (origin: the character's ground point, +x screen
##                   right, +y down; 500 units = standing height), the bounding box and the master canvas pixels
##   <id>_guide.png       - pose guide on the master canvas: gesture skeleton, anchor marks, ground and height lines
##   <id>_guide_label.png - the same with Korean labels and coordinates
##   <id>_proto.png       - the prototype cut-out pose at the same scale (motion reference only)
## and rig layout diagrams (rest pose with bone pivots) for the Encore back and front views and the stage pitcher.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://prototypes/anim_002/art_guides.gd \
##     -- --out=/abs/dir [--measure]

const Rig := preload("res://scripts/ui/characters/ball_player_rig.gd")
const Library := preload("res://scripts/ui/characters/rig_library.gd")
const Palette := preload("res://scripts/ui/match/team_palette.gd")
const Motion := preload("res://prototypes/anim_002/proto_motion.gd")
const MOTIONS := "res://prototypes/anim_002/motions.json"
const FONT := preload("res://assets/fonts/diamond_sans_korean.otf")

## Master canvas: the GPT portrait size. SCALE pixels per rig unit, the ground point at GROUND.
const CANVAS := Vector2i(1024, 1536)
const SCALE := 1.6
const GROUND := Vector2(512, 1290)
## Rig units under the ankle to the sole on flat ground (foot targets sit at y -19).
const SOLE := 19.0

const POSES := [
	{"id": "B01_stance", "who": "batter", "t": 0.0, "name": "준비 자세"},
	{"id": "B02_load", "who": "batter", "t": 0.3, "name": "로드(테이크백 최대)"},
	{"id": "B03_stride", "who": "batter", "t": 0.46, "name": "스트라이드 착지"},
	{"id": "B04_launch", "who": "batter", "t": 0.52, "name": "회전 가속"},
	{"id": "B05_smear_in", "who": "batter", "t": 0.54, "name": "스미어(임팩트 직전)"},
	{"id": "B06_contact", "who": "batter", "t": 0.56, "name": "임팩트"},
	{"id": "B07_smear_out", "who": "batter", "t": 0.585, "name": "스미어(임팩트 직후)"},
	{"id": "B08_extension", "who": "batter", "t": 0.61, "name": "익스텐션"},
	{"id": "B09_finish", "who": "batter", "t": 0.72, "name": "피니시"},
	{"id": "P01_set", "who": "pitcher", "t": 0.0, "name": "세트"},
	{"id": "P02_leg_lift", "who": "pitcher", "t": 0.56, "name": "다리 들기 최고점"},
	{"id": "P03_drive", "who": "pitcher", "t": 0.86, "name": "체중 이동(드라이브)"},
	{"id": "P04_plant_cock", "who": "pitcher", "t": 0.94, "name": "착지·코킹"},
	{"id": "P05_smear", "who": "pitcher", "t": 0.995, "name": "스미어(팔 가속)"},
	{"id": "P06_release", "who": "pitcher", "t": 1.03, "name": "릴리스"},
	{"id": "P07_follow", "who": "pitcher", "t": 1.16, "name": "팔로스루"},
	{"id": "P08_field_ready", "who": "pitcher", "t": 1.42, "name": "수비 자세"},
]

const JOINTS := ["pelvis", "spine", "head", "arm_upper_r", "arm_lower_r", "hand_r", "arm_upper_l", "arm_lower_l",
	"hand_l", "leg_upper_r", "leg_lower_r", "foot_r", "leg_upper_l", "leg_lower_l", "foot_l"]
## Gesture skeleton segments drawn on the guide: [from, to, colour key].
const SEGMENTS := [["pelvis", "spine", "body"], ["spine", "head", "body"], ["arm_upper_r", "arm_lower_r", "right"],
	["arm_lower_r", "hand_r", "right"], ["arm_upper_l", "arm_lower_l", "left"], ["arm_lower_l", "hand_l", "left"],
	["leg_upper_r", "leg_lower_r", "right"], ["leg_lower_r", "foot_r", "right"], ["leg_upper_l", "leg_lower_l", "left"],
	["leg_lower_l", "foot_l", "left"], ["arm_upper_r", "arm_upper_l", "body"], ["leg_upper_r", "leg_upper_l", "body"]]
const COLORS := {"body": Color("#404040"), "right": Color("#d33a2c"), "left": Color("#2c6fd3"), "bat": Color("#e08a00"),
	"ball": Color("#00a060"), "ground": Color("#7a5a3a")}

var _out := ""
var _measure := false
var _data: Dictionary
var _viewport: SubViewport


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument == "--measure":
			_measure = true
	_run.call_deferred()


func _run() -> void:
	_data = JSON.parse_string(FileAccess.get_file_as_string(MOTIONS))
	DirAccess.make_dir_recursive_absolute(_out)
	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.size = CANVAS
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	var report := {"_about": "PB-ANIM-002-R1 key pose anchors. Rig units: origin at the character's ground point "
		+ "(placement point), +x screen right, +y down, standing height 500. canvas_px: the same point on the "
		+ "1024x1536 master canvas (1.6 px per rig unit, ground at 512,1290).",
		"canvas": [CANVAS.x, CANVAS.y], "scale_px_per_unit": SCALE, "ground_px": [GROUND.x, GROUND.y], "poses": []}
	for spec in POSES:
		report["poses"].append(await _pose(spec))
	if not _measure:
		var file := FileAccess.open(_out.path_join("anchors.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(report, " ", false) + "\n")
		file.close()
		for layout in [["batter", "encore", "close", "layout_encore_back"], ["fielder", "encore", "close",
				"layout_encore_front"], ["pitcher", "", "stage", "layout_stage_pitcher_front"]]:
			await _layout(layout[0], layout[1], layout[2], layout[3])
	quit()


func _make_rig(who: String) -> Node2D:
	var rig := Rig.new()
	_viewport.add_child(rig)
	if who == "batter":
		rig.setup("batter", "encore", Palette.kit(Color("#1f2d5a"), Color("#e7c15a")), "close")
	else:
		rig.setup("pitcher", "", Palette.kit(Color("#b02a2a"), Color("#ffe08a")), "stage")
	rig.place(GROUND, 500.0 * SCALE)
	Motion.prepare(rig)
	return rig


func _pose(spec: Dictionary) -> Dictionary:
	var who: String = spec["who"]
	var motion := Motion.new(_data[who])
	var rig := _make_rig(who)
	var state := motion.state_at(float(spec["t"]))
	motion.pose_state(rig, state)
	var solved := Motion.solve(motion.view, state)
	var points := {}
	for joint in JOINTS:
		points[joint] = rig.bone_point(joint)
	for side in ["r", "l"]:
		var ankle: Transform2D = rig.transform * (rig._local["foot_" + side] as Transform2D)
		points["sole_" + side] = ankle * Vector2(0, SOLE)
	if who == "batter":
		var sheet: Dictionary = rig.sheet()
		var art: String = rig.art_name("bat")
		var k := 1.0 / float(sheet["scales"].get(art, sheet["scale"]))
		var pivot: Vector2 = sheet["pivots"][art]
		var size: Vector2 = (sheet["regions"][art] as Rect2).size
		var hand: Transform2D = rig.transform * (rig._local["hand_r"] as Transform2D) \
			* Transform2D(0.0, Vector2(1.0, solved["c:batlen"]), 0.0, Vector2.ZERO)
		points["bat_sweet"] = hand * ((sheet["tips"][art] - pivot) * k)
		points["bat_end"] = hand * ((Vector2(pivot.x, 0.0) - pivot) * k)
		points["bat_knob"] = hand * ((Vector2(pivot.x, size.y) - pivot) * k)
	else:
		points["ball"] = rig.bone_point("hand_r")
		points["glove"] = rig.bone_point("hand_l")
	await process_frame
	await process_frame
	var image := _viewport.get_texture().get_image()
	var used := image.get_used_rect()
	var bbox := Rect2((Vector2(used.position) - GROUND) / SCALE, Vector2(used.size) / SCALE)
	var anchors := {}
	for key in points:
		var p: Vector2 = points[key]
		anchors[key] = {"unit": [snappedf((p.x - GROUND.x) / SCALE, 0.1), snappedf((p.y - GROUND.y) / SCALE, 0.1)],
			"canvas_px": [roundi(p.x), roundi(p.y)]}
	print("%s bbox units x %.0f..%.0f y %.0f..%.0f px %s" % [spec["id"], bbox.position.x, bbox.end.x,
		bbox.position.y, bbox.end.y, used])
	if not _measure:
		image.save_png(_out.path_join(spec["id"] + "_proto.png"))
	rig.queue_free()
	await process_frame
	if not _measure:
		await _guide(spec, points, false)
		await _guide(spec, points, true)
	return {"id": spec["id"], "who": who, "name": spec["name"], "prototype_time": spec["t"],
		"turn_deg": snappedf(rad_to_deg(solved["c:turn"]), 1), "hips_deg": snappedf(rad_to_deg(solved["c:hips"]), 1),
		"bbox_units": [snappedf(bbox.position.x, 1), snappedf(bbox.position.y, 1), snappedf(bbox.end.x, 1),
			snappedf(bbox.end.y, 1)], "anchors": anchors}


func _guide(spec: Dictionary, points: Dictionary, labels: bool) -> void:
	var board := Node2D.new()
	_viewport.add_child(board)
	board.draw.connect(func() -> void: _draw_guide(board, spec, points, labels))
	board.queue_redraw()
	await process_frame
	await process_frame
	var image := _viewport.get_texture().get_image()
	image.save_png(_out.path_join(spec["id"] + ("_guide_label.png" if labels else "_guide.png")))
	board.queue_free()
	await process_frame


func _draw_guide(board: Node2D, spec: Dictionary, points: Dictionary, labels: bool) -> void:
	board.draw_rect(Rect2(Vector2.ZERO, CANVAS), Color(1, 1, 1, 1))
	# 50-unit grid, ground line, standing-height line, centre line.
	for i in range(-12, 13):
		var x := GROUND.x + i * 50 * SCALE
		board.draw_line(Vector2(x, 0), Vector2(x, CANVAS.y), Color(0, 0, 0, 0.06 if i % 2 else 0.12), 1.0)
	for i in range(-18, 6):
		var y := GROUND.y + i * 50 * SCALE
		board.draw_line(Vector2(0, y), Vector2(CANVAS.x, y), Color(0, 0, 0, 0.06 if i % 2 else 0.12), 1.0)
	board.draw_line(Vector2(0, GROUND.y), Vector2(CANVAS.x, GROUND.y), COLORS["ground"], 3.0)
	board.draw_line(Vector2(0, GROUND.y - 500 * SCALE), Vector2(CANVAS.x, GROUND.y - 500 * SCALE),
		Color(0.5, 0.2, 0.6, 0.6), 2.0)
	board.draw_line(Vector2(GROUND.x, GROUND.y - 12), Vector2(GROUND.x, GROUND.y + 12), COLORS["ground"], 3.0)
	for segment in SEGMENTS:
		board.draw_line(points[segment[0]], points[segment[1]], COLORS[segment[2]], 7.0)
	for side in ["r", "l"]:
		board.draw_line(points["foot_" + side], points["sole_" + side], COLORS["right" if side == "r" else "left"], 7.0)
	# Head: a circle on the neck, the size of the SD head (about 200 units across).
	var neck: Vector2 = points["head"]
	var up: Vector2 = (points["head"] - points["spine"]).normalized()
	board.draw_arc(neck + up * 95 * SCALE, 100 * SCALE, 0, TAU, 48, COLORS["body"], 4.0)
	if points.has("bat_sweet"):
		board.draw_line(points["bat_knob"], points["bat_end"], COLORS["bat"], 9.0)
		board.draw_circle(points["bat_sweet"], 12, COLORS["bat"])
	if points.has("ball"):
		board.draw_circle(points["ball"], 11, COLORS["ball"])
	for key in ["hand_r", "hand_l", "sole_r", "sole_l"]:
		board.draw_circle(points[key], 9, COLORS["right" if key.ends_with("_r") else "left"])
	board.draw_circle(points["pelvis"], 8, COLORS["body"])
	if not labels:
		return
	board.draw_string(FONT, Vector2(24, 54), "%s  %s" % [spec["id"], spec["name"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 40,
		Color.BLACK)
	board.draw_string(FONT, Vector2(24, 96), "빨강 = 캐릭터의 오른쪽 팔다리, 파랑 = 왼쪽, 주황 = 배트, 초록 = 공 · 좌표는 리그 단위(키 500)", HORIZONTAL_ALIGNMENT_LEFT,
		-1, 24, Color(0.2, 0.2, 0.2))
	board.draw_string(FONT, Vector2(24, GROUND.y - 500 * SCALE - 8), "키 500 기준선", HORIZONTAL_ALIGNMENT_LEFT, -1, 22,
		Color(0.5, 0.2, 0.6))
	board.draw_string(FONT, Vector2(700, GROUND.y + 30), "지면 · 기준점 (512, 1290)", HORIZONTAL_ALIGNMENT_LEFT, -1, 22,
		COLORS["ground"])
	var names := [["sole_r", "오른발 접지점"], ["sole_l", "왼발 접지점"], ["hand_r", "오른손(그립)"], ["hand_l", "왼손"],
		["pelvis", "골반 중심"], ["bat_knob", "배트 손잡이 끝"], ["bat_sweet", "배트 타격점"], ["bat_end", "배트 끝"],
		["ball", "공"], ["glove", "글러브"]]
	var number := 0
	for entry in names:
		if not points.has(entry[0]):
			continue
		number += 1
		var p: Vector2 = points[entry[0]]
		var badge := p + Vector2(18, -18).rotated(number * 0.9)
		board.draw_circle(badge, 13, Color.BLACK)
		board.draw_string(FONT, badge + Vector2(-13, 7), str(number), HORIZONTAL_ALIGNMENT_CENTER, 26, 18, Color.WHITE)
		var at := Vector2(24 + ((number - 1) % 2) * 500, 1380 + ((number - 1) / 2) * 32)
		board.draw_circle(at + Vector2(0, -7), 12, Color.BLACK)
		board.draw_string(FONT, at + Vector2(-12, 0), str(number), HORIZONTAL_ALIGNMENT_CENTER, 24, 17, Color.WHITE)
		var text := "%s (%d, %d)" % [entry[1], roundi((p.x - GROUND.x) / SCALE), roundi((p.y - GROUND.y) / SCALE)]
		board.draw_string(FONT, at + Vector2(22, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.BLACK)


## Rest pose with every bone pivot marked and named, at 2 px per rig unit (the Encore parts' resolution is 0.5).
func _layout(role: String, skin: String, tier: String, name: String) -> void:
	var scale := 2.0
	var ground := Vector2(512, 1240)
	var backdrop := ColorRect.new()
	backdrop.color = Color("#f4f1ea")
	backdrop.size = Vector2(CANVAS)
	_viewport.add_child(backdrop)
	var rig := Rig.new()
	_viewport.add_child(rig)
	rig.setup(role, skin, Palette.kit(Color("#1f2d5a"), Color("#e7c15a")), tier)
	rig.place(ground, 500.0 * scale)
	var board := Node2D.new()
	board.z_index = 10
	_viewport.add_child(board)
	var view: String = Library.spec()["roles"][role]["view"]
	board.draw.connect(func() -> void:
		board.draw_line(Vector2(0, ground.y), Vector2(CANVAS.x, ground.y), COLORS["ground"], 3.0)
		board.draw_string(FONT, Vector2(20, 46), "%s · %s 시점 · 기본 자세 · 1 리그 단위 = 2px" % [name, view],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color.BLACK)
		var row := 0
		for joint in JOINTS:
			var p := rig.bone_point(joint)
			var color: Color = COLORS["right"] if joint.ends_with("_r") else (COLORS["left"] if joint.ends_with("_l") else COLORS["body"])
			board.draw_circle(p, 8, color)
			board.draw_circle(p, 8, Color.WHITE, false, 2.0)
			var unit := (p - ground) / scale
			var text := "%s (%d, %d)" % [joint, roundi(unit.x), roundi(unit.y)]
			var at := Vector2(20 + (row % 3) * 335, 1290 + (row / 3) * 44)
			board.draw_circle(at + Vector2(6, -8), 6, color)
			board.draw_string(FONT, at + Vector2(18, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.BLACK)
			row += 1
		board.draw_string(FONT, Vector2(20, 90), "점 = Bone2D 피벗(부품 회전 중심). 좌표는 지면 기준 리그 단위(+y 아래)",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.25, 0.25, 0.25)))
	board.queue_redraw()
	await process_frame
	await process_frame
	_viewport.get_texture().get_image().save_png(_out.path_join(name + ".png"))
	for node in [backdrop, rig, board]:
		node.queue_free()
	await process_frame
