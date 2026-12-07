extends SceneTree
## PB-CHAR-002 skin preview: the demo skins (cellist, dice pitcher, chef, fox) next to the temporary set in their
## roles, expression heads, and the stage and close tiers side by side. Design and review reference only. Usage:
## xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/skin_capture.gd -- --capture-dir=/abs/dir
## Clip mode (with --write-movie and --fixed-fps 30): -- --loop=12 plays the demo characters in turn.

const Rig := preload("res://scripts/ui/characters/ball_player_rig.gd")
const Library := preload("res://scripts/ui/characters/rig_library.gd")
const Skins := preload("res://scripts/ui/characters/character_skins.gd")
const Palette := preload("res://scripts/ui/match/team_palette.gd")
const FONT := preload("res://assets/fonts/diamond_sans_korean.otf")
const DEMO := "res://tests/fixtures/character_demo/skins.json"
const SKIN_ROWS := [
	["temp_sd", "기본 임시 세트"],
	["demo_cellist", "첼리스트 타자"],
	["demo_dice", "주사위 투수"],
	["demo_chef", "요리사 타자"],
	["demo_fox", "여우 장난꾸러기"],
]
## [role, clip, seconds, expression, column label]
const COLUMNS := [
	["batter", "back/stance", 0.3, "", "타석 대기"],
	["batter", "back/swing", 0.42, "", "스윙"],
	["batter", "back/swing", 0.62, "", "팔로스루"],
	["pitcher", "front/set", 0.4, "focus", "투구 준비"],
	["pitcher", "front/pitch", 1.12, "focus", "투구 릴리스"],
	["runner", "side/run", 0.1, "joy", "주루"],
	["fielder", "front/ready", 0.2, "", "수비"],
]
const EXPRESSIONS := ["", "focus", "joy", "upset"]

var _dir := "user://skin_capture"
var _loop := 0.0
var _kit := Palette.kit(Color("#c8740f"), Color("#ffe08a"))


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			_dir = argument.trim_prefix("--capture-dir=")
		if argument.begins_with("--loop="):
			_loop = float(argument.trim_prefix("--loop="))
	Skins.register(JSON.parse_string(FileAccess.get_file_as_string(DEMO)))
	call_deferred("_run")


func _run() -> void:
	if _loop > 0.0:
		await _clip()
		quit()
		return
	DirAccess.make_dir_recursive_absolute(_dir)
	await _lineup()
	await _expressions()
	await _tiers()
	quit()


func _canvas(size: Vector2i, color := Color("#3f6b4f")) -> Control:
	DisplayServer.window_set_size(size)
	root.size = size
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var canvas := Control.new()
	canvas.size = size
	root.add_child(canvas)
	var back := ColorRect.new()
	back.color = color
	back.size = size
	canvas.add_child(back)
	return canvas


func _label(canvas: Control, text: String, at: Vector2, size := 15) -> void:
	var label := Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color("#10203a"))
	label.add_theme_constant_override("outline_size", 4)
	canvas.add_child(label)


func _figure(canvas: Control, skin: String, role: String, tier: String, at: Vector2, height: float) -> Rig:
	var rig := Rig.new()
	canvas.add_child(rig)
	rig.setup(role, skin, _kit, tier)
	rig.place(at, height)
	return rig


func _save(canvas: Control, file: String) -> void:
	for frame in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := _dir.path_join(file)
	root.get_texture().get_image().save_png(path)
	print("Captured ", path)
	canvas.queue_free()
	await process_frame


## Every demo skin (rows) in each role and clip (columns), stage tier at broadcast-like size and close tier larger.
func _lineup() -> void:
	var cell := Vector2(150, 190)
	var size := Vector2i(int(cell.x * (COLUMNS.size() + 1)), int(cell.y * SKIN_ROWS.size() + 40))
	var canvas := _canvas(size)
	for column in COLUMNS.size():
		_label(canvas, COLUMNS[column][4], Vector2(cell.x * (column + 1) + 30, 8), 16)
	for row in SKIN_ROWS.size():
		_label(canvas, "%s\n%s" % [SKIN_ROWS[row][1], SKIN_ROWS[row][0]], Vector2(8, 40 + row * cell.y + 70), 15)
		for column in COLUMNS.size():
			var spec: Array = COLUMNS[column]
			var rig := _figure(canvas, SKIN_ROWS[row][0], spec[0], "close",
				Vector2(cell.x * (column + 1.5), 40 + cell.y * (row + 1) - 14), cell.y * 0.74)
			rig.set_expression(spec[3])
			rig.pose(spec[1], spec[2])
	await _save(canvas, "char002-demo-lineup.png")


