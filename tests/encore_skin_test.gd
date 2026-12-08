extends SceneTree
## PB-CHAR-ASSET-001: Encore's official art (assets/characters/rig/encore, cut by tools/build_encore_skin.py) is
## complete for every role she plays, never borrows temporary parts, keeps her look (no headwear) and moves on the
## shared skeleton. R2: her profile body, limbs, boot and four side faces come from the additional parts sheet with
## connected joints, the coat tails and back hair are layers of their own. Display only: no engine, stats,
## probability, reward or save code.

const Library := preload("res://scripts/ui/characters/rig_library.gd")
const Skins := preload("res://scripts/ui/characters/character_skins.gd")
const Rig := preload("res://scripts/ui/characters/ball_player_rig.gd")
const ROOT := "res://assets/characters/rig/encore"
const PLAYER := "signature-crimson-blade"
## Roles Encore takes on the broadcast stage (1B slugger: bats, runs, fields; pitcher art is checked as well).
const ROLES := ["batter", "runner", "fielder", "pitcher"]

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Skins.reset()
	_test_manifest()
	_test_sheets()
	_test_files()
	_test_rig()
	_test_face()
	_test_r2_sources()
	_test_fallback_rule()
	Skins.reset()
	if _failures == 0:
		print("PB-CHAR-ASSET-001 Encore skin: complete parts, no temporary fallback, masks, pivots, one mouth per face, R2 profile parts, joints and rig motion passed.")
	quit(1 if _failures else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


func _test_manifest() -> void:
	var data := Skins.manifest()
	_check(Skins.validate(data).is_empty(), "Manifest invalid: %s" % [Skins.validate(data)])
	_check(Skins.has_skin("encore") and data["skins"]["encore"].get("fallback", true) == false, "Encore must be final art without fallback")
	_check(Array(Skins.chain("encore")) == ["encore"], "Encore chain must not reach the temporary skin: %s" % [Skins.chain("encore")])
	_check(Skins.skin_for(PLAYER) == "encore", "Encore's player id does not map to her skin")
	for role in ROLES:
		_check(Skins.stage_skin(PLAYER, role) == "encore", "Stage %s does not wear Encore's skin" % role)
	# Original player ids only: a card instance id never names a skin.
	_check(Skins.skin_for("card-" + PLAYER) == Skins.default_skin(), "A card id resolved to a player skin")
	var players: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/players/signature_players.json"))
	var found := false
	for player in players.get("players", []) if players is Dictionary else players:
		if player is Dictionary and player.get("player_id", "") == PLAYER:
			found = player.get("position", "") == "1B"
	_check(found, "Encore's player record (1B) not found")


func _test_sheets() -> void:
	for role in ROLES:
		var view: String = Library.spec()["roles"][role]["view"]
		for tier in Skins.TIERS:
			var sheet := Skins.sheet("encore", view, tier, role)
			_check(sheet["missing"].is_empty(), "Encore %s %s sheet misses %s" % [role, tier, sheet["missing"]])
			for name in sheet["sources"]:
				_check(String(sheet["sources"][name]).begins_with(ROOT.trim_prefix("res://")),
					"Encore %s part %s came from %s" % [role, name, sheet["sources"][name]])
			for name in ["cap", "helmet", "catcher_helmet"]:
				_check(not sheet["regions"].has(name), "Encore %s draws headwear %s" % [role, name])
			_check(sheet["show"].get("headwear", PackedStringArray(["x"])).is_empty(), "Headwear must be hidden")
			_check(is_equal_approx(sheet["scale"], 0.5), "Encore sheets are built at 0.5 px per rig px")
	var front := Skins.sheet("encore", "front", "stage", "fielder")
	for expression in Library.expressions():
		_check(front["regions"].has("head_" + expression), "Front expression %s missing" % expression)
	# R2: the coat tails hang behind the legs (tail layer) instead of the squashed front flaps.
	for name in ["back_deco", "tail", "glove"]:
		_check(front["regions"].has(name), "Front fielder lacks %s" % name)
	_check(not front["regions"].has("front_deco"), "Front still draws the old coat flaps over the legs")
	var side := Skins.sheet("encore", "side", "stage", "runner")
	for name in ["head_focus", "head_joy", "head_upset", "front_deco", "arm_lower_r", "arm_lower_l"]:
		_check(side["regions"].has(name), "Side runner lacks %s" % name)
	var back := Skins.sheet("encore", "back", "stage", "batter")
	_check(back["regions"].has("bat") and back["tips"].has("bat"), "Batter lacks the cello bat or its tip")
	var bat_length: float = (back["pivots"]["bat"] - back["tips"]["bat"]).length() / back["scales"]["bat"]
	_check(bat_length > 150.0 and bat_length < 320.0, "Cello bat grip-to-tip length off: %.0f rig px" % bat_length)


## Every part PNG has a pivot in skin.json, and every kit mask matches its colour image.
func _test_files() -> void:
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOT.path_join("skin.json")))
	var masks := 0
	for view in ["front", "back", "side"]:
		var names := []
		for file in ResourceLoader.list_directory(ROOT.path_join(view)):
			if file.ends_with(".png") and not file.ends_with("_mask.png"):
				names.append(file.get_basename())
		_check(names.size() >= 10, "Too few %s parts: %s" % [view, names])
		for name in names:
			_check(settings["pivots"].has(view + "/" + name), "No pivot for %s/%s" % [view, name])
			var image := (load(ROOT.path_join(view).path_join(name + ".png")) as Texture2D).get_image()
			var mask_path := ROOT.path_join(view).path_join(name + "_mask.png")
			if ResourceLoader.exists(mask_path):
				masks += 1
				var mask := (load(mask_path) as Texture2D).get_image()
				_check(mask.get_size() == image.get_size(), "Mask size differs for %s/%s" % [view, name])
				if mask.is_compressed():
					mask.decompress()
				_check(mask.get_used_rect().size.x > 0, "Empty kit mask %s/%s" % [view, name])
	_check(masks >= 18, "Kit masks missing: %d" % masks)


