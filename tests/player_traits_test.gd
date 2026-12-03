extends SceneTree
const Traits = preload("res://scripts/domain/player_traits.gd")
const Growth = preload("res://scripts/domain/player_growth.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)
func _initialize() -> void:
	var catalog := Catalog.new()
	var growth := Growth.new()
	var schema: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalog.TEST_SCHEMA))
	if not catalog.load_files() or not growth.configure(JSON.parse_string(FileAccess.get_file_as_string(Growth.CONFIG)), schema):
		quit(1)
		return
	var seen := {}
	for id in catalog.player_ids():
		var player := catalog.find_player(id)
		var ability := Traits.describe(player)
		if ability.is_empty():
			check(false, "Missing ability")
			continue
		check(ability == Traits.describe(catalog.find_player(id)), "Stable ability")
		check(ability["skill"] in Growth.SKILLS[player["role"]], "Role compatibility")
		var applied := growth.effective_skills(player, 1)
		for skill in player["skills"]:
			var bonus := int(ability["bonus"]) if skill == ability["skill"] else 0
			check(int(applied[skill]) == mini(int(schema["skill_max"]), int(player["skills"][skill]) + bonus), "Effective skill")
		seen[ability["name"]] = true
	check(seen.size() > 1, "Trait diversity")
	check(Traits.describe({}).is_empty(), "Unknown player rejected")
	print("Player ability failures: ", failures)
	quit(0 if failures == 0 else 1)
