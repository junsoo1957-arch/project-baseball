extends SceneTree
## PB-CHAR-002: per-player skins, held props and decorations, expression heads, stage and close tiers, the sheet
## cache, the broadcast stage roster and compatibility with PB-ART-004-R1 skins. The demo skins in
## tests/fixtures/character_demo (cellist batter, dice pitcher, chef batter, fox prankster) check unusual props.
## Display only: no engine, stats, probability, reward or save code is touched.

const Library := preload("res://scripts/ui/characters/rig_library.gd")
const Skins := preload("res://scripts/ui/characters/character_skins.gd")
const Rig := preload("res://scripts/ui/characters/ball_player_rig.gd")
const Broadcast := preload("res://scripts/ui/match/broadcast_field.gd")
const Catcher := preload("res://scripts/ui/match/catcher_foreground.gd")
const Director := preload("res://scripts/ui/match/match_director.gd")
const DEMO := "res://tests/fixtures/character_demo/skins.json"
const EMPTY := ["", "", ""]


## Stands in for MatchGame in MatchDirector.roster(): card instance ids differ from the players' original ids.
class FakeGame:
	extends RefCounted

	func team_state(side: int) -> Dictionary:
		var prefix := "a" if side == 0 else "h"
		return {"pitcher_id": prefix + "-card-p", "participants": {
			prefix + "-card-p": {"player_id": "test-flint-02", "position": "SP"},
			prefix + "-card-c": {"player_id": "test-moss", "position": "C"},
			prefix + "-card-1": {"player_id": "test-rook", "position": "CF"},
			prefix + "-card-2": {"player_id": "test-dune", "position": "DH"},
			prefix + "-card-3": {"player_id": "test-cinder-01", "position": "SS"},
		}}


