extends SceneTree
## PB-CHAR-ASSET-001 review captures of Encore's official skin: before/after against the temporary set in every
## stage role, her four expressions, club kit colours and the packed part sheets. Design reference only. Usage:
## xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/encore_capture.gd -- --capture-dir=/abs/dir
## Clip mode (with --write-movie and --fixed-fps 30): -- --loop=12 plays her batting, running and fielding motions.

const Rig := preload("res://scripts/ui/characters/ball_player_rig.gd")
const Library := preload("res://scripts/ui/characters/rig_library.gd")
const Skins := preload("res://scripts/ui/characters/character_skins.gd")
const Palette := preload("res://scripts/ui/match/team_palette.gd")
const FONT := preload("res://assets/fonts/diamond_sans_korean.otf")
## [role, clip, seconds, expression, column label]
const COLUMNS := [
	["batter", "back/stance", 0.3, "", "타석 대기"],
	["batter", "back/swing", 0.42, "", "스윙"],
	["batter", "back/swing", 0.62, "", "팔로스루"],
	["runner", "side/lead", 0.2, "", "리드"],
	["runner", "side/run", 0.1, "joy", "주루"],
	["fielder", "front/ready", 0.2, "focus", "수비 준비"],
	["fielder", "front/catch", 0.3, "", "포구"],
	["fielder", "front/throw", 0.3, "", "송구"],
]
const EXPRESSIONS := [["", "기본"], ["focus", "집중"], ["joy", "기쁨"], ["upset", "실망"]]
## Design navy (approved sheet), the user's club, a red club and the pearl road kit.
const KITS := [["#1f2d5a", "#e7c15a", "디자인 네이비"], ["#c8740f", "#ffe08a", "사용자 구단"], ["#b4232f", "#ffd3d3", "적색 구단"],
	["#eef2f8", "#1f2d5a", "원정(펄)"]]

var _dir := "user://encore_capture"
var _loop := 0.0


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			_dir = argument.trim_prefix("--capture-dir=")
		if argument.begins_with("--loop="):
			_loop = float(argument.trim_prefix("--loop="))
	call_deferred("_run")


func _run() -> void:
	if _loop > 0.0:
		await _clip()
		quit()
		return
	DirAccess.make_dir_recursive_absolute(_dir)
	await _before_after()
	await _expressions()
	await _kits()
	_sheets()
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


func _figure(canvas: Control, skin: String, role: String, kit: Dictionary, at: Vector2, height: float, tier := "close") -> Rig:
	var rig := Rig.new()
	canvas.add_child(rig)
	rig.setup(role, skin, kit, tier)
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


## Rows: temporary set (before) and Encore (after) in each role and clip, plus a broadcast-size row.
func _before_after() -> void:
	var cell := Vector2(170, 250)
	var size := Vector2i(int(cell.x * (COLUMNS.size() + 0.8)), int(cell.y * 2 + 150))
	var canvas := _canvas(size)
	var kit := Palette.kit(Color("#1f2d5a"), Color("#e7c15a"))
	for column in COLUMNS.size():
		_label(canvas, COLUMNS[column][4], Vector2(cell.x * (column + 0.8) + 40, 8), 16)
	var rows := [["temp_sd", "적용 전\n임시 SD"], ["encore", "적용 후\n앙코르"]]
	for row in rows.size():
		_label(canvas, rows[row][1], Vector2(8, 40 + row * cell.y + 90), 16)
		for column in COLUMNS.size():
			var spec: Array = COLUMNS[column]
			var rig := _figure(canvas, rows[row][0], spec[0], kit, Vector2(cell.x * (column + 1.3), 40 + cell.y * (row + 1) - 14),
				cell.y * 0.86)
			rig.set_expression(spec[3])
			rig.pose(spec[1], spec[2])
	_label(canvas, "중계\n실제 크기", Vector2(8, size.y - 100), 14)
	for column in COLUMNS.size():
		var spec: Array = COLUMNS[column]
		for index in 2:
			var rig := _figure(canvas, ["temp_sd", "encore"][index], spec[0], kit,
				Vector2(cell.x * (column + 1.3) + (index * 2 - 1) * 34, size.y - 12), 84, "stage")
			rig.pose(spec[1], spec[2])
	await _save(canvas, "encore-before-after-rig.png")


