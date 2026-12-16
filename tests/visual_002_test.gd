extends SceneTree
## PB-VISUAL-002: the common player (prerendered frames) and the dusk ballpark in the real batting field and the
## broadcast stage. Data and frame sets are complete, generic players use the common player and signature players
## keep their own art, the same player always gets the same look, the park frames every screen size with the zone,
## plate, pitcher and batter on screen, and the broadcast figures keep the rig API the stage relies on.

const Field = preload("res://scripts/ui/batting_field.gd")
const Stadium = preload("res://scripts/ui/stadium_art.gd")
const Frames = preload("res://scripts/ui/characters/v2/v2_frames.gd")
const Figure = preload("res://scripts/ui/characters/v2/sprite_figure.gd")
const Library = preload("res://scripts/ui/characters/rig_library.gd")
const Skins = preload("res://scripts/ui/characters/character_skins.gd")
const Venue = preload("res://scripts/ui/match/stadium_venue.gd")
const Practice = preload("res://scripts/domain/batting_practice.gd")
const KIT = {"main": Color("#7a1f2b"), "accent": Color("#e4b85c")}
const SIZES := {"phone-360x800": Vector2(360, 800), "phone-720x1280": Vector2(720, 1280),
	"fold-cover-360x922": Vector2(360, 922), "fold-open-600x720": Vector2(600, 720), "split-412x450": Vector2(412, 450),
	"landscape-1280x720": Vector2(1280, 720)}
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: " + message)
		_failures += 1


func _run() -> void:
	_check_data()
	_check_framing()
	_check_field()
	_check_figures()
	print("PB-VISUAL-002 failures=%d" % _failures)
	quit(int(_failures > 0))


func _check_data() -> void:
	_check(Frames.enabled(), "common player enabled")
	for set_name in Frames.data()["sets"]:
		var frame_set = Frames.named(set_name)
		_check(frame_set != null, set_name + " frame set loads")
		if frame_set == null:
			continue
		_check(frame_set.texture.get_width() <= 4096 and frame_set.texture.get_height() <= 4096,
			set_name + " atlas fits a 4096 texture")
		_check(is_equal_approx(frame_set.mask.get_width(), roundf(frame_set.texture.get_width() * 0.5)),
			set_name + " mask atlas is half size")
		for clip in frame_set.clips:
			if clip.is_empty():
				continue
			_check(absf(frame_set.length(clip) - Library.clip_length(clip)) < 0.001,
				"%s %s has the rig clip's length" % [set_name, clip])
	var batter = Frames.named("batter")
	_check(batter.frames[0]["t"] == 0.0 and float(batter.frames[-1]["t"]) >= 2.49, "swing frames cover the clip")
	for key in ["sweet", "tip", "hand_l", "hand_r", "feet", "head"]:
		_check(batter.anchor(0, key).is_finite(), "batter frames carry " + key)
	var events: Dictionary = Frames.data()["pitcher"]["events"]
	var pitcher = Frames.named("pitcher")
	_check(float(pitcher.frames[-1]["t"]) >= float(events["set_return"]) - 0.1, "pitch frames cover the delivery")
	_check(float(events["windup"]) < float(events["hand_break"]) and float(events["hand_break"]) < float(events["release"])
		and float(events["release"]) < float(events["set_return"]), "pitch events in order")
	# The same player looks the same everywhere; different players differ somewhere in the pool.
	_check(Frames.look("test-rook") == Frames.look("test-rook"), "a player's look is stable")
	var looks := {}
	for index in 40:
		looks[str(Frames.look("player-%d" % index))] = true
	_check(looks.size() > 6, "players get varied looks (%d)" % looks.size())
	# Signature players keep their own art, generic ones use the common player.
	_check(Frames.batter_eligible("") and Frames.batter_eligible("test-rook"), "generic batters use the common player")
	_check(not Frames.batter_eligible("signature-crimson-blade"), "Encore keeps her own batter art")
	_check(Frames.pitcher_eligible("test-rook"), "generic pitchers use the common player")
	_check(not Frames.pitcher_eligible("signature-frost-ace"), "signature pitchers keep their own motion")
	_check(Venue.validate(Venue.data()).is_empty(), "stadium venues valid: %s" % [Venue.validate(Venue.data())])
	_check(Venue.data()["broadcast"] == "dusk_v2", "the broadcast plays in the dusk ballpark")
	for key in ["rubber", "plate"]:
		var share := Stadium.park_anchor(key)
		var table: Vector2 = (Stadium.MOUNDS if key == "rubber" else Stadium.PLATES)[Stadium.V2]
		_check(share.distance_to(table) < 0.002, "stadium art %s share matches the park (%s vs %s)" % [key, share, table])
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
	var zone: Array = config.get("test_defaults", config).get("zone_half", [])
	_check(zone == Stadium.park()["zone_half_units"], "park zone units are the batting zone (%s)" % [zone])