## On the shared skeleton: the batter swings the cello with the hands on the grip, the runner's painted near arm
## swings, a fielder shows expressions, and the figure stands about as tall as the default players.
func _test_rig() -> void:
	var batter := Rig.new()
	root.add_child(batter)
	batter.setup("batter", "encore", {"main": Color("#1f2d5a")})
	batter.pose("back/stance", 0.3)
	var stance := batter.bat_tip()
	batter.pose("back/swing", 0.42)
	_check(stance.distance_to(batter.bat_tip()) > 60.0, "Bat tip did not move through the swing")
	_check(batter.sprite("bat").visible and not batter.sprite("headwear").visible, "Batter bat or headwear visibility wrong")
	_check(batter.sprite("arm_upper_r").visible, "Batter arms must show in back clips")
	# R1: from behind, the hands on the cello grip draw over her long hair (and the head layer).
	for slot in ["arm_lower_r", "arm_lower_l"]:
		_check(batter.sprite(slot).z_index > batter.sprite("head").z_index, "Back %s must draw above the hair" % slot)
	_check(batter.sprite("arm_upper_r").z_index == batter.sprite("head").z_index, "Back upper arms stay under the hair")
	var plain := Rig.new()
	root.add_child(plain)
	plain.setup("batter", Skins.default_skin())
	plain.pose("back/swing", 0.42)
	_check(plain.sprite("arm_lower_r").z_index == 0, "Skins without rig rules must keep the view's drawing order")
	plain.free()
	var runner := Rig.new()
	root.add_child(runner)
	runner.setup("runner", "encore")
	# R2: the profile arm is a sleeve and a forearm with the fist on the full skeleton swing; the sleeve draws over its
	# forearm and the coat's epaulette over the sleeve, so the epaulette stays on the shoulder.
	_check(runner.sprite("arm_upper_r").z_index == 1 and runner.sprite("front_deco").z_index == 2
		and runner.sprite("arm_lower_r").z_index == 0, "Side layers: sleeve over forearm, epaulette over sleeve")
	var turns := []
	for step in 8:
		runner.pose("side/run", Library.clip_length("side/run") * step / 8.0)
		for slot in ["arm_upper_r", "arm_lower_r", "arm_upper_l", "arm_lower_l", "front_deco"]:
			_check(runner.sprite(slot).visible, "Runner's %s hidden at step %d" % [slot, step])
		turns.append(rad_to_deg(runner.sprite("arm_upper_r").transform.get_rotation()
			- runner.sprite("torso").transform.get_rotation()))
		_check_chain(runner, [["arm_upper_r", 60.0], ["arm_lower_r", 54.0]], "near arm", step)
		_check_chain(runner, [["arm_upper_l", 60.0], ["arm_lower_l", 54.0]], "far arm", step)
		_check_chain(runner, [["leg_upper_r", 63.0], ["leg_lower_r", 62.0], ["foot_r", 0.0]], "near leg", step)
		_check_chain(runner, [["leg_upper_l", 63.0], ["leg_lower_l", 62.0], ["foot_l", 0.0]], "far leg", step)
	_check(turns.max() - turns.min() > 60.0, "Runner's near arm does not swing with the skeleton: %s" % [turns])
	for slot in ["arm_upper_r", "arm_lower_r", "arm_upper_l", "arm_lower_l", "leg_upper_r", "foot_r", "torso", "head"]:
		_check(runner.sheet()["sources"][slot].contains("encore/side/"), "Runner's %s is not Encore's side art" % slot)
	runner.set_expression("joy")
	_check(runner.art_name("head") == "head_joy", "Side expression not shown")
	runner.set_expression("")
	var fielder := Rig.new()
	root.add_child(fielder)
	fielder.setup("fielder", "encore")
	for expression in ["focus", "joy", "upset"]:
		fielder.set_expression(expression)
		_check(fielder.art_name("head") == "head_" + expression, "Expression %s not shown" % expression)
	fielder.set_expression("")
	var top := 0.0
	var bottom := 0.0
	for slot in ["head", "foot_r", "foot_l"]:
		var sprite := fielder.sprite(slot)
		var rect: Rect2 = sprite.get_rect()
		var corners := [sprite.transform * rect.position, sprite.transform * rect.end]
		for corner in corners:
			top = minf(top, corner.y)
			bottom = maxf(bottom, corner.y)
	var height := bottom - top
	_check(height > 400.0 and height < 520.0, "Encore height off the shared skeleton: %.0f rig px" % height)
	for rig in [batter, runner, fielder]:
		rig.free()