func _expressions() -> void:
	var cell := Vector2(230, 330)
	var size := Vector2i(int(cell.x * EXPRESSIONS.size()), int(cell.y + 50))
	var canvas := _canvas(size, Color("#355d46"))
	var kit := Palette.kit(Color("#1f2d5a"), Color("#e7c15a"))
	for column in EXPRESSIONS.size():
		_label(canvas, EXPRESSIONS[column][1], Vector2(cell.x * column + 90, 8), 18)
		var rig := _figure(canvas, "encore", "fielder", kit, Vector2(cell.x * (column + 0.5), 40 + cell.y * 1.3), cell.y * 1.4)
		rig.set_expression(EXPRESSIONS[column][0])
		rig.pose("front/idle", 0.0)
	await _save(canvas, "encore-expressions.png")


func _kits() -> void:
	var cell := Vector2(210, 300)
	var size := Vector2i(int(cell.x * KITS.size()), int(cell.y + 40))
	var canvas := _canvas(size)
	for column in KITS.size():
		var spec: Array = KITS[column]
		_label(canvas, spec[2], Vector2(cell.x * column + 50, 8), 16)
		var kit := Palette.kit(Color(spec[0]), Color(spec[1]))
		var rig := _figure(canvas, "encore", ["fielder", "batter", "runner", "fielder"][column], kit,
			Vector2(cell.x * (column + 0.5), 40 + cell.y - 10), cell.y * 0.9)
		rig.pose(["front/ready", "back/stance", "side/lead", "front/idle"][column], 0.2)
	await _save(canvas, "encore-kits.png")


## The packed stage sheets (colour and kit mask) of each view, as the game builds them.
func _sheets() -> void:
	for pair in [["back", "batter"], ["side", "runner"], ["front", "fielder"]]:
		var sheet := Skins.sheet("encore", pair[0], "stage", pair[1])
		var path := _dir.path_join("encore-sheet-%s.png" % pair[0])
		(sheet["texture"] as Texture2D).get_image().save_png(path)
		(sheet["mask"] as Texture2D).get_image().save_png(path.get_basename() + "-mask.png")
		print("Captured ", path, " ", sheet["size"], " ", sheet["bytes"] / 1024, " KB")


## Clip mode: her batting, running and fielding motions with expression changes, close tier next to broadcast size.
func _clip() -> void:
	var canvas := _canvas(Vector2i(720, 1280))
	var title := Label.new()
	title.add_theme_font_override("font", FONT)
	title.add_theme_font_size_override("font_size", 30)
	title.position = Vector2(30, 40)
	canvas.add_child(title)
	var kit := Palette.kit(Color("#1f2d5a"), Color("#e7c15a"))
	var plays := [["batter", ["back/stance", "back/swing", "back/slump"], "앙코르 타격: 대기 → 스윙 → 실망"],
		["runner", ["side/lead", "side/run", "side/run"], "앙코르 주루 (측면)"],
		["fielder", ["front/ready", "front/catch", "front/throw"], "앙코르 1루 수비: 집중 → 기쁨 → 실망"]]
	var seconds_each := _loop / plays.size()
	for play in plays:
		title.text = play[2]
		var big := _figure(canvas, "encore", play[0], kit, Vector2(360, 1040), 760)
		var small := _figure(canvas, "encore", play[0], kit, Vector2(620, 1180), 90, "stage")
		var frames := int(seconds_each * 30)
		for frame in frames:
			var t := frame / 30.0
			var part := mini(int(t / seconds_each * 3.0), 2)
			var clip_name: String = play[1][part]
			var local := t - part * seconds_each / 3.0
			for rig in [big, small]:
				rig.set_expression(["focus", "joy", "upset"][part])
				rig.pose(clip_name, local if Library.clip_length(clip_name) > 0.0 else 0.0)
			await process_frame
		big.queue_free()
		small.queue_free()
