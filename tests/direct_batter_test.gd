extends SceneTree
## PB-CHAR-ASSET-002 direct batter: the character batter of the direct batting screen.
## - styles file checks, per-player style by original player id (not card instance id), default fallback;
## - bat sweet spot on the contact pixel for centred and off-centre contact, the bat held at the grip in every frame;
## - a real manual plate appearance (Encore's player on a card instance) with a controlled clock: the 2.5D batter
##   and pitcher draw (no 3D pass), the character wears Encore's final rig, the bat meets the ball pixel at the input
##   frame, and the verdict, the pitch and the RNG are the same as with the default skin (display never feeds back
##   into the judge).
## PB-INTEGRATION-007: the batter is the 2.5D mesh rig (Encore encore_r2, everyone else the common batter).
const Play := preload("res://scenes/match/play_match_screen.tscn")
const Catalog := preload("res://scripts/infrastructure/player_catalog.gd")
const Loader := preload("res://scripts/infrastructure/test_club_loader.gd")
const Card := preload("res://scripts/domain/player_card.gd")
const Skins := preload("res://scripts/ui/characters/character_skins.gd")
const Library := preload("res://scripts/ui/characters/rig_library.gd")
const DirectBatter := preload("res://scripts/ui/characters/direct_batter.gd")
const Palette := preload("res://scripts/ui/match/team_palette.gd")
const ENCORE_PLAYER := "signature-crimson-blade"

var now := 0
var failures := 0


func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	_test_styles()
	_test_skin_by_player()
	_test_contact_and_grip()
	var encore := await _appearance("")
	Skins.register({"players": {ENCORE_PLAYER: Skins.default_skin()}})
	var plain := await _appearance(Skins.default_skin())
	Skins.reset()
	check(not encore.is_empty() and encore.get("verdict") == plain.get("verdict"),
		"verdict must not depend on the batter's skin: %s vs %s" % [encore.get("verdict"), plain.get("verdict")])
	check(encore.get("pitch") == plain.get("pitch") and encore.get("rng") == plain.get("rng"), "pitch and RNG must match")
	check(encore.get("open") == plain.get("open"), "swing input window frames must match: %s vs %s" % [encore.get("open"), plain.get("open")])
	print("Direct batter: verdict=%s open_frames=%s update median=%d us p95=%d us" % [encore.get("verdict"),
		encore.get("open"), encore.get("median", 0), encore.get("p95", 0)])
	print("Direct batter failures: ", failures)
	quit(int(failures > 0))


func _test_styles() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DirectBatter.STYLES))
	check(DirectBatter.validate(data).is_empty(), "batting_styles.json: %s" % [DirectBatter.validate(data)])
	var broken: Dictionary = data.duplicate(true)
	broken["default"]["clips"]["swing"] = "back/none"
	broken["styles"]["encore"]["effects"][0]["texture"] = "res://missing.png"
	broken["styles"]["encore"]["effects"][1]["at"] = "sky"
	check(DirectBatter.validate(broken).size() == 4, "style check missed broken entries: %s" % [DirectBatter.validate(broken)])
	check(DirectBatter.style_for("encore")["effects"].size() >= 4, "Encore must have her own effects")
	check(DirectBatter.style_for(Skins.default_skin())["effects"].is_empty(), "the default style has no textured effects")
	check(DirectBatter.style_for("no_such_skin")["clips"]["swing"] == "back/bat_swing", "unknown skin falls back to default")