## R1: one mouth per face. The expression faces come from the bust drawings, whose jaw line used to land inside the
## base head's face and read as a second mouth. Between the mouth and the chin (sheet band mapped to head PNG pixels:
## rect origin 18,383, 0.7 PNG px per sheet px) only skin may remain.
func _test_face() -> void:
	var band := PackedVector2Array()
	for point in [[100, 506], [112, 504], [120, 501], [128, 496], [132, 491], [135, 494], [127, 503], [118, 508], [108, 511],
			[100, 511]]:
		band.append((Vector2(point[0], point[1]) - Vector2(18, 383)) * 0.7)
	for name in ["head", "head_focus", "head_joy", "head_upset"]:
		var image := (load(ROOT.path_join("front").path_join(name + ".png")) as Texture2D).get_image()
		if image.is_compressed():
			image.decompress()
		var inked := 0
		var inside := 0
		for y in image.get_height():
			for x in image.get_width():
				if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), band):
					inside += 1
					var color := image.get_pixel(x, y)
					if color.a > 0.5 and color.get_luminance() < 0.67:
						inked += 1
		_check(inside > 50 and inked == 0, "Front %s has a second line under the mouth: %d dark pixels" % [name, inked])


## R2: no gap along a limb: every point on the bones from the first joint to the last is covered by an opaque pixel
## of one of the limb's parts (shoulder, elbow and hand; hip, knee and ankle). Lengths are rig px along each bone.
func _check_chain(rig: Node2D, chain: Array, label: String, step: int) -> void:
	var sprites := []
	for link in chain:
		sprites.append(rig.sprite(link[0]))
	for index in chain.size():
		var sprite: Sprite2D = sprites[index]
		var length: float = chain[index][1]
		var start := sprite.transform * Vector2.ZERO
		var end := start + sprite.transform.basis_xform(Vector2.DOWN).normalized() * length
		if index + 1 < chain.size():
			end = (sprites[index + 1] as Sprite2D).transform * Vector2.ZERO
		var samples := int(maxf(1.0, length / 3.0))
		for i in samples + 1:
			var point := start.lerp(end, i / float(samples))
			var covered := false
			for other in sprites:
				if (other as Sprite2D).is_pixel_opaque((other as Sprite2D).transform.affine_inverse() * point):
					covered = true
					break
			_check(covered, "Runner's %s has a gap at step %d near %s" % [label, step, point])
			if not covered:
				return