var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_compatibility()
	_test_validation()
	_demo()
	_test_demo_sheets()
	_test_tiers()
	_test_rig_swap()
	_test_layers_and_props()
	_test_expressions()
	_test_cache()
	_test_roster()
	await _test_stage()
	await _test_catcher()
	_measure()
	Skins.reset()
	if _failures == 0:
		print("PB-CHAR-002 per-player skins, props, decorations, expressions, tiers, cache, stage roster and R1 compatibility passed.")
	quit(1 if _failures else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


func _demo() -> void:
	Skins.reset()
	Skins.register(JSON.parse_string(FileAccess.get_file_as_string(DEMO)))


## The shipped manifest and an R1-shaped manifest (no stage policy, no base, no players) behave as before.
func _test_compatibility() -> void:
	Skins.reset()
	_check(Skins.validate(Skins.manifest()).is_empty(), "Shipped manifest invalid: %s" % [Skins.validate(Skins.manifest())])
	_check(Skins.skin_for("test-rook", "batter") == "temp_sd" and Skins.stage_skin("test-rook", "batter") == "temp_sd",
		"Without player entries every player must wear the default skin")
	var r1 := {"schema_version": 1, "default_skin": "temp_sd", "skins": {"temp_sd": {
		"root": "res://assets/characters/rig/temp_sd", "scale": 0.5, "final": false}}, "players": {}, "roles": {}}
	_check(Skins.validate(r1).is_empty(), "R1 manifest no longer validates: %s" % [Skins.validate(r1)])
	for role in Library.spec()["roles"]:
		var info: Dictionary = Library.spec()["roles"][role]
		var sheet := Skins.sheet("temp_sd", info["view"], "stage", role)
		_check(sheet["missing"].is_empty(), "%s sheet misses %s" % [role, sheet["missing"]])
		for slot in ["head", "torso", "pelvis", "foot_r"]:
			_check(sheet["regions"].has(info.get("variants", {}).get(slot, slot)), "%s sheet lost %s" % [role, slot])
		_check(sheet["regions"].has(info["headwear"]), "%s sheet lost its headwear" % role)
		for prop in ["bat", "glove"]:
			_check(sheet["regions"].has(prop) == (prop in info["props"]), "%s sheet %s holds %s" % [role,
				"wrongly" if not prop in info["props"] else "no longer", prop])
		for name in ["head_deco", "tail", "back_deco", "front_deco", "prop_r", "prop_l", "ball"]:
			_check(not sheet["regions"].has(name), "Temporary set should not draw %s" % name)
	# The temporary set's close tier holds the same pixels as its stage tier, so both share one sheet.
	_check(Skins.effective_tier("temp_sd", "close") == "stage"
		and Skins.key("temp_sd", "back", "close", "catcher") == Skins.key("temp_sd", "back", "stage", "catcher"),
		"Equal-resolution tiers should share a sheet")
	# Card instance ids are never skin keys.
	Skins.register({"players": {"test-rook": "temp_sd"}})
	_check(Skins.skin_for("a-card-1") == "temp_sd" and not Skins.manifest()["players"].has("a-card-1"), "Card ids leaked into skins")


func _test_validation() -> void:
	Skins.reset()
	var base: Dictionary = Skins.manifest().duplicate(true)
	base["skins"]["fine"] = {"root": "res://x", "scale": 1.0, "base": "temp_sd", "stage": {"root": "user://x", "scale": 0.5}}
	_check(Skins.validate(base).is_empty(), "A valid skin with base and stage folder was rejected: %s" % [Skins.validate(base)])
	var cases := {
		"base chain": func(d: Dictionary) -> void: d["skins"]["a"] = {"root": "res://a", "scale": 1.0, "base": "b"}; \
			d["skins"]["b"] = {"root": "res://b", "scale": 1.0, "base": "a"},
		"unknown skin": func(d: Dictionary) -> void: d["players"]["p"] = "nobody",
		"stage folder scale": func(d: Dictionary) -> void: d["skins"]["fine"]["stage"]["scale"] = 2.0,
		"stage_scale": func(d: Dictionary) -> void: d["skins"]["fine"]["stage_scale"] = 1.5,
		"root must be": func(d: Dictionary) -> void: d["skins"]["fine"]["root"] = "/tmp/art",
		"unknown role": func(d: Dictionary) -> void: d["stage"]["individual"] = ["batter", "mascot"],
		"budget_mb": func(d: Dictionary) -> void: d["stage"]["budget_mb"] = 0,
	}
	for fragment in cases:
		var data: Dictionary = base.duplicate(true)
		cases[fragment].call(data)
		var errors := Skins.validate(data)
		_check(Array(errors).any(func(error: String) -> bool: return error.contains(fragment)),
			"Skin check missed '%s': %s" % [fragment, errors])
	# Rig spec checks for the new layers.
	var spec: Dictionary = Library.spec().duplicate(true)
	spec["parts"]["ball"].erase("optional")
	spec["parts"]["head"]["expressions"] = ["joy", "Big Grin"]
	spec["views"]["front"]["order"].append("ball")
	var broken := Library.validate(spec, Library.clips())
	for fragment in ["detached part ball must be optional", "Big Grin", "draws detached part ball"]:
		_check(Array(broken).any(func(error: String) -> bool: return error.contains(fragment)), "Rig check missed: " + fragment)


func _test_demo_sheets() -> void:
	_check(Skins.validate(Skins.manifest()).is_empty(), "Demo skins invalid: %s" % [Skins.validate(Skins.manifest())])
	_check(Array(Skins.chain("demo_cellist")) == ["demo_cellist", "temp_sd"], "Base chain wrong: %s" % [Skins.chain("demo_cellist")])
	# PB-CHAR-ASSET-001: fielders are in the stage policy too, so a fielder wears the player's own skin.
	_check(Skins.skin_for("test-rook", "batter") == "demo_cellist" and Skins.stage_skin("test-rook", "fielder") == "demo_cellist",
		"Player skins or the stage policy are wrong")
	var cellist := Skins.sheet("demo_cellist", "back", "stage", "batter")
	_check(cellist["missing"].is_empty(), "Cellist misses %s" % cellist["missing"])
	_check(cellist["sources"]["bat"].contains("character_demo/cellist/back/bat.png"), "Cello bat not used")
	_check(cellist["sources"]["torso"].contains("temp_sd/back/torso.png"), "Cellist torso did not come from its base")
	for name in ["back_deco", "head_deco"]:
		_check(cellist["regions"].has(name), "Cellist back view lacks " + name)
	_check(not cellist["regions"].has("front_deco") and not cellist["regions"].has("ball"), "Cellist back view drew art it has not got")
	var dice := Skins.sheet("demo_dice", "front", "stage", "pitcher")
	for name in ["ball", "prop_r", "glove", "head_deco", "head_joy"]:
		_check(dice["regions"].has(name), "Dice pitcher lacks " + name)
	_check(dice["sources"]["glove"].contains("character_demo/dice"), "Dotted glove not used")
	_check(Array(dice["show"].get("prop_r", [])) == ["front/set", "front/idle"], "Dice show rule lost: %s" % [dice["show"]])
	_check(not Skins.sheet("demo_dice", "front", "stage", "fielder")["regions"].has("ball"), "Only pitchers carry ball art")
	var chef_stage := Skins.sheet("demo_chef", "back", "stage", "batter")
	var chef_close := Skins.sheet("demo_chef", "back", "close", "batter")
	_check(chef_stage["sources"]["bat"].contains("chef/stage/back/bat.png"), "Chef stage tier did not use the stage folder")
	_check(chef_close["sources"]["bat"].contains("chef/back/bat.png") and not chef_close["sources"]["bat"].contains("stage"),
		"Chef close tier did not use the full art")
	for view in ["front", "back", "side"]:
		var fox := Skins.sheet("demo_fox", view, "stage", "runner" if view == "side" else ("batter" if view == "back" else "pitcher"))
		_check(fox["regions"].has("tail") and fox["regions"].has("head_deco"), "Fox %s lacks ears or tail" % view)
	# Custom pivots and tips from skin.json: the cello is held at its neck, the pan's tip is the pan.
	var cello_tip: Vector2 = cellist["tips"]["bat"] - cellist["pivots"]["bat"]
	_check(absf(cello_tip.length() / float(cellist["scales"]["bat"]) - 280.0) < 2.0, "Cello tip offset wrong: %s" % cello_tip)
	var pan_stage: Vector2 = (chef_stage["tips"]["bat"] - chef_stage["pivots"]["bat"]) / float(chef_stage["scales"]["bat"])
	var pan_close: Vector2 = (chef_close["tips"]["bat"] - chef_close["pivots"]["bat"]) / float(chef_close["scales"]["bat"])
	_check(pan_stage.distance_to(pan_close) < 2.0 and absf(pan_close.length() - 178.0) < 2.0,
		"Pan tip differs between tiers: %s vs %s" % [pan_stage, pan_close])


func _test_tiers() -> void:
	_check(is_equal_approx(Skins.tier_scale("demo_cellist", "stage"), 0.5) and is_equal_approx(Skins.tier_scale("demo_cellist", "close"), 1.0),
		"Demo tier scales wrong")
	_check(Skins.effective_tier("demo_cellist", "close") == "close", "Demo close tier collapsed")
	var stage := Skins.sheet("demo_cellist", "back", "stage", "batter")
	var close := Skins.sheet("demo_cellist", "back", "close", "batter")
	_check(stage["key"] != close["key"] and stage["regions"]["bat"].size.y * 1.9 < close["regions"]["bat"].size.y,
		"Close bat should be about twice the stage bat: %s vs %s" % [stage["regions"]["bat"].size, close["regions"]["bat"].size])
	_check(is_equal_approx(close["scales"]["bat"], 1.0) and is_equal_approx(close["scales"]["torso"], 0.5),
		"Inherited low-resolution parts must not be upscaled: %s" % [close["scales"]])
	_check(stage["regions"]["torso"].size == close["regions"]["torso"].size, "Inherited torso should be the same in both tiers")
	# Drawn sizes agree between tiers: same rig, different texture resolution.
	var a := Rig.new()
	var b := Rig.new()
	root.add_child(a)
	root.add_child(b)
	a.setup("batter", "demo_cellist", {}, "stage")
	b.setup("batter", "demo_cellist", {}, "close")
	for rig in [a, b]:
		rig.pose("swing", 0.5)
	_check(a.bat_tip().distance_to(b.bat_tip()) < 1.5, "Bat tip moves between tiers: %s vs %s" % [a.bat_tip(), b.bat_tip()])
	var sa: Sprite2D = a.sprite("bat")
	var sb: Sprite2D = b.sprite("bat")
	var la: float = (sa.transform * Vector2(sa.region_rect.size.y, 0)).length()
	var lb: float = (sb.transform * Vector2(sb.region_rect.size.y, 0)).length()
	_check(absf(la - lb) / lb < 0.03, "Bat drawn at different sizes: %.1f vs %.1f" % [la, lb])
	a.free()
	b.free()


func _test_rig_swap() -> void:
	var rig := Rig.new()
	root.add_child(rig)
	rig.setup("batter", "temp_sd", {"main": Color.RED})
	rig.pose("swing", 0.4)
	rig.set_expression("joy")
	var skeleton := rig.get_node("Skeleton")
	var sprite := rig.sprite("bat")
	var old_key: String = rig.sheet()["key"]
	var before := Skins.builds
	rig.set_skin("demo_cellist")
	_check(rig.get_node("Skeleton") == skeleton and rig.sprite("bat") == sprite, "set_skin rebuilt the rig")
	_check(rig.skin_id == "demo_cellist" and rig.sheet()["key"] != old_key, "set_skin did not change the sheet")
	_check(rig.clip == "back/swing" and is_equal_approx(rig.clip_time, 0.4) and rig.kit()["main"] == Color.RED,
		"set_skin lost pose or kit")
	_check(rig.art_name("back_deco") == "back_deco" and rig.sprite("back_deco").visible, "Cellist tails not shown after swap")
	rig.set_skin("temp_sd")
	_check(not rig.sprite("back_deco").visible and not rig.sprite("head_deco").visible, "Decorations stayed after swapping back")
	var builds := Skins.builds
	rig.set_skin("demo_cellist")
	_check(Skins.builds == builds, "Swapping to a cached skin rebuilt its sheet")
	_check(Skins.builds - before <= 2, "Too many builds for two skins: %d" % (Skins.builds - before))
	rig.set_skin("no-such-skin")
	_check(rig.skin_id == "temp_sd", "Unknown skin did not fall back to the default")
	rig.free()


func _test_layers_and_props() -> void:
	for view in Library.spec()["views"]:
		var order: Array = Library.spec()["views"][view]["order"]
		_check(not "ball" in order and order.has("tail") and order.has("head_deco"), "%s order lacks layers" % view)
	var back: Array = Library.spec()["views"]["back"]["order"]
	var front: Array = Library.spec()["views"]["front"]["order"]
	_check(back.find("back_deco") > back.find("torso") and back.find("tail") > back.find("pelvis")
		and back.find("front_deco") < back.find("torso"), "Back view: cape and tail must cover the body, the bib hide behind")
	_check(front.find("back_deco") < front.find("torso") and front.find("front_deco") > front.find("torso")
		and front.find("head_deco") > front.find("headwear"), "Front view layer order wrong")
	var rig := Rig.new()
	root.add_child(rig)
	rig.setup("batter", "demo_fox")
	var parts := rig.get_node("Skeleton").get_parent().get_node("Parts")
	_check(parts.get_child(back.find("tail")).name == "tail", "Sprite order does not follow the view order")
	_check(rig.sprite("tail").visible and rig.sprite("head_deco").visible, "Fox tail or ears hidden")
	rig.free()
	var pitcher := Rig.new()
	root.add_child(pitcher)
	pitcher.setup("pitcher", "demo_dice")
	pitcher.pose("set", 0.2)
	_check(pitcher.sprite("prop_r").visible, "Held die hidden in the set position")
	pitcher.pose("pitch", 0.5)
	_check(not pitcher.sprite("prop_r").visible, "Held die shown while pitching")
	pitcher.pose("set", 0.0)
	_check(pitcher.sprite("prop_r").visible, "Held die did not come back")
	pitcher.set_prop_visible("prop_r", false)
	_check(not pitcher.sprite("prop_r").visible, "set_prop_visible did not override the show rule")
	_check(not pitcher.sprite("bat").visible and pitcher.sprite("glove").visible, "Pitcher props wrong")
	var ball := pitcher.ball_art()
	_check(ball.has("texture") and ball["region"].size.x > 4.0, "Dice ball art missing")
	pitcher.set_skin("temp_sd")
	_check(pitcher.ball_art().is_empty() and not pitcher.sprite("prop_r").visible, "Plain pitcher kept dice art")
	pitcher.free()


func _test_expressions() -> void:
	var pitcher := Rig.new()
	root.add_child(pitcher)
	pitcher.setup("pitcher", "demo_fox")
	for name in Library.expressions():
		_check(pitcher.has_expression(name), "Front view lacks expression " + name)
		pitcher.set_expression(name)
		_check(pitcher.art_name("head") == "head_" + name, "Expression %s not shown" % name)
	pitcher.set_expression("smirk")
	_check(pitcher.art_name("head") == "head", "Unknown expression must show the neutral head")
	pitcher.set_expression("")
	_check(pitcher.art_name("head") == "head", "Neutral expression not restored")
	pitcher.free()
	var batter := Rig.new()
	root.add_child(batter)
	batter.setup("batter", "temp_sd")
	batter.set_expression("joy")
	_check(batter.art_name("head") == "head" and batter.expression == "joy", "Back view has no face: keep the head, remember the mood")
	batter.free()
	var runner := Rig.new()
	root.add_child(runner)
	runner.setup("runner", "temp_sd")
	runner.set_expression("upset")
	_check(runner.art_name("head") == "head_upset", "Side view expression not shown")
	runner.free()


func _test_cache() -> void:
	_demo()
	Skins.register({"stage": {"keep_unused": 2, "budget_mb": 512}})
	var built := []
	for skin in ["demo_cellist", "demo_chef", "demo_fox", "temp_sd"]:
		_check(Skins.warm(skin, "back", "stage", "batter"), "warm() should build a new sheet for " + skin)
		built.append(Skins.key(skin, "back", "stage", "batter"))
	_check(not Skins.warm("temp_sd", "back", "stage", "batter"), "warm() rebuilt a ready sheet")
	_check(Skins.stats()["unused"] == 2 and not Skins.is_ready("demo_cellist", "back", "stage", "batter")
		and Skins.is_ready("temp_sd", "back", "stage", "batter"), "LRU did not keep the two newest unused sheets: %s" % [Skins.stats()])
	var sheet := Skins.acquire("demo_fox", "side", "stage", "runner")
	var other := Skins.acquire("demo_fox", "side", "stage", "runner")
	_check(sheet["key"] == other["key"] and Skins.stats()["in_use"] == 1, "Shared sheet not reference counted")
	Skins.release(sheet["key"])
	_check(Skins.stats()["in_use"] == 1, "Released a sheet still in use")
	Skins.release(other["key"])
	_check(Skins.stats()["in_use"] == 0 and Skins.is_ready("demo_fox", "side", "stage", "runner"), "Released sheet not kept as unused")
	# A tiny budget drops every unused sheet but never one in use, nor the sheet being handed out.
	var held := Skins.acquire("demo_dice", "front", "close", "pitcher")
	Skins.register({"stage": {"keep_unused": 8, "budget_mb": 0.01}})
	var fresh := Skins.sheet("demo_chef", "back", "close", "batter")
	_check(fresh.has("texture") and fresh["key"] == Skins.key("demo_chef", "back", "close", "batter"), "Fresh sheet was evicted before use")
	Skins.warm("demo_fox", "front", "stage", "fielder")
	_check(Skins.is_ready("demo_dice", "front", "close", "pitcher") and Skins.stats()["unused"] <= 1,
		"Budget eviction wrong: %s" % [Skins.stats()])
	Skins.release(held["key"])
	_demo()


func _test_roster() -> void:
	var director: Node = Director.new()
	var roster: Dictionary = director.roster(FakeGame.new())
	director.free()
	_check(roster["away"]["players"]["a-card-1"] == "test-rook" and roster["home"]["positions"]["P"] == "h-card-p"
		and roster["home"]["positions"]["C"] == "h-card-c" and roster["away"]["positions"]["DH"] == "a-card-2",
		"Director roster wrong: %s" % [roster])


func _test_stage() -> void:
	_demo()
	var director: Node = Director.new()
	var roster: Dictionary = director.roster(FakeGame.new())
	director.free()
	var field: Control = Broadcast.new()
	field.stadium_view = true
	field.immersive = true
	root.add_child(field)
	field.size = Vector2(696, 820)
	await process_frame
	var actors: Dictionary = field._actors
	field.show_snapshot("m", 0, PackedStringArray(EMPTY), {})
	_check(actors["batter"].skin_id == "temp_sd" and actors["P"].skin_id == "temp_sd", "Without a roster the stage must keep role skins")
	field.set_roster(roster)
	field.batting_half = 0
	field.set_matchup("a-card-1", "h-card-p")
	_check(field._warm.size() == 3, "Matchup should queue batter, runner and pitcher sheets: %s" % [field._warm])
	for frame in 8:
		field._process(1.0 / 30.0)
	_check(field._warm.is_empty() and Skins.is_ready("demo_cellist", "side", "stage", "runner"), "Warm queue not drained")
	field.show_snapshot("m", 1, PackedStringArray(["a-card-3", "", ""]), {"a-card-3": "3"})
	field._process(1.0 / 30.0)
	_check(actors["batter"].skin_id == "demo_cellist", "Batter did not wear the cellist: %s" % actors["batter"].skin_id)
	_check(actors["P"].skin_id == "demo_dice", "Pitcher did not wear the dice skin: %s" % actors["P"].skin_id)
	_check(actors["C"].skin_id == "temp_sd" and actors["CF"].skin_id == "demo_cellist",
		"Catcher without a skin must wear the role skin and a fielder the player's own (PB-CHAR-ASSET-001 policy)")
	var event := {"outcome": "home_run", "half": 0, "batter_id": "a-card-2", "pitcher_id": "h-card-p",
		"bases_before": PackedStringArray(["a-card-3", "", ""]), "bases_after": PackedStringArray(EMPTY),
		"scorers": PackedStringArray(["a-card-3", "a-card-2"])}
	field.show_snapshot("m", 2, PackedStringArray(EMPTY), {"a-card-2": "4"}, event, 2.0)
	_check(field.is_replaying(), "Home run did not replay")
	var skins := {}
	var moods := {}
	var dice_ball := false
	for frame in 75:
		field._process(1.0 / 30.0)
		skins[actors["batter"].skin_id] = true
		moods[actors["batter"].expression] = true
		moods["P:" + actors["P"].expression] = true
		dice_ball = dice_ball or not actors["P"].ball_art().is_empty()
		for key in actors:
			if String(key).begins_with("runner") and actors[key].visible:
				skins["runner:" + actors[key].skin_id] = true
	_check(skins.has("demo_chef"), "Replay batter did not wear the chef skin: %s" % [skins])
	_check(skins.has("runner:demo_fox") and skins.has("runner:demo_chef"), "Runners did not wear their players' skins: %s" % [skins])
	_check(moods.has("focus") and moods.has("joy") and moods.has("P:upset"), "Home run moods missing: %s" % [moods])
	_check(dice_ball, "Dice pitcher threw a plain ball")
	field.free()


func _test_catcher() -> void:
	Skins.register({"players": {"test-moss": "demo_fox"}})
	var catcher: Control = Catcher.new()
	root.add_child(catcher)
	catcher.size = Vector2(720, 900)
	catcher.kit = {"main": Color.RED, "catcher_player_id": "test-moss"}
	await process_frame
	var rig: Node2D = catcher.get_child(0)
	_check(rig.skin_id == "demo_fox" and rig.tier == "close" and rig.sprite("tail").visible,
		"Direct catcher did not wear the player's close-up skin")
	catcher.kit = {"main": Color.BLUE, "catcher_player_id": "test-ash"}
	_check(rig.skin_id == "temp_sd", "Direct catcher kept the previous catcher's skin")
	catcher.free()


## Build and swap times and texture memory: the PB-ART-004-R1 cast (one temporary skin) against a cast of
## per-player demo skins. Printed for TEST_PLAN; only loose ceilings are asserted.
func _measure() -> void:
	var results := []
	for label in ["R1 temporary cast", "CHAR-002 demo cast"]:
		Skins.reset()
		if label.begins_with("CHAR"):
			Skins.register(JSON.parse_string(FileAccess.get_file_as_string(DEMO)))
		var rigs := []
		var started := Time.get_ticks_usec()
		var casting := [["pitcher", "demo_dice"], ["catcher", "temp_sd"], ["batter", "demo_cellist"], ["runner", "demo_fox"],
			["runner", "demo_chef"], ["umpire", "temp_sd"]]
		for fielder in 7:
			casting.append(["fielder", "temp_sd"])
		for pair in casting:
			var rig := Rig.new()
			root.add_child(rig)
			rig.setup(pair[0], pair[1] if label.begins_with("CHAR") else "temp_sd", {}, "stage")
			rigs.append(rig)
		var setup_ms := (Time.get_ticks_usec() - started) / 1000.0
		var stats := Skins.stats()
		results.append("%s: %d sheets, %.2f MB, set-up %.1f ms" % [label, stats["sheets"], stats["bytes"] / 1048576.0, setup_ms])
		if label.begins_with("CHAR"):
			_check(stats["bytes"] < 48 * 1048576, "Demo cast over the stage budget: %s" % [stats])
			var build_started := Time.get_ticks_usec()
			Skins.warm("demo_chef", "back", "stage", "batter")
			var build_ms := (Time.get_ticks_usec() - build_started) / 1000.0
			var swap_started := Time.get_ticks_usec()
			for round in 20:
				rigs[2].set_skin("demo_chef")
				rigs[2].set_skin("demo_cellist")
			var swap_us := (Time.get_ticks_usec() - swap_started) / 40.0
			var close_started := Time.get_ticks_usec()
			var close := Skins.sheet("demo_cellist", "back", "close", "batter")
			var close_ms := (Time.get_ticks_usec() - close_started) / 1000.0
			results.append("stage sheet build %.1f ms, cached swap %.0f us, close sheet build %.1f ms (%dx%d, %.2f MB)" % [
				build_ms, swap_us, close_ms, close["size"].x, close["size"].y, close["bytes"] / 1048576.0])
			_check(swap_us < 2000.0, "Cached skin swap too slow: %.0f us" % swap_us)
		var frame_started := Time.get_ticks_usec()
		for frame in 60:
			for rig in rigs:
				rig.pose(Library.spec()["roles"][rig.role]["idle"], frame / 30.0)
		results.append("%s: pose all %d rigs %.3f ms per frame" % [label, rigs.size(), (Time.get_ticks_usec() - frame_started) / 60000.0])
		for rig in rigs:
			rig.free()
	for line in results:
		print(line)
