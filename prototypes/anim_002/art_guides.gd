extends SceneTree
## PB-ANIM-002 art spec tool (not used by matches). From the approved prototype key poses (motions.json), with the
## R2 stance widths, it writes for each full-body key pose the art team draws:
##   anchors.json  - feet, hands, bat and ball points in rig units (origin: the character's placement point, +x screen
##                   right, +y down; 500 units = standing height), the bounding box and the drawing canvas pixels
##   <id>_guide.png       - pose guide on the drawing canvas: gesture skeleton, anchor marks, the fixed foot,
##                          ground and crown lines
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

## Drawing canvas: the GPT portrait size at SCALE pixels per rig unit (Encore crown to sole about 900 px), ground
## line at GROUND_Y. Each pose's placement point is moved sideways (in 10 px steps) to centre the pose on the canvas.
const CANVAS := Vector2i(1024, 1536)
const SCALE := 2.0
const GROUND_Y := 1420.0
## Encore's crown above the ground (rig units), the guide's height line for the batter.
const CROWN := 449.0
## Rig units under the ankle to the sole on flat ground (foot targets sit at y -19).
const SOLE := 19.0

## R2 stance (approved 2026-12-08): the batter's back (right) foot stays planted at (46, 0) through B05; the front
## (left) foot lands at 40% of the height from it in B03 and stays there to B09. Stance width 30% of the height.
## Values are left ankle IK targets (sole - 19). The pelvis is moved half the foot change and lowered a little.
## (B02's raised foot keeps its height; only its sideways position follows the wider stance.)
const R2_FOOT_L := {"B01_stance": [-89, -19], "B02_load": [-60, -64], "B03_stride": [-134, -19],
	"B04_launch": [-134, -19], "B05_smear_in": [-134, -19], "B06_contact": [-134, -19], "B07_smear_out": [-134, -19],
	"B08_extension": [-134, -19], "B09_finish": [-134, -19]}
const R2_PELVIS_DROP := 8.0
## R2: right after contact the cello heads toward the pitcher (into the screen), so it is drawn foreshortened; this
## also keeps the widest pose inside the canvas margins.
const R2_BATLEN := {"B07_smear_out": 0.62}
## The foot the frame is registered by: planted through the pose and the ones next to it.
const FIXED := {"B01_stance": "sole_r", "B02_load": "sole_r", "B03_stride": "sole_r", "B04_launch": "sole_r",
	"B05_smear_in": "sole_r", "B06_contact": "sole_l", "B07_smear_out": "sole_l", "B08_extension": "sole_l",
	"B09_finish": "sole_l", "P01_set": "sole_r", "P02_leg_lift": "sole_r", "P03_drive": "sole_r",
	"P04_plant_cock": "sole_l", "P05_smear": "sole_l", "P06_release": "sole_l", "P07_follow": "sole_l",
	"P08_field_ready": "sole_r"}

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
	var report := {"_about": "PB-ANIM-002-R2 key pose anchors. Rig units: origin at the character's placement "
		+ "point, +x screen right, +y down, standing height 500. canvas_px: the same point on the 1024x1536 GPT "
		+ "drawing canvas (2.0 px per rig unit, ground line y 1420, placement point at origin_px of each pose). "
		+ "fixed: the planted foot the frame is registered by.",
		"canvas": [CANVAS.x, CANVAS.y], "scale_px_per_unit": SCALE, "ground_y_px": GROUND_Y, "poses": []}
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
	rig.place(Vector2(CANVAS.x * 0.5, GROUND_Y), 500.0 * SCALE)
	Motion.prepare(rig)
	return rig