## R2: the additional parts sheet is a real RGBA file; parts are only ever resampled down, and the cut parts have a
## clean matte (transparent border, a thin anti-aliased edge).
func _test_r2_sources() -> void:
	var sheet := Image.load_from_file(ProjectSettings.globalize_path("res://art_source/encore/encore_parts_sheet_r2.png"))
	_check(sheet != null and sheet.get_size() == Vector2i(1536, 1024) and sheet.detect_alpha() != Image.ALPHA_NONE,
		"R2 parts sheet missing or without alpha")
	var recipe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art_source/encore/encore_recipe.json"))
	var from_r2 := 0
	for name in recipe["parts"]:
		if name.begins_with("_") or recipe["parts"][name].has("like"):
			continue
		var spec: Dictionary = recipe["parts"][name]
		var k: Variant = spec["k"]
		var largest: float = maxf(k[0], k[1]) if k is Array else float(k)
		_check(largest * float(recipe["scale"]) <= 1.05, "%s is upscaled (x%.2f)" % [name, largest * float(recipe["scale"])])
		if spec.get("sheet", "") != "encore_parts_sheet_r2.png":
			continue
		from_r2 += 1
		var image := (load(ROOT.path_join(name + ".png")) as Texture2D).get_image()
		if image.is_compressed():
			image.decompress()
		var solid := 0
		var soft := 0
		var border := 0.0
		for y in image.get_height():
			for x in image.get_width():
				var alpha := image.get_pixel(x, y).a
				if alpha > 0.02:
					solid += 1
					if alpha < 0.98:
						soft += 1
				if x == 0 or y == 0 or x == image.get_width() - 1 or y == image.get_height() - 1:
					border = maxf(border, alpha)
		# side/front_deco is the torso's own epaulette pixels drawn again on top: its cut edge lies on the same coat.
		_check(name == "side/front_deco" or border <= 0.05, "%s touches its image border (alpha %.2f)" % [name, border])
		_check(solid > 0 and soft / float(solid) < 0.25, "%s has a wide soft halo: %d of %d pixels" % [name, soft, solid])
	_check(from_r2 >= 14, "Too few parts from the R2 sheet: %d" % from_r2)


## The no-fallback rule leaves a missing part out instead of borrowing the temporary one.
func _test_fallback_rule() -> void:
	Skins.register({"skins": {"partial": {"root": "res://assets/characters/rig/encore", "scale": 0.5, "fallback": false},
		"partial_open": {"root": "res://assets/characters/rig/encore", "scale": 0.5}}})
	_check(Array(Skins.chain("partial")) == ["partial"] and Array(Skins.chain("partial_open")) == ["partial_open", "temp_sd"],
		"Fallback flag ignored")
	var bad := Skins.manifest().duplicate(true)
	bad["skins"]["partial"]["fallback"] = "no"
	_check(not Skins.validate(bad).is_empty(), "A non-boolean fallback must be rejected")
	# Encore has no catcher gear: as a catcher the gear is reported missing rather than drawn in the temporary style.
	var catcher := Skins.sheet("partial", "back", "stage", "catcher")
	_check(not catcher["missing"].is_empty() and not str(catcher["sources"].values()).contains("temp_sd"),
		"Catcher gear borrowed from the temporary skin: %s" % [catcher["sources"]])
