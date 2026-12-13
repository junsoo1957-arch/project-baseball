extends SceneTree
## Read-only visual fixture. Selects actual judged results from fixed seed/delay
## pairs, then replays eight pitches through the production presentation nodes.

const Practice = preload("res://scripts/domain/batting_practice.gd")
const Field = preload("res://scripts/ui/batting_field.gd")
const Effect = preload("res://scripts/ui/batting_effect.gd")
const Kit = {"main": Color("#244770"), "accent": Color("#e4b85c")}
const OPPONENT = {"main": Color("#8a1c24"), "accent": Color.WHITE}
const CASE_SECONDS := 2.20
const FPS := 30

var _settings: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(360, 640)
	_settings = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
	var field := Field.new()
	field.size = root.size
	field.live_framing = true
	field.clip_contents = true
	root.add_child(field)
	var impact := Effect.new()
	impact.size = field.size
	impact.z_index = Field.LIFT
	root.add_child(impact)
	impact.world_to_screen = field.screen_contact
	var banner := Label.new()
	banner.z_index = Field.LIFT + 1
	banner.position = Vector2(14.0, 14.0)
	banner.add_theme_font_size_override("font_size", 16)
	banner.add_theme_constant_override("outline_size", 6)
	root.add_child(banner)
	await process_frame
	field.dress(Kit, OPPONENT)
	field.set_pitcher("test-rook", OPPONENT)
	field.set_batter("test-ash", Kit)
	for type in ["fastball", "curveball", "slider", "changeup"]:
		await _replay(field, impact, banner, type, {"type": type, "seed": 7})
	for label in ["ground", "line", "fly", "home_run"]:
		var fixture := _fixture(label)
		if fixture.is_empty():
			printerr("Missing fixed fixture: " + label)
			quit(1)
			return
		await _replay(field, impact, banner, label, fixture)
	quit()


func _game(setup: Dictionary) -> Practice:
	var game := Practice.new()
	game.begin(_settings, {"batter_skills": {"contact": 75, "power": 78, "discipline": 57},
		"pitcher_skills": {"velocity": 60, "control": 60, "stamina": 60},
		"seed": setup["seed"], "pitch_type": setup["type"]})
	game.next_pitch()
	return game


func _fixture(label: String) -> Dictionary:
	for seed_id in range(1, 650):
		for offset in [-.09, 0.0, .06]:
			var setup := {"seed": seed_id, "type": "fastball", "offset": offset}
			var game := _game(setup)
			game.swing(game.preparation() + float(game.pitch["flight"]) + offset)
			var desired: String = "single" if label == "ground" else ("double" if label == "line" else ("triple" if label == "fly" else "home_run"))
			if game.last.get("outcome", "") == desired and (label != "ground" or game.last["timing"] != "perfect"):
				return setup
	return {}


func _replay(field: Control, impact: Control, banner: Label, name: String, fixture: Dictionary) -> void:
	var game := _game(fixture)
	var input: float = game.preparation() + float(game.pitch["flight"]) + float(fixture.get("offset", 0.0))
	var has_swing := fixture.has("offset")
	var swung := false
	field.begin_pitch(false)
	impact.clear()
	banner.text = "%s  /  %d km/h" % [name.replace("_", " ").to_upper(), game.pitch["speed_kmh"]]
	for frame in roundi(CASE_SECONDS * FPS):
		var elapsed := float(frame) / FPS
		var just_swung := has_swing and not swung and elapsed >= input
		game.advance(elapsed)
		if just_swung:
			game.swing(input)
			swung = true
		var feedback := maxf(0.0, elapsed - input) if swung else 0.0
		field.visual_shake = impact.shake()
		field.visual_zoom = impact.camera_scale()
		field.render(game, elapsed, feedback, feedback if swung else -1.0)
		if just_swung:
			impact.show_contact(game.last, field.contact_position(game.last))
		game.paused = true
		await process_frame
		game.paused = false
	print("%s %d %s" % [name, game.pitch["speed_kmh"], game.last])