func _pose(spec: Dictionary) -> Dictionary:
	var who: String = spec["who"]
	var motion := Motion.new(_data[who])
	var rig := _make_rig(who)
	var state := motion.state_at(float(spec["t"]))
	if R2_FOOT_L.has(spec["id"]):
		var foot := Vector2(R2_FOOT_L[spec["id"]][0], R2_FOOT_L[spec["id"]][1])
		state["pelvis"] = (state["pelvis"] as Vector2) + Vector2((foot.x - (state["foot_l"] as Vector2).x) * 0.5,
			R2_PELVIS_DROP)
		state["foot_l"] = foot
		# Keep the front leg slightly bent: if its foot is out of reach, slide the pelvis toward the front foot and lower it.
		var rest := Library.rest(motion.view)
		var moved := 0
		while moved < 40 and _out_of_reach(rest, state):
			state["pelvis"] = (state["pelvis"] as Vector2) + Vector2(-1.0, 1.0)
			moved += 1
		if moved > 0:
			print("%s pelvis moved %d units left and down to reach the feet" % [spec["id"], moved])
		# Squash scales the body about the placement point and would slide the planted feet; the art draws the
		# compression itself.
		state["squash"] = 0.0
	if R2_BATLEN.has(spec["id"]):
		print("%s batlen %.2f -> %.2f" % [spec["id"], state["batlen"], R2_BATLEN[spec["id"]]])
		state["batlen"] = R2_BATLEN[spec["id"]]
	motion.pose_state(rig, state)
	var solved := Motion.solve(motion.view, state)
	# Centre the pose: render, move the placement point by half the margin difference, repeat (a pose cut off at
	# one edge needs a second pass).
	for _pass in 4:
		await process_frame
		await process_frame
		var used_now := _viewport.get_texture().get_image().get_used_rect()
		var shift := snappedf((CANVAS.x - used_now.position.x - used_now.end.x) * 0.5, 10.0)
		if absf(shift) < 10.0:
			break
		rig.position.x += shift
	var origin := rig.position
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
	var bbox := Rect2((Vector2(used.position) - origin) / SCALE, Vector2(used.size) / SCALE)
	var anchors := {}
	for key in points:
		var p: Vector2 = points[key]
		anchors[key] = {"unit": [snappedf((p.x - origin.x) / SCALE, 0.1), snappedf((p.y - origin.y) / SCALE, 0.1)],
			"canvas_px": [roundi(p.x), roundi(p.y)]}
	print("%s origin %s bbox units x %.0f..%.0f y %.0f..%.0f px %s margins L%d R%d T%d" % [spec["id"], origin,
		bbox.position.x, bbox.end.x, bbox.position.y, bbox.end.y, used, used.position.x, CANVAS.x - used.end.x,
		used.position.y])
	if not _measure:
		image.save_png(_out.path_join(spec["id"] + "_proto.png"))
	rig.queue_free()
	await process_frame
	if not _measure:
		await _guide(spec, points, origin, false)
		await _guide(spec, points, origin, true)
	return {"id": spec["id"], "who": who, "name": spec["name"], "prototype_time": spec["t"],
		"origin_px": [roundi(origin.x), roundi(origin.y)], "fixed": FIXED[spec["id"]],
		"turn_deg": snappedf(rad_to_deg(solved["c:turn"]), 1), "hips_deg": snappedf(rad_to_deg(solved["c:hips"]), 1),
		"bbox_units": [snappedf(bbox.position.x, 1), snappedf(bbox.position.y, 1), snappedf(bbox.end.x, 1),
			snappedf(bbox.end.y, 1)], "anchors": anchors}


## Whether the front (left) leg, the one R2 moves, would have to stretch past 97% of its length to reach its foot.
func _out_of_reach(rest: Dictionary, state: Dictionary) -> bool:
	var pelvis: Vector2 = rest["pelvis"] + (state["pelvis"] as Vector2)
	var hips := deg_to_rad(float(state.get("hips", 0.0)))
	var hip: Vector2 = pelvis + Motion.turned(rest["leg_upper_l"], hips)
	var reach: float = (rest["leg_lower_l"] as Vector2).length() + (rest["foot_l"] as Vector2).length()
	return hip.distance_to(state["foot_l"] as Vector2) > reach * 0.97


