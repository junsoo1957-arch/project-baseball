extends SceneTree
## PB-CHAR-ASSET-001: Encore's official art (assets/characters/rig/encore, cut by tools/build_encore_skin.py) is
## complete for every role she plays, never borrows temporary parts, keeps her look (no headwear, painted near arm
## in profile) and moves on the shared skeleton. Display only: no engine, stats, probability, reward or save code.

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
	_test_fallback_rule()
	Skins.reset()
	if _failures == 0:
		print("PB-CHAR-ASSET-001 Encore skin: complete parts, no temporary fallback, masks, pivots and rig motion passed.")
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
	for name in ["back_deco", "front_deco", "glove"]:
		_check(front["regions"].has(name), "Front fielder lacks %s" % name)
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


## On the shared skeleton: the batter swings the cello, the runner's painted near arm hides the rig arm, a
## fielder shows expressions, and the figure stands about as tall as the default players.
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
	var runner := Rig.new()
	root.add_child(runner)
	runner.setup("runner", "encore")
	runner.pose("side/run", 0.1)
	_check(not runner.sprite("arm_upper_r").visible and not runner.sprite("arm_lower_r").visible,
		"Runner's rig near arm must hide behind the painted arm")
	_check(runner.sprite("arm_upper_l").visible, "Runner's far arm should still swing")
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
