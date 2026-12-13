extends SceneTree
## Replays a full delivery and recovery for each pitch through the live batting field.

const Practice = preload("res://scripts/domain/batting_practice.gd")
const Field = preload("res://scripts/ui/batting_field.gd")
const Kit = {"main": Color("#244770"), "accent": Color("#e4b85c")}
const OPPONENT = {"main": Color("#8a1c24"), "accent": Color.WHITE}
const FPS := 60
const CASE_SECONDS := 3.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(360, 640)
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
	var field := Field.new()
	field.size = root.size
	field.live_framing = true
	field.clip_contents = true
	root.add_child(field)
	var banner := Label.new()
	banner.z_index = Field.LIFT + 1
	banner.position = Vector2(16, 30)
	banner.add_theme_font_size_override("font_size", 16)
	banner.add_theme_constant_override("outline_size", 6)
	root.add_child(banner)
	await process_frame
	field.dress(Kit, OPPONENT)
	field.set_pitcher("test-rook", OPPONENT)
	field.set_batter("test-ash", Kit)
	for type in ["fastball", "curveball", "slider", "changeup"]:
		var game := Practice.new()
		game.begin(settings, {"batter_skills": {"contact": 75, "power": 78, "discipline": 57},
			"pitcher_skills": {"velocity": 60, "control": 60, "stamina": 60}, "seed": 7, "pitch_type": type})
		game.next_pitch()
		field.begin_pitch(false)
		banner.text = "%s  /  %d km/h" % [type.to_upper(), int(game.pitch["speed_kmh"])]
		for frame in roundi(CASE_SECONDS * FPS):
			var elapsed := float(frame) / FPS
			game.advance(elapsed)
			field.render(game, elapsed, 0.0, -1.0)
			game.paused = true
			await process_frame
			game.paused = false
		print("%s %d km/h  %.4f s  %s" % [type, game.pitch["speed_kmh"], game.pitch["flight"], game.last["kind"]])
	quit()