func _guide(spec: Dictionary, points: Dictionary, origin: Vector2, labels: bool) -> void:
	var board := Node2D.new()
	_viewport.add_child(board)
	board.draw.connect(func() -> void: _draw_guide(board, spec, points, origin, labels))
	board.queue_redraw()
	await process_frame
	await process_frame
	var image := _viewport.get_texture().get_image()
	image.save_png(_out.path_join(spec["id"] + ("_guide_label.png" if labels else "_guide.png")))
	board.queue_free()
	await process_frame


func _draw_guide(board: Node2D, spec: Dictionary, points: Dictionary, origin: Vector2, labels: bool) -> void:
	board.draw_rect(Rect2(Vector2.ZERO, CANVAS), Color(1, 1, 1, 1))
	# 50-unit grid from the placement point, ground line, height line, safe margin.
	for i in range(-12, 13):
		var x := origin.x + i * 50 * SCALE
		board.draw_line(Vector2(x, 0), Vector2(x, CANVAS.y), Color(0, 0, 0, 0.06 if i % 2 else 0.12), 1.0)
	for i in range(-15, 2):
		var y := GROUND_Y + i * 50 * SCALE
		board.draw_line(Vector2(0, y), Vector2(CANVAS.x, y), Color(0, 0, 0, 0.06 if i % 2 else 0.12), 1.0)
	board.draw_rect(Rect2(Vector2(40, 40), Vector2(CANVAS) - Vector2(80, 80)), Color(0.85, 0.3, 0.3, 0.35), false, 2.0)
	board.draw_line(Vector2(0, GROUND_Y), Vector2(CANVAS.x, GROUND_Y), COLORS["ground"], 3.0)
	var top := CROWN if spec["who"] == "batter" else 500.0
	board.draw_line(Vector2(0, GROUND_Y - top * SCALE), Vector2(CANVAS.x, GROUND_Y - top * SCALE),
		Color(0.5, 0.2, 0.6, 0.6), 2.0)
	board.draw_line(Vector2(origin.x, GROUND_Y - 12), Vector2(origin.x, GROUND_Y + 12), COLORS["ground"], 3.0)
	# The fixed (planted) foot: a ring the drawing is registered by.
	var fixed: Vector2 = points[FIXED[spec["id"]]]
	board.draw_arc(fixed, 26, 0, TAU, 40, Color.BLACK, 4.0)
	board.draw_line(fixed + Vector2(-38, 0), fixed + Vector2(38, 0), Color.BLACK, 2.0)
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
	board.draw_string(FONT, Vector2(48, GROUND_Y - top * SCALE - 8), ("앙코르 정수리(발바닥에서 약 900px)"
		if spec["who"] == "batter" else "키 500 기준선(1000px)"), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.5, 0.2, 0.6))
	board.draw_string(FONT, Vector2(48, 132), "검은 고리 = 고정 발(%s) · 빨간 사각형 = 여백 40px 안전선" % (
		"오른발" if FIXED[spec["id"]] == "sole_r" else "왼발"), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.2, 0.2, 0.2))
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
		var at := Vector2(64 + ((number - 1) % 3) * 320, 1470 + ((number - 1) / 3) * 24)
		board.draw_circle(at + Vector2(0, -6), 10, Color.BLACK)
		board.draw_string(FONT, at + Vector2(-10, 0), str(number), HORIZONTAL_ALIGNMENT_CENTER, 20, 15, Color.WHITE)
		var text := "%s (%d, %d)" % [entry[1], roundi((p.x - origin.x) / SCALE), roundi((p.y - origin.y) / SCALE)]
		board.draw_string(FONT, at + Vector2(16, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color.BLACK)
	board.draw_string(FONT, Vector2(48, 162), "지면선 y %d · 배치점 x %d · 좌표 = 배치점 기준 리그 단위(1단위 = 2px)"
		% [roundi(GROUND_Y), roundi(origin.x)], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, COLORS["ground"])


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
