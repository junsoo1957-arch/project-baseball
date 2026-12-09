extends SceneTree
## A real manual plate appearance with a charged test fixture and a controllable input clock.
## Set PB_MOTION_CAPTURE to an existing directory to capture the same input at 60 Hz.
const Play := preload("res://scenes/match/play_match_screen.tscn")
const Catalog := preload("res://scripts/infrastructure/player_catalog.gd")
const Loader := preload("res://scripts/infrastructure/test_club_loader.gd")
const Card := preload("res://scripts/domain/player_card.gd")
var now := 0
var failures := 0


func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		printerr(message)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	TranslationServer.set_locale("ko")
	var capture := OS.get_environment("PB_MOTION_CAPTURE")
	var catalog := Catalog.new()
	var valid := catalog.load_files() and catalog.enable_signatures()
	var home = Loader.load_club(catalog)
	var away = Loader.load_club(catalog)
	away.club_id = "away"
	var player := catalog.find_player("signature-crimson-blade")
	var card := Card.new("live-sig", player["player_id"])
	if not valid or not home.register_card(card, player) or not home.assign_starter("1B", card.card_instance_id).is_empty():
		quit(1)
		return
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
	if not found or not play._game.debug_fill_signature(card.card_instance_id):
		printerr("Live batter fixture unavailable")
		quit(1)
		return
	play._on_timeout()
	var screen: Control = play._batting_screen
	if not is_instance_valid(screen):
		printerr("Charged hitter must enter the direct screen automatically")
		quit(1)
		return
	var start := int(screen._pitch_start)
	now = start
	screen.clock = func() -> int: return now
	screen.set_process(false)
	await process_frame
	await process_frame
	var game = screen._game
	check(screen.get_node("%Charge").value == 100, "ready gauge")
	check(play._game.arm_direct_signature({}).is_empty(), "reject stale ticket")
	var pitch: Dictionary = game.pitch.duplicate(true)
	var stamp := int(game._rng.state)
	var contact := float(game.preparation()) + float(pitch["flight"])
	var frame := ceili(contact * 60)
	var target = screen.get_node("%Field")
	var costs := PackedInt64Array()
	for index in frame + 64:
		now = start + roundi(index * 1000000.0 / 60.0)
		if index == 14:
			screen.get_node("%AbilityAction").pressed.emit()
			screen.get_node("%AbilityAction").pressed.emit()
			check(game._batter["power"] == 93, "skill applied to current batter")
			check(game.pitch == pitch and game._rng.state == stamp, "activation must preserve pitch and RNG")
			check(play._game.signature_charge(card.card_instance_id) == 100, "reserve until result")
		if index == frame:
			now = start + roundi(contact * 1000000.0)
			screen.get_node("%Swing").pressed.emit()
		var begin := Time.get_ticks_usec()
		screen._process(0.0)
		costs.append(Time.get_ticks_usec() - begin)
		if index == frame and game.last.get("kind") in ["ball_in_play", "foul"]:
			# PB-INTEGRATION-007: the 2.5D batter's sweet spot is on the contact pixel at the input frame.
			var batter = target.batter()
			var barrel: Vector2 = batter.get_global_transform() * batter.points()["sweet"] - target.get_global_transform().origin
			check(barrel.distance_to(target.contact_position(game.last) * target.size) < .5, "live contact pixel")
		if not capture.is_empty():
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			check(img.save_jpg(capture.path_join("%03d.jpg" % index), .80) == OK, "capture")
			if index == frame:
				check(img.save_png(capture.path_join("contact.png")) == OK, "impact still")
			if index == 8:
				check(img.save_png(capture.path_join("charge.png")) == OK, "ready ability still")
			if index == 36:
				check(img.save_png(capture.path_join("windup.png")) == OK, "windup still")
	check(not game.last.is_empty(), "received a gameplay verdict")
	if game.phase == game.Phase.COMPLETE:
		check(play._game.signature_charge(card.card_instance_id) < 100, "consumed on accepted result")
		check(play._game.arm_direct_signature(screen._ticket).is_empty(), "closed ticket")
	costs.sort()
	print("Screen update CPU (us), samples=", costs.size(), " median=", costs[costs.size()/2],
		" p95=", costs[floori(.95*(costs.size()-1))], " field=", target.size)
	print("Live motion failures: ", failures, "  verdict=", game.last, "  input_frame=", frame)
	play.queue_free()
	await process_frame
	quit(int(failures > 0))