func _test_skin_by_player() -> void:
	var kit := Palette.kit(Color("#1f4f9a"), Color("#e8f0ff"))
	var batter := DirectBatter.new()
	root.add_child(batter)
	batter.setup(ENCORE_PLAYER, kit)
	check(batter.skin_id == "encore" and batter.mesh_skin == "encore_r2", "Encore's player id gives her final 2.5D rig")
	check(not batter.cut_in_art().is_empty() and batter.ceremony_seconds() >= 2.5, "Encore has her cut-in art and ceremony")
	check(batter.kit()["main"] == kit["main"], "the batter wears the batting kit")
	var material: ShaderMaterial = null
	for child in batter.rig.find_children("*", "Polygon2D", true, false):
		material = (child as Polygon2D).material as ShaderMaterial
		if material != null:
			break
	check(material != null and material.get_shader_parameter("main_color") == kit["main"], "club colour on the rig")
	batter.setup("live-sig", kit)
	check(batter.skin_id == Skins.default_skin() and batter.mesh_skin == "generic",
		"a card instance id is not a player id: default skin, common batter")
	check(batter.cut_in_art().is_empty() and batter.style["effects"].is_empty(), "the default batter has no own art")
	batter.setup("", {})
	check(batter.skin_id == Skins.default_skin() and batter.mesh_skin == "generic", "no player gives the common batter")
	batter.free()


func _test_contact_and_grip() -> void:
	var batter := DirectBatter.new()
	root.add_child(batter)
	var field := Vector2(720, 880)
	var crossing := Vector2(380, 600)
	var unit := Vector2(.102, .077) * field.y
	var worst_off := 0.0
	var centre := INF
	for skin_player in [ENCORE_PLAYER, ""]:
		batter.setup(skin_player, {})
		batter.arrange(crossing, unit, field)
		for x in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			for y in [-1.0, 0.0, 1.0]:
				var contact := crossing + Vector2(x, y) * unit
				batter.update({"elapsed": 2.0, "preparation": 1.0, "flight": 0.5, "playback": 0.0, "kind": "ball_in_play",
					"outcome": "single", "input_time": 0.5, "contact": contact})
				var error: float = batter.points()["sweet"].distance_to(contact)
				if x == 0.0 and y == 0.0:
					centre = minf(centre, error) if centre != INF else error
				worst_off = maxf(worst_off, error / maxf(contact.distance_to(crossing), 1.0))
		check(centre < 1.0, "%s: the sweet spot must meet a centred ball (%.2f px)" % [batter.skin_id, centre])
	check(worst_off < 0.15, "off-centre contact misses by %.0f%% of the offset" % (worst_off * 100.0))
	# The bat stays in the hands: its grip is the hands' point and the bat line runs through it in every frame.
	batter.setup(ENCORE_PLAYER, {})
	batter.arrange(crossing, unit, field)
	var worst_grip := 0.0
	var scale := batter.rig.scale.x
	var states := []
	for frame in 40:
		states.append({"elapsed": 1.0 + frame * 0.02, "preparation": 1.0, "flight": 0.5, "target": Vector2(0.4, -0.3),
			"idle": frame * 0.05})
	for kind in ["ball_in_play", "swinging_strike"]:
		for frame in 90:
			states.append({"elapsed": 2.0, "preparation": 1.0, "flight": 0.5, "playback": frame / 30.0, "kind": kind,
				"outcome": "home_run" if kind == "ball_in_play" else "", "input_time": 0.47,
				"contact": crossing + Vector2(40, 30)})
	for state in states:
		batter.update(state)
		var points := batter.points()
		var line: Vector2 = Geometry2D.get_closest_point_to_segment(points["hands"], points["sweet"], points["tip"])
		var behind: bool = (points["hands"] - points["sweet"]).dot(points["tip"] - points["sweet"]) < 0.0
		worst_grip = maxf(worst_grip, 0.0 if behind else line.distance_to(points["hands"]) / scale)
		check(points["feet"].is_finite() and points["tip"].is_finite(), "finite batter points")
	check(worst_grip < 24.0, "the left hand leaves the handle by %.1f rig px" % worst_grip)
	print("Contact: centre %.2f px, off-centre worst %.1f%% of offset; grip worst %.1f rig px" % [centre, worst_off * 100.0, worst_grip])
	batter.free()


