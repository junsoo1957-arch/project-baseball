extends SceneTree
## PB-ART-004-R1: 2D bone rig, skins and asset swap, kit recolour, stadium venues, sound events and the
## broadcast stage cast. Display only: no engine, save or reward code is touched.

const Library := preload("res://scripts/ui/characters/rig_library.gd")
const Skins := preload("res://scripts/ui/characters/character_skins.gd")
const Rig := preload("res://scripts/ui/characters/ball_player_rig.gd")
const Venue := preload("res://scripts/ui/match/stadium_venue.gd")
const SoundEvents := preload("res://scripts/ui/sound_events.gd")
const Broadcast := preload("res://scripts/ui/match/broadcast_field.gd")
const Catcher := preload("res://scripts/ui/match/catcher_foreground.gd")
const EMPTY := ["", "", ""]
const ROLES := ["batter", "pitcher", "catcher", "fielder", "runner", "umpire"]

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_data()
	_test_ik()
	_test_art()
	_test_swap()
	_test_rigs()
	_test_motion()
	_test_venue()
	_test_sound()
	await _test_stage()
	await _test_catcher()
	_test_cost()
	if _failures == 0:
		print("PB-ART-004-R1 rig spec, IK clips, temporary art, asset swap, kit recolour, venues, sound events, stage cast and frame cost passed.")
	quit(1 if _failures else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


func _test_data() -> void:
	var errors := Library.validate(Library.spec(), Library.clips())
	_check(errors.is_empty(), "Rig spec or clips invalid: %s" % [errors])
	_check(Skins.validate(Skins.manifest()).is_empty(), "Skin manifest invalid: %s" % [Skins.validate(Skins.manifest())])
	_check(Venue.validate(Venue.data()).is_empty(), "Venues invalid: %s" % [Venue.validate(Venue.data())])
	_check(SoundEvents.validate(SoundEvents.data()).is_empty(), "Sound events invalid: %s" % [SoundEvents.validate(SoundEvents.data())])
	# The validators reject broken data.
	var clips: Dictionary = Library.clips().duplicate(true)
	clips["clips"]["front/pitch"]["keys"][1]["t"] = 0.0
	clips["clips"]["front/pitch"]["keys"][2]["elbow"] = [0, 0]
	clips["clips"]["front/pitch"]["events"]["release"] = 9.0
	clips["clips"]["sideways/run"] = {"length": 1.0, "keys": [{"t": 0.0}, {"t": 1.0}]}
	var broken := Library.validate(Library.spec(), clips)
	for fragment in ["time order", "elbow", "outside the clip", "view/motion"]:
		_check(Array(broken).any(func(error: String) -> bool: return error.contains(fragment)), "Clip check missed: " + fragment)
	var spec: Dictionary = Library.spec().duplicate(true)
	spec["views"]["front"]["bend"]["arm_r"] = 0
	spec["roles"]["batter"]["headwear"] = "crown"
	spec["parts"]["bat"]["bone"] = "tail"
	broken = Library.validate(spec, Library.clips())
	_check(broken.size() >= 3, "Spec check missed broken bends, headwear or bones: %s" % [broken])
	var skins: Dictionary = Skins.manifest().duplicate(true)
	skins["players"]["player-1"] = "missing-skin"
	skins["skins"]["temp_sd"]["scale"] = 0.0
	_check(Skins.validate(skins).size() == 2, "Skin check missed an unknown skin or bad scale")
	var venues: Dictionary = Venue.data().duplicate(true)
	venues["venues"]["dome_wide"]["fielders"].erase("SS")
	venues["venues"]["dome_wide"]["umpire"] = [0.5, 1.4]
	_check(Venue.validate(venues).size() == 2, "Venue check missed a missing fielder or off-image anchor")


## Every authored hand and foot target that is within reach is met by the solved bones.
func _test_ik() -> void:
	var worst := 0.0
	for name in Library.clips()["clips"]:
		var view: String = name.get_slice("/", 0)
		for state in Library.key_states(name):
			var solved := Library.solve(view, state)
			for limb in Library.LIMBS:
				var target := Vector2(state[Library.LIMBS[limb][2]][0], state[Library.LIMBS[limb][2]][1])
				var offsets := Library.rest(view)
				var chain: Array = Library.LIMBS[limb]
				var reach: float = offsets[chain[1]].length() + offsets[chain[2]].length()
				var root := Library.reach(view, solved, limb)
				var error := root.distance_to(target)
				var base: Vector2 = solved["position"]["pelvis"] + (offsets["spine"] + offsets[chain[0]].rotated(solved["rotation"]["spine"]) \
					if limb.begins_with("arm") else offsets[chain[0]])
				if base.distance_to(target) <= reach - 0.5:
					worst = maxf(worst, error)
	_check(worst < 0.5, "IK misses a reachable target by %.2f px" % worst)
	var angles := Library.two_bone(Vector2.ZERO, Vector2(0, 200), 60, 54, 1.0)
	_check(absf(angles.x) < 0.1 and absf(angles.y) < 0.1, "Out-of-reach target does not straighten the limb down")
	var bent := Library.two_bone(Vector2.ZERO, Vector2(0, 80), 60, 54, 1.0)
	var flipped := Library.two_bone(Vector2.ZERO, Vector2(0, 80), 60, 54, -1.0)
	_check(bent.x < 0.0 and flipped.x > 0.0, "Bend sign does not choose the joint side")


func _test_art() -> void:
	var scale := float(Skins.manifest()["skins"]["temp_sd"]["scale"])
	for view in Library.spec()["views"]:
		var sheet := Skins.sheet("temp_sd", view)
		_check(sheet["missing"].is_empty(), "%s is missing parts %s" % [view, sheet["missing"]])
		_check(sheet["regions"].size() == Skins.needed("temp_sd", view).size(), "%s atlas lost parts" % view)
		for name in Library.required_names():
			_check(sheet["regions"].has(name), "%s atlas has no %s" % [view, name])
		var rects: Array = sheet["regions"].values()
		for index in rects.size():
			var rect: Rect2 = rects[index]
			_check(Rect2(Vector2.ZERO, sheet["size"]).encloses(rect), "%s part outside its atlas" % view)
			for other in range(index + 1, rects.size()):
				_check(not rect.intersects(rects[other]), "%s atlas parts overlap" % view)
		_check(sheet["size"].x <= 1024 and sheet["size"].y <= 1024, "%s atlas larger than 1024" % view)
		for name in Library.required_names():
			var path := "res://assets/characters/rig/temp_sd/%s/%s.png" % [view, name]
			if not ResourceLoader.exists(path):
				_check(name.contains("_l"), "%s/%s has no file and no mirror" % [view, name])
				continue
			var canvas: Array = Library.template(view, Library.art_names()[name])["canvas"]
			var size := Vector2((load(path) as Texture2D).get_size())
			_check(size.distance_to(Vector2(canvas[0], canvas[1]) * scale) <= 1.5, "%s/%s is %s, not on its template" % [view, name, size])
		var mirrored: String = sheet["sources"].get("arm_upper_l", "")
		_check(mirrored.ends_with("(mirrored)") == (view != "side"), "%s left arm mirroring is wrong: %s" % [view, mirrored])


## A partial skin replaces only its own parts; everything else comes from the default skin.
func _test_swap() -> void:
	var folder := "user://test-rig-skin-" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(folder.path_join("front"))
	var head := Image.create_empty(280, 280, false, Image.FORMAT_RGBA8)
	head.fill(Color(0.2, 0.6, 0.9, 1.0))
	head.save_png(folder.path_join("front/head.png"))
	Skins.reset()
	Skins.register({"skins": {"test_swap": {"root": folder, "scale": 1.0, "final": false}}, "players": {"player-swap": "test_swap"}})
	_check(Skins.skin_for("player-swap") == "test_swap" and Skins.skin_for("someone-else") == "temp_sd", "Player skin lookup failed")
	var sheet := Skins.sheet("test_swap", "front", "close")
	_check(sheet["sources"]["head"].begins_with(folder.trim_prefix("res://")), "Swapped head not used: " + sheet["sources"]["head"])
	_check(sheet["sources"]["torso"].contains("temp_sd/front/torso.png"), "Missing part did not fall back to the default skin")
	var torso: Vector2 = sheet["regions"]["torso"].size
	# PB-CHAR-002: inherited parts keep their own resolution (no upscaling); the rig scales each sprite.
	_check(sheet["regions"]["head"].size == Vector2(280, 280) and torso.x > 60 and torso.x <= 80 and torso.y <= 70,
		"Fallback parts were resampled instead of kept at their own resolution: %s" % torso)
	_check(is_equal_approx(sheet["scales"]["head"], 1.0) and is_equal_approx(sheet["scales"]["torso"], 0.5),
		"Per-part scales wrong: %s" % sheet["scales"])
	_check(Skins.sheet("test_swap", "front")["regions"]["head"].size == Vector2(140, 140), "Stage tier is not at the stage scale")
	_check(sheet["pivots"]["head"] == Vector2(140, 262), "Pivot does not follow the template at scale 1.0")
	var rig := Rig.new()
	root.add_child(rig)
	rig.setup("fielder", "test_swap", {}, "close")
	_check(rig.skin_id == "test_swap" and rig.sprite("head").region_rect.size == Vector2(280, 280), "Rig did not take the swapped skin")
	rig.free()
	Skins.reset()
	DirAccess.remove_absolute(folder.path_join("front/head.png"))
	DirAccess.remove_absolute(folder.path_join("front"))
	DirAccess.remove_absolute(folder)


func _test_rigs() -> void:
	var expected := {"batter": ["bat"], "pitcher": ["glove"], "catcher": ["glove"], "fielder": ["glove"], "runner": [], "umpire": []}
	for role in ROLES:
		var rig := Rig.new()
		root.add_child(rig)
		rig.setup(role, "", {"main": Color.RED, "accent": Color.YELLOW, "pants": Color.WHITE})
		var info: Dictionary = Library.spec()["roles"][role]
		_check(rig.view == info["view"] and rig.get_node("Skeleton") is Skeleton2D, role + " has no skeleton")
		_check(rig.get_node("Skeleton").find_children("*", "Bone2D", true, false).size() == Library.bone_names().size(),
			role + " bone count wrong")
		_check(rig.art_name("headwear") == info["headwear"], role + " wears the wrong headwear")
		for prop in ["bat", "glove"]:
			_check(rig.sprite(prop).visible == (prop in expected[role]), "%s %s visibility wrong" % [role, prop])
		for slot in info.get("variants", {}):
			_check(rig.art_name(slot) == info["variants"][slot], "%s variant %s not used" % [role, slot])
		var material: ShaderMaterial = rig.sprite("torso").material
		_check(material.get_shader_parameter("main_color") == Color.RED, role + " kit not applied")
		_check(rig.sprite("head").material == material, role + " parts do not share one material")
		_check(rig.sprite("head").texture == rig.sprite("torso").texture, role + " parts do not share one atlas")
		rig.set_kit({"main": Color.BLUE})
		_check(material.get_shader_parameter("main_color") == Color.BLUE, role + " kit did not change")
		rig.free()


## Clips drive the bones immediately and their key moments land where the stage expects them.
func _test_motion() -> void:
	var pitcher := Rig.new()
	root.add_child(pitcher)
	pitcher.setup("pitcher")
	pitcher.place(Vector2.ZERO, 500.0)
	pitcher.pose("set", 0.0)
	var resting: Vector2 = pitcher.bone_point("hand_r")
	pitcher.pose("pitch", Library.event_time("front/pitch", "release") - 0.12)
	var cocked: Vector2 = pitcher.bone_point("hand_r")
	pitcher.pose("pitch", Library.event_time("front/pitch", "release"))
	var release: Vector2 = pitcher.bone_point("hand_r")
	_check(cocked.y < resting.y - 100.0 and release.y < resting.y - 60.0, "Pitching hand does not rise over the shoulder")
	_check(release.x > cocked.x + 40.0, "Pitching arm does not come forward to release")
	_check(pitcher.clip == "front/pitch" and is_equal_approx(pitcher.clip_time, 1.0), "pose() did not report its clip and time")
	pitcher.pose("pitch", 99.0)
	_check(is_equal_approx(pitcher.clip_time, Library.clip_length("front/pitch")), "One-shot clip does not hold its last frame")
	pitcher.pose("set", 5.0)
	_check(is_equal_approx(pitcher.clip_time, 1.0), "Looping clip does not wrap")
	pitcher.free()
	var batter := Rig.new()
	root.add_child(batter)
	batter.setup("batter")
	batter.place(Vector2.ZERO, 500.0)
	batter.pose("swing", Library.event_time("back/swing", "contact"))
	var grip: Vector2 = batter.bone_point("hand_r")
	var tip: Vector2 = batter.bat_tip()
	_check(tip.x - grip.x > 150.0 and absf(tip.y - grip.y) < 40.0, "Bat is not level toward the plate at contact: %s %s" % [grip, tip])
	batter.pose("swing", 0.0)
	_check(batter.bat_tip().y < batter.bone_point("hand_r").y - 120.0, "Bat is not raised in the stance")
	batter.place(Vector2(100, 0), 250.0, -1.0)
	_check(batter.scale.x < 0.0 and is_equal_approx(batter.scale.y, 0.5), "place() does not size and flip the character")
	batter.free()
	var runner := Rig.new()
	root.add_child(runner)
	runner.setup("runner")
	var strides := []
	for step in 4:
		runner.pose("run", step * 0.11)
		strides.append(runner.bone_point("foot_r").x)
	_check(absf(strides[0] - strides[2]) > 80.0, "Run cycle has no stride")
	_check(runner.sprite("arm_upper_l").self_modulate != Color.WHITE, "Far arm in profile is not shaded")
	runner.free()


func _test_venue() -> void:
	var info := Venue.venue()
	for size in [Vector2(696, 820), Vector2(340, 300), Vector2(1044, 820), Vector2(696, 1380)]:
		var rect := Venue.image_rect(info, size)
		var visible: Vector2 = info["visible"]
		var shown := Rect2(Vector2.ZERO, size).intersection(rect)
		_check(shown.size.x >= rect.size.x * visible.x - 1.0 and shown.size.y >= rect.size.y * visible.y - 1.0,
			"Venue loses its visible share at %s" % size)
		for anchor in info["fielders"].values() + [info["batter_box"], info["umpire"]]:
			var point: Vector2 = rect.position + anchor * rect.size
			_check(Rect2(Vector2(-1, -1), size + Vector2(2, 2)).has_point(point), "Anchor %s off stage at %s" % [anchor, size])
	_check(Venue.depth_scale(info, 0.5) < Venue.depth_scale(info, 0.8) and is_equal_approx(Venue.depth_scale(info, 0.99), 1.0),
		"Far figures are not smaller")
	_check(Venue.venue("no-such-venue")["id"] == Venue.data()["broadcast"], "Unknown venue did not fall back to the broadcast one")


func _test_sound() -> void:
	_check(SoundEvents.resolve("no-such-event").is_empty(), "Unknown sound event resolved")
	var contact := SoundEvents.resolve("bat_contact")
	_check(contact["path"].is_empty() and contact["fallback"].is_empty() and contact["channel"] == "sfx", "bat_contact should be silent until a file is added")
	_check(SoundEvents.resolve("home_run")["fallback"] == "home_run", "Synth fallback lost")
	_check(SoundEvents.resolve("bgm_match")["loop"], "BGM is not a loop channel")
	var events: Dictionary = SoundEvents.data()["events"]
	events["bat_contact"]["files"] = ["res://assets/audio/bat_contact.wav", "res://assets/audio/missing.ogg"]
	var resolved := SoundEvents.resolve("bat_contact", 3)
	_check(resolved["path"] == "res://assets/audio/bat_contact.wav", "Existing file not chosen or missing file not skipped")
	_check(SoundEvents.stream(resolved["path"]) is AudioStream, "Sound file did not load")
	events["bat_contact"]["mute"] = true
	_check(SoundEvents.resolve("bat_contact").is_empty(), "Muted event still resolves")
	events["bat_contact"]["files"] = []
	events["bat_contact"].erase("mute")
	var bad := {"schema_version": 1, "channels": {"sfx": {}}, "events": {"x": {"channel": "radio", "files": ["C:/a.wav"]}}}
	_check(SoundEvents.validate(bad).size() == 2, "Sound check missed a bad channel or path")


## The stage builds one rig per actor, replays a home run with sound moments in order and keeps anchors.
func _test_stage() -> void:
	var field: Control = Broadcast.new()
	field.stadium_view = true
	field.immersive = true
	root.add_child(field)
	field.size = Vector2(696, 820)
	await process_frame
	var cast: Node2D = field.get_node("Cast")
	_check(cast.y_sort_enabled and cast.get_child_count() == 15, "Stage cast is not 15 y-sorted rigs")
	var sounds: Array[String] = []
	field.sound_event.connect(func(name: String) -> void: sounds.append(name))
	field.show_snapshot("m", 0, PackedStringArray(["r1", "", ""]), {"r1": "4"})
	var event := {"outcome": "home_run", "half": 0, "batter_id": "b9", "bases_before": PackedStringArray(["r1", "", ""]),
		"bases_after": PackedStringArray(EMPTY), "scorers": PackedStringArray(["r1", "b9"])}
	field.show_snapshot("m", 1, PackedStringArray(EMPTY), {"b9": "5"}, event, 2.0)
	_check(field.is_replaying(), "Home run did not replay")
	var pitcher: Node2D = field._actors["P"]
	var batter: Node2D = field._actors["batter"]
	var poses := {}
	var left_plate := false
	for frame in 70:
		field._process(1.0 / 30.0)
		poses[pitcher.clip] = true
		poses[batter.clip] = true
		left_plate = left_plate or (field.is_replaying() and not batter.visible)
	_check(poses.has("front/pitch") and poses.has("back/swing"), "Pitcher and batter did not pitch and swing: %s" % [poses.keys()])
	_check(left_plate, "Batter never left the plate during the home run")
	var order := ["pitch_release", "bat_contact", "crowd_roar", "home_run_fanfare", "run_scored"]
	var positions := order.map(func(name: String) -> int: return sounds.find(name))
	_check(not positions.has(-1) and positions[0] < positions[1] and positions[1] < positions[2] and positions[1] < positions[3],
		"Sound moments wrong: %s" % [sounds])
	_check(sounds.count("run_scored") == 2, "Each scoring runner should raise run_scored once: %s" % [sounds])
	_check(field._actors["batter"].kit()["main"] == field._offense_kit()["main"] and pitcher.kit()["main"] == field._defense_kit()["main"],
		"Offense and defense kits are not on the right side")
	field._process(1.0)
	_check(not field.is_replaying() and batter.visible and batter.clip == "back/stance", "Stage did not return to the next batter")
	field.free()


func _test_catcher() -> void:
	var catcher: Control = Catcher.new()
	root.add_child(catcher)
	catcher.size = Vector2(720, 900)
	catcher.kit = {"main": Color.RED, "accent": Color.YELLOW, "pants": Color.WHITE}
	await process_frame
	var rig: Node2D = catcher.get_child(0)
	_check(rig.visible and rig.role == "catcher" and rig.position.y > catcher.size.y, "Direct catcher is not anchored below the frame")
	catcher.receive(0.0)
	catcher._process(0.0)
	_check(rig.clip == "back/catch", "Direct catcher did not reach for the pitch")
	catcher.receive(-1.0)
	catcher._process(0.0)
	_check(rig.clip == "back/crouch", "Direct catcher did not return to the crouch")
	catcher.free()


## CPU time to pose and place the whole cast for one frame, headless.
func _test_cost() -> void:
	var field: Control = Broadcast.new()
	field.stadium_view = true
	field.immersive = true
	root.add_child(field)
	field.size = Vector2(696, 820)
	field.show_snapshot("c", 0, PackedStringArray(["a", "b", ""]), {})
	var event := {"outcome": "double", "half": 0, "batter_id": "z", "bases_before": PackedStringArray(["a", "b", ""]),
		"bases_after": PackedStringArray(["", "z", "a"]), "scorers": PackedStringArray(["b"])}
	field.show_snapshot("c", 1, PackedStringArray(["", "z", "a"]), {}, event, 60.0)
	var start := Time.get_ticks_usec()
	var frames := 240
	for frame in frames:
		field._process(1.0 / 60.0)
	var per_frame := float(Time.get_ticks_usec() - start) / frames / 1000.0
	print("Stage cast update: %.3f ms per frame (15 rigs, headless)" % per_frame)
	_check(per_frame < 4.0, "Stage cast update too slow: %.3f ms" % per_frame)
	field.free()
