extends SceneTree
## PB-GAMEPLAY-002-R1: stills of the live direct batting field (stadium, 2.5D pitcher, batter, catcher, ball) at fixed
## moments of one pitch, the same frames on any commit, for before/after comparisons of the full body.
## xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/batting_pose_capture.gd --
##   --out=/abs/dir [--batter=test-ash] [--encore] [--pitcher=test-rook] [--offset=0.0 | --take] [--seed=7]
##   [--size=720x1280]   (--take: no swing; the input moments then follow the plate arrival)
## Moments (seconds of the pitch clock): idle, windup, release, stride (0.2 s before the plate), contact (input
## frame), then 0.05, 0.15, 0.35, 0.9 and 1.6 s after the input. --offset moves the input from the plate arrival
## (negative = early). Files: <out>/<nn>-<moment>.png and a 5x2 contact sheet <out>/sheet.png.
const Practice = preload("res://scripts/domain/batting_practice.gd")
const Field = preload("res://scripts/ui/batting_field.gd")
const Skins = preload("res://scripts/ui/characters/character_skins.gd")

var _out := ""
var _size := Vector2i(720, 1280)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var batter := "test-ash"
	var pitcher := "test-rook"
	var offset := 0.0
	var seed := 7
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument.begins_with("--batter="):
			batter = argument.trim_prefix("--batter=")
		elif argument.begins_with("--pitcher="):
			pitcher = argument.trim_prefix("--pitcher=")
		elif argument.begins_with("--offset="):
			offset = float(argument.trim_prefix("--offset="))
		elif argument == "--take":
			offset = INF
		elif argument.begins_with("--seed="):
			seed = int(argument.trim_prefix("--seed="))
		elif argument.begins_with("--size="):
			var parts := argument.trim_prefix("--size=").split("x")
			_size = Vector2i(int(parts[0]), int(parts[1]))
	if "--encore" in OS.get_cmdline_user_args():
		Skins.register({"players": {batter: "encore"}})
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = _size
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
	var home := {"main": Color("#1d4f91"), "accent": Color.WHITE, "pants": Color("#d8d8d8")}
	var away := {"main": Color("#8a1c24"), "accent": Color.WHITE, "pants": Color("#d8d8d8")}
	var field := Field.new()
	field.live_framing = true
	field.clip_contents = true
	field.size = Vector2(_size)
	root.add_child(field)
	await process_frame
	field.dress(home, away)
	field.set_pitcher(pitcher, away)
	field.set_batter(batter, home)
	var game := Practice.new()
	game.begin(config, {"batter_skills": {"contact": 60, "power": 60, "discipline": 60},
		"pitcher_skills": {"velocity": 60, "control": 60, "stamina": 60}, "seed": seed, "pitch_type": "fastball"})
	game.next_pitch()
	game.pitch["target"] = Vector2.ZERO
	field.begin_pitch(false)
	var prep := game.preparation()
	var flight := float(game.pitch["flight"])
	var take := is_inf(offset)
	var input := prep + flight + (0.0 if take else offset)
	var moments := [["idle", 0.02], ["windup", prep * 0.55], ["release", prep], ["stride", prep + flight - 0.2],
		["contact", input], ["impact", input + 0.05], ["follow", input + 0.15], ["finish", input + 0.35],
		["recover", input + 0.9], ["return", input + 1.6]]
	var step := 1.0 / 60.0
	var elapsed := 0.0
	var swung := -1.0
	var files: Array[String] = []
	for index in moments.size():
		var target: float = moments[index][1]
		while elapsed + step <= target + 0.0001:
			elapsed += step
			_advance(field, game, elapsed, swung)
			if swung < 0.0 and not take and elapsed >= input - 0.0001:
				game.swing(input)
				swung = input
				_advance(field, game, elapsed, swung)
			await process_frame
		# Hold the frame: the field plays the follow-through on by itself between renders, so freeze it while the
		# frame reaches the screen.
		game.paused = true
		for i in 2:
			await process_frame
		game.paused = false
		if OS.has_environment("POSE_DEBUG"):
			print(moments[index][0], " ", field.batter().points(), " contact=", field.contact_position(game.last) * field.size if not game.last.is_empty() else Vector2.ZERO, " world=", field.get_node("World").transform)
		var path := "%s/%02d-%s.png" % [_out, index, moments[index][0]]
		root.get_texture().get_image().save_png(path)
		files.append(path)
	print("POSE_CAPTURE batter=%s pitcher=%s offset=%.3f result=%s/%s/%s look=%s files=%d" % [batter, pitcher, offset,
		game.last.get("kind", ""), game.last.get("timing", ""), game.last.get("outcome", ""),
		field.pitcher().look if field.pitcher() != null and "look" in field.pitcher() else "?", files.size()])
	_sheet(files)
	quit()


func _advance(field: Control, game: Practice, elapsed: float, swung: float) -> void:
	game.advance(elapsed)
	var feedback := maxf(0.0, elapsed - swung) if swung >= 0.0 else 0.0
	field.render(game, elapsed, feedback, (elapsed - swung) if swung >= 0.0 else -1.0)


func _sheet(files: Array[String]) -> void:
	var cell := Vector2i(_size.x / 4, _size.y / 4)
	var sheet := Image.create(cell.x * 5, cell.y * 2, false, Image.FORMAT_RGB8)
	for index in files.size():
		var image := Image.load_from_file(files[index])
		image.convert(Image.FORMAT_RGB8)
		image.resize(cell.x, cell.y, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, cell), Vector2i(index % 5 * cell.x, index / 5 * cell.y))
	sheet.save_png(_out + "/sheet.png")
