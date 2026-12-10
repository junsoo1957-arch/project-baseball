extends SceneTree
## PB-ANIM-005-R1: bakes the constrained arms' wrist-aware elbow swivel (arm_solver.gd) into the game's motion files,
## so the game reads it back by clip time instead of searching every frame or solving at start-up.
##   godot --headless --path . --script res://tools/bake_arm_swivels.gd            write swivel_bake into each file
##   godot --headless --path . --script res://tools/bake_arm_swivels.gd -- --check  exit 1 if a stored bake is stale
## Run it after any edit to swing.json, pitch.json, a signature variant, the rigs or arm_solver.gd (the check runs in
## tests/arm_solver_test.gd). The bake is written as one line ("swivel_bake": {...}) before the file's last brace;
## the rest of the file stays as written. A signature variant is baked on its merged motion (pitch_driver.gd
## load_motion), with its own timeline.

const SwingDriver := preload("res://scripts/ui/characters/mesh/swing_driver.gd")
const PitchDriver := preload("res://scripts/ui/characters/mesh/pitch_driver.gd")
const BATTER_RIG := "res://assets/characters/mesh/batter/rig.json"
const PITCHER_RIG := "res://assets/characters/mesh/pitcher/rig.json"
const FILES := [
	["res://assets/characters/mesh/batter/swing.json", "batter"],
	["res://assets/characters/mesh/pitcher/pitch.json", "pitcher"],
	["res://assets/characters/mesh/pitcher/signatures/high_kick.json", "pitcher"],
]
## Stored values are rounded to 3 decimals; a fresh bake on another platform may differ in the last digit.
const TOLERANCE := 0.0021


func _init() -> void:
	var check := "--check" in OS.get_cmdline_user_args()
	var stale := 0
	for entry in FILES:
		var path: String = entry[0]
		var bake := fresh_bake(path, entry[1])
		var stored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path)).get("swivel_bake", {})
		var differs := difference(stored, bake)
		if check:
			print("%s %s (max difference %.4f)" % ["STALE" if differs > TOLERANCE else "OK", path, differs])
			if differs > TOLERANCE:
				stale += 1
			continue
		write_bake(path, bake)
		print("baked %s: %d + %d samples at %d Hz" % [path, bake["r"].size(), bake["l"].size(), int(bake["hz"])])
	quit(1 if stale > 0 else 0)


## The bake for one motion file, from the motion without its stored bake.
static func fresh_bake(path: String, role: String) -> Dictionary:
	if role == "batter":
		var motion: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		motion.erase("swivel_bake")
		return SwingDriver.new(_json(BATTER_RIG), motion).bake_swivels()
	var merged := PitchDriver.load_motion(path)
	merged.erase("swivel_bake")
	return PitchDriver.new(_json(PITCHER_RIG), merged).bake_swivels()


## Largest difference between two bakes (INF when their shape differs or one is missing).
static func difference(a: Dictionary, b: Dictionary) -> float:
	if not a.has("r") or not b.has("r") or not is_equal_approx(float(a.get("hz", 0)), float(b["hz"])):
		return INF
	var worst := 0.0
	for side in ["r", "l"]:
		if (a[side] as Array).size() != (b[side] as Array).size():
			return INF
		for i in (a[side] as Array).size():
			worst = maxf(worst, absf(float(a[side][i]) - float(b[side][i])))
		worst = maxf(worst, absf(float(a["wrap"][side]) - float(b["wrap"][side])))
	return worst


static func write_bake(path: String, bake: Dictionary) -> void:
	var text := FileAccess.get_file_as_string(path)
	var old := RegEx.create_from_string(",\\n[ \\t]*\"swivel_bake\": [^\\n]*")
	text = old.sub(text, "").strip_edges(false, true)
	var indent := RegEx.create_from_string("\\n([ \\t]+)\"").search(text).get_string(1)
	var close := text.rfind("}")
	text = text.substr(0, close).strip_edges(false, true) + ",\n" + indent + "\"swivel_bake\": " \
		+ JSON.stringify(bake, "", false) + "\n}\n"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)


static func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