## Expression heads: neutral, focus, joy and upset in the front and side views, for two skins.
func _expressions() -> void:
	var cell := Vector2(170, 210)
	var rows := [["temp_sd", "pitcher", "front/set"], ["demo_fox", "pitcher", "front/set"], ["temp_sd", "runner", "side/lead"],
		["demo_dice", "runner", "side/lead"]]
	var size := Vector2i(int(cell.x * (EXPRESSIONS.size() + 0.8)), int(cell.y * rows.size() + 40))
	var canvas := _canvas(size, Color("#355d46"))
	for column in EXPRESSIONS.size():
		_label(canvas, ["기본", "집중 focus", "기쁨 joy", "실망 upset"][column], Vector2(cell.x * (column + 0.8) + 40, 8), 16)
	for row in rows.size():
		_label(canvas, "%s\n%s" % [rows[row][0], rows[row][2]], Vector2(6, 40 + row * cell.y + 80), 13)
		for column in EXPRESSIONS.size():
			var rig := _figure(canvas, rows[row][0], rows[row][1], "close",
				Vector2(cell.x * (column + 1.3), 40 + cell.y * (row + 1) - 12), cell.y * 0.86)
			rig.set_expression(EXPRESSIONS[column])
			rig.pose(rows[row][2], 0.3)
	await _save(canvas, "char002-expressions.png")


## Stage tier (broadcast, half resolution) and close tier (direct batting, full resolution) of the same characters,
## drawn at the same large size so the resolution difference shows; plus the broadcast size for reference.
func _tiers() -> void:
	var rows := [["demo_cellist", "batter", "back/swing", 0.62], ["demo_chef", "batter", "back/swing", 0.62],
		["demo_dice", "pitcher", "front/set", 0.4]]
	var cell := Vector2(300, 360)
	var size := Vector2i(int(cell.x * 2 + 200), int(cell.y * rows.size() + 40))
	var canvas := _canvas(size)
	var notes := []
	for row in rows.size():
		var spec: Array = rows[row]
		for column in 2:
			var rig := _figure(canvas, spec[0], spec[1], ["stage", "close"][column],
				Vector2(cell.x * (column + 0.5), 40 + cell.y * (row + 1) - 30), cell.y * 0.62)
			rig.pose(spec[2], spec[3])
			var sheet := rig.sheet()
			notes.append(["%s %s  %dx%d  %.0f KB" % [spec[0], sheet["tier"], sheet["size"].x, sheet["size"].y,
				sheet["bytes"] / 1024.0], Vector2(cell.x * column + 16, 40 + cell.y * row + 6)])
		var small := _figure(canvas, spec[0], spec[1], "stage", Vector2(cell.x * 2 + 100, 40 + cell.y * (row + 1) - 120), 78)
		small.pose(spec[2], spec[3])
	_label(canvas, "stage (중계, 0.5배 해상도)", Vector2(40, 8), 16)
	_label(canvas, "close (직접 타격, 1.0배)", Vector2(cell.x + 40, 8), 16)
	_label(canvas, "중계 실제 크기", Vector2(cell.x * 2 + 30, 8), 16)
	for item in notes:
		_label(canvas, item[0], item[1], 13)
	await _save(canvas, "char002-tiers.png")


## Clip mode: each demo character plays its role's motion with expression changes, stage tier at broadcast size
## next to the close tier.
func _clip() -> void:
	var canvas := _canvas(Vector2i(720, 1280))
	var title := Label.new()
	title.add_theme_font_override("font", FONT)
	title.add_theme_font_size_override("font_size", 30)
	title.position = Vector2(30, 40)
	canvas.add_child(title)
	var plays := [["demo_cellist", "batter", ["back/stance", "back/swing", "back/slump"], "첼리스트 타자"],
		["demo_dice", "pitcher", ["front/set", "front/pitch", "front/set"], "주사위 투수 (준비 자세에서만 주사위 표시)"],
		["demo_chef", "batter", ["back/stance", "back/swing", "back/stance"], "요리사 타자"],
		["demo_fox", "runner", ["side/lead", "side/run", "side/run"], "여우 장난꾸러기 (귀, 꼬리)"],
		["demo_fox", "pitcher", ["front/set", "front/pitch", "front/set"], "표정 교체: 집중 → 기쁨 → 실망"]]
	var seconds_each := _loop / plays.size()
	for play in plays:
		title.text = play[3]
		var big := _figure(canvas, play[0], play[1], "close", Vector2(360, 1040), 760)
		var small := _figure(canvas, play[0], play[1], "stage", Vector2(620, 1180), 90)
		var frames := int(seconds_each * 30)
		for frame in frames:
			var t := frame / 30.0
			var part := mini(int(t / seconds_each * 3.0), 2)
			var clip_name: String = play[2][part]
			var local := t - part * seconds_each / 3.0
			for rig in [big, small]:
				rig.set_expression(["focus", "joy", "upset"][part])
				rig.pose(clip_name, local if Library.clip_length(clip_name) > 0.0 else 0.0)
			await process_frame
		big.queue_free()
		small.queue_free()
