extends RefCounted
## PB-ANIM-005-POC variants (prototype only; nothing in the game loads prototypes/). Each variant names a rig, a
## motion and a driver, so the metrics tool, the stage and the capture tool compare them on the same footing.
##   a0  Build 28 as shipped: game swing_driver / pitch_driver on the game swing.json / pitch.json.
##   a   A, the 2.5D mesh rig improved in place: same keys, constrained driver (natural_*_driver.gd).
##   b   B, keys redesigned from baseball reference timing (swing_b.json / pitch_b.json) on the A driver.
##   d   D, the B keys with the arms as a 3D joint skeleton projected onto the same 2D rig (skeleton3d_*.gd).
##   e   E, rigid modular SD parts (rigid_rig.gd: limbs cut into rigid pieces with joint caps, no mesh bending)
##       drawing the B motion on the A driver.

const SwingDriver := preload("res://scripts/ui/characters/mesh/swing_driver.gd")
const PitchDriver := preload("res://scripts/ui/characters/mesh/pitch_driver.gd")
const NATURAL_SWING := "res://prototypes/anim_005/natural_swing_driver.gd"
const NATURAL_PITCH := "res://prototypes/anim_005/natural_pitch_driver.gd"
const SKELETON_SWING := "res://prototypes/anim_005/skeleton3d_swing.gd"
const SKELETON_PITCH := "res://prototypes/anim_005/skeleton3d_pitch.gd"

const BATTER_RIG := "res://assets/characters/mesh/batter/rig.json"
const BATTER_SKINS := "res://assets/characters/mesh/batter/skins/"
const PITCHER_RIG := "res://assets/characters/mesh/pitcher/rig.json"
const PITCHER_SKINS := "res://assets/characters/mesh/pitcher/skins/"
const SWING := "res://assets/characters/mesh/batter/swing.json"
const PITCH := "res://assets/characters/mesh/pitcher/pitch.json"
const SWING_B := "res://prototypes/anim_005/swing_b.json"
const PITCH_B := "res://prototypes/anim_005/pitch_b.json"

const LABELS := {"a0": "현재 Build 28", "a": "A 메시 리그 개선", "b": "B 레퍼런스 키 재설계", "d": "D 3D 골격 투영",
	"e": "E 모듈형 강체"}


static func json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## {"rig": rig data, "driver": driver, "skins_dir", "skin"} for a variant of the batter or the pitcher.
static func make(variant: String, role: String, skin := "") -> Dictionary:
	var batter := role == "batter"
	var rig := json(BATTER_RIG if batter else PITCHER_RIG)
	var driver: RefCounted
	match variant:
		"a0":
			driver = SwingDriver.new(rig, json(SWING)) if batter else PitchDriver.new(rig, PitchDriver.load_motion(PITCH))
		"a":
			driver = load(NATURAL_SWING).new(rig, json(SWING)) if batter else load(NATURAL_PITCH).new(rig, PitchDriver.load_motion(PITCH))
		"b", "e":
			driver = load(NATURAL_SWING).new(rig, json(SWING_B)) if batter else load(NATURAL_PITCH).new(rig, PitchDriver.load_motion(PITCH_B))
		"d":
			driver = load(SKELETON_SWING).new(rig, json(SWING_B)) if batter else load(SKELETON_PITCH).new(rig, PitchDriver.load_motion(PITCH_B))
	return {"rig": rig, "driver": driver, "skins_dir": BATTER_SKINS if batter else PITCHER_SKINS,
		"skin": skin if skin != "" else ("generic" if batter else "final_a")}