## Every screen size: the park fills the screen (sky fill above a narrow one), the zone, plate, rubber and the
## batter's head are on screen and the park keeps its aspect.
func _check_framing() -> void:
	for label in SIZES:
		var area: Vector2 = SIZES[label]
		var rect := Stadium.cover_v2(area)
		_check(rect.position.x <= 0.01 and rect.end.x >= area.x - 0.01 and absf(rect.end.y - area.y) < 0.01,
			label + " park covers the width and sits on the bottom")
		_check(rect.position.y <= 0.01 or area.x / rect.size.x >= float(Stadium.park()["min_visible_x"]) - 0.001,
			label + " only a narrow screen leaves sky to fill")
		# The game is portrait-locked (project.godot orientation 1): a landscape window still shows the zone, plate and
		# rubber, but the width-filling park may crop the top of the batter's helmet.
		var keys := ["zone_top_left", "zone_bottom_right", "plate", "rubber"]
		if area.y >= area.x * 0.9:
			keys.append("batter_head")
		for key in keys:
			var at := Stadium.point(rect, Stadium.park_anchor(key))
			_check(Rect2(Vector2.ZERO, area).grow(1.0).has_point(at), "%s %s on screen (%s)" % [label, key, at])


func _check_field() -> void:
	for label in ["phone-720x1280", "fold-cover-360x922", "fold-open-600x720"]:
		var field := Field.new()
		field.live_framing = true
		field.size = SIZES[label]
		root.add_child(field)
		field.set_venue(Stadium.V2, 1.0)
		field.dress(KIT, KIT)
		field.set_pitcher("test-rook", KIT)
		field.set_batter("test-rook", KIT)
		_check(field.batter() is Field.V2Batter and field.pitcher() is Field.V2Pitcher,
			label + " generic players are the common player")
		_check(field._catcher.modulate.a == 0.0, label + " no catcher figure in the batter's view")
		var art := field._art()
		var crossing := field._crossing()
		_check(crossing.distance_to(Stadium.point(art, Stadium.park_anchor("zone_centre"))) < 0.01,
			label + " the zone is the rendered plate's zone")
		var half: Vector2 = field._zone_unit() * Vector2(Stadium.park()["zone_half_units"][0], Stadium.park()["zone_half_units"][1])
		var corner := Stadium.point(art, Stadium.park_anchor("zone_top_left"))
		_check((crossing - half).distance_to(corner) < 1.0, label + " drawn zone corner on the rendered one")
		var batter: Field.V2Batter = field.batter()
		var pitcher: Field.V2Pitcher = field.pitcher()
		# On the park the frames stay where they were rendered: the pitcher on the rubber, the batter in the box.
		_check(pitcher.plate_scale > 0.0 and batter.plate_scale > 0.0, label + " frames at the park's scale")
		var feet: Vector2 = pitcher._origin + pitcher.frames.anchor(0, "feet") * pitcher._scale
		_check(feet.distance_to(field._mound()) < field.size.y * 0.02, label + " pitcher stands on the rubber")
		batter._show(0.0)
		var box := Stadium.point(art, Stadium.park_anchor("batter_feet"))
		_check(batter.points()["feet"].distance_to(box) < field.size.y * 0.03, label + " batter stands in the drawn box")
		var helmet: Vector2 = batter.points()["head"]
		_check(helmet.x < field._mound().x, label + " the batter's head stays left of the pitcher")
		# The contact frame meets the crossing with its sweet spot.
		batter._show(batter._contact_time())
		_check(batter.points()["sweet"].distance_to(crossing) < 0.5, label + " sweet spot on the crossing at contact")
		_check(Rect2(Vector2.ZERO, field.size).has_point(batter.points()["head"]), label + " batter's head on screen")
		# Signature players swap back to their own rigs, and a generic one swaps in again.
		field.set_batter("signature-crimson-blade", KIT)
		field.set_pitcher("signature-frost-ace", KIT)
		_check(not field.batter() is Field.V2Batter and not field.pitcher() is Field.V2Pitcher,
			label + " signature players keep their rigs")
		field.set_batter("", KIT)
		field.set_pitcher("", KIT)
		_check(field.batter() is Field.V2Batter and field.pitcher() is Field.V2Pitcher, label + " generic again")
		var material: ShaderMaterial = field.batter()._sprite.material
		_check(material.get_shader_parameter("team_color") == KIT["main"], label + " batter in club colours")
		field.free()


func _check_figures() -> void:
	for role in ["fielder", "pitcher", "batter", "catcher", "umpire", "runner"]:
		var figure := Figure.new()
		root.add_child(figure)
		figure.setup(role)
		figure.set_kit(KIT)
		figure.set_player("test-rook")
		figure.place(Vector2(100, 200), 120.0)
		var idle: String = Library.spec()["roles"][role]["idle"]
		figure.pose(idle, 0.3)
		_check(figure.uses_frames(), role + " draws the common player's frames")
		_check(figure.kit()["main"] == KIT["main"], role + " keeps its kit")
		for bone in ["hand_r", "hand_l"]:
			var at: Vector2 = figure.bone_point(bone)
			_check(at.is_finite() and at.distance_to(Vector2(100, 140)) < 120.0, "%s %s near the figure" % [role, bone])
		figure.set_skin("encore")
		if Skins.has_skin("encore"):
			_check(not figure.uses_frames(), role + " signature skin shows its own parts")
		figure.set_skin(Skins.default_skin())
		_check(figure.uses_frames(), role + " back to the common player")
		figure.free()
