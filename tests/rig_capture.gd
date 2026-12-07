extends SceneTree
## PB-ART-004-R1 rig preview: every clip of every role at evenly spaced phases, in two club kits.
## Design reference only. Usage:
## xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/rig_capture.gd -- --capture-dir=/abs/dir
## Clip mode (with --write-movie and --fixed-fps 30): -- --loop=8 plays each role's motions in turn.

const Rig := preload("res://scripts/ui/characters/ball_player_rig.gd")
const Library := preload("res://scripts/ui/characters/rig_library.gd")
const Palette := preload("res://scripts/ui/match/team_palette.gd")
const PHASES := 6
const ROLE_CLIPS := {
	"pitcher": ["front/set", "front/pitch"],
	"fielder": ["front/idle", "front/ready", "front/catch", "front/throw", "front/run"],
	"catcher": ["back/crouch", "back/catch"],
	"batter": ["back/stance", "back/swing", "back/slump"],
	"runner": ["side/lead", "side/run"],
	"umpire": ["back/umpire"],
}

var _dir := "user://rig_capture"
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
	var kits := [Palette.kit(Color("#c8740f"), Color("#ffe08a")), Palette.kit(Color("#1f4f9a"), Color("#e8f0ff"))]
	for index in kits.size():
		await _sheet(kits[index], "rig-clips-%s.png" % ["home", "away"][index])
	quit()


func _sheet(kit: Dictionary, file: String) -> void:
	var rows := []
	for role in ROLE_CLIPS:
		for name in ROLE_CLIPS[role]:
			rows.append([role, name])
	var cell := Vector2(100, 100)
	var size := Vector2i(int(cell.x * (PHASES + 1.2)), int(cell.y * rows.size()))
	DisplayServer.window_set_size(size)
	root.size = size
	var canvas := Control.new()
	canvas.size = size
	root.add_child(canvas)
	var back := ColorRect.new()
	back.color = Color("#3f6b4f")
	back.size = size
	canvas.add_child(back)
	for row in rows.size():
		var label := Label.new()
		label.text = "%s\n%s" % rows[row]
		label.position = Vector2(4, row * cell.y + 40)
		label.add_theme_font_size_override("font_size", 13)
		canvas.add_child(label)
		var length := Library.clip_length(rows[row][1])
		for phase in PHASES:
			var rig := Rig.new()
			canvas.add_child(rig)
			rig.setup(rows[row][0], "", Palette.kit(Color("#22324a"), Color("#8aa0bd")) if rows[row][0] == "umpire" else kit)
			rig.place(Vector2(cell.x * (phase + 1.7), cell.y * (row + 1) - 10), cell.y * 0.86)
			rig.pose(rows[row][1], length * phase / float(PHASES - 1))
	for frame in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := _dir.path_join(file)
	root.get_texture().get_image().save_png(path)
	print("Captured ", path)
	canvas.queue_free()
	await process_frame


## Each role in turn, posing its clips in real time, for --write-movie.
func _clip() -> void:
	var size := Vector2i(720, 1280)
	var canvas := Control.new()
	canvas.size = size
	root.add_child(canvas)
	var back := ColorRect.new()
	back.color = Color("#3f6b4f")
	back.size = size
	canvas.add_child(back)
	var kit := Palette.kit(Color("#c8740f"), Color("#ffe08a"))
	var rigs := []
	var index := 0
	for role in ROLE_CLIPS:
		var rig := Rig.new()
		canvas.add_child(rig)
		rig.setup(role, "", kit)
		rig.place(Vector2(180 + 360 * (index % 2), 400 + 420 * (index / 2)), 330)
		rigs.append([rig, role])
		index += 1
	var clock := 0.0
	while clock < _loop:
		await process_frame
		clock += 1.0 / 30.0
		for pair in rigs:
			var names: Array = ROLE_CLIPS[pair[1]]
			var total := 0.0
			for name in names:
				total += maxf(Library.clip_length(name), 1.2)
			var t := fposmod(clock, total)
			for name in names:
				var span := maxf(Library.clip_length(name), 1.2)
				if t <= span:
					pair[0].pose(name, t)
					break
				t -= span