## One real manual appearance for Encore's player on a card instance; returns the verdict and display checks.
func _appearance(expected_skin: String) -> Dictionary:
	TranslationServer.set_locale("ko")
	var catalog := Catalog.new()
	var valid := catalog.load_files() and catalog.enable_signatures()
	var home = Loader.load_club(catalog)
	var away = Loader.load_club(catalog)
	away.club_id = "away"
	var player := catalog.find_player(ENCORE_PLAYER)
	var card := Card.new("live-sig", player["player_id"])
	if not valid or not home.register_card(card, player) or not home.assign_starter("1B", card.card_instance_id).is_empty():
		check(false, "fixture")
		return {}
	var play := Play.instantiate()
	root.add_child(play)
	play.setup(home, away, catalog)
	play.launch_mode("manual")
	play._game._rng.seed = 125
	play._game.match_seed = 125
	play._timer.stop()
	var found := false
	for i in 160:
		var offer: Dictionary = play._game.offer()
		if not offer.is_empty():
			if play._game.state()["batter_id"] == card.card_instance_id:
				found = true
				break
			play._game.continue_automatically()
		elif not play._game.tick():
			break
	if not found:
		check(false, "Encore's batter fixture unavailable")
		play.queue_free()
		return {}
	play._on_timeout()
	var screen: Control = play._batting_screen
	if not is_instance_valid(screen):
		check(false, "direct screen did not open")
		play.queue_free()
		return {}
	var start := int(screen._pitch_start)
	now = start
	screen.clock = func() -> int: return now
	screen.set_process(false)
	await process_frame
	var field = screen.get_node("%Field")
	var batter: DirectBatter = field.batter()
	check(batter != null and field.pitcher() != null and field.pitcher().is_visible_in_tree()
		and field.find_children("*", "SubViewport", true, false).is_empty(),
		"the 2.5D batter and pitcher draw; no 3D pass is left")
	# The zone and ball layer draws above the character and its effects, so nothing of the batter hides the ball.
	check(field._front.get_index() > field._world.get_index(), "the ball layer must draw above the batter layer")
	var skin := expected_skin if not expected_skin.is_empty() else "encore"
	check(batter.skin_id == skin, "batter skin %s, expected %s (player id from the card)" % [batter.skin_id, skin])
	var game = screen._game
	var pitch: Dictionary = game.pitch.duplicate(true)
	var contact := float(game.preparation()) + float(pitch["flight"])
	var frame := ceili(contact * 60)
	var open := 0
	var costs := PackedInt64Array()
	var stamp := 0
	for index in frame + 90:
		now = start + roundi(index * 1000000.0 / 60.0)
		if index == frame:
			now = start + roundi(contact * 1000000.0)
			stamp = int(game._rng.state)
			screen.get_node("%Swing").pressed.emit()
		open += int(not screen.get_node("%Swing").disabled)
		var begin := Time.get_ticks_usec()
		screen._process(0.0)
		costs.append(Time.get_ticks_usec() - begin)
		if index < frame:
			# Before the swing input: no trail, flash or effect may cover the pitch.
			check(batter._trail.is_empty() and float(batter._state.get("playback", -1.0)) < 0.0, "effects before the swing input")
		if index == frame and game.last.get("kind") in ["ball_in_play", "foul"]:
			var ball: Vector2 = field.contact_position(game.last) * field.size
			var tip: Vector2 = batter.get_global_transform() * batter.points()["sweet"] - field.get_global_transform().origin
			check(tip.distance_to(ball) < 2.0, "bat sweet spot %.1f px from the ball at contact" % tip.distance_to(ball))
	costs.sort()
	var result := {"verdict": game.last.duplicate(), "pitch": pitch, "rng": stamp, "open": open,
		"median": costs[costs.size() / 2], "p95": costs[floori(.95 * (costs.size() - 1))]}
	play.queue_free()
	await process_frame
	return result
