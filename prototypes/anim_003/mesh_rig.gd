extends "res://scripts/ui/characters/mesh/mesh_rig.gd"
## PB-ANIM-003 prototype rig: since PB-INTEGRATION-007 the mesh rig lives in the game
## (scripts/ui/characters/mesh/mesh_rig.gd); the prototypes keep reading their own skins folder.


func _init() -> void:
	skins_dir = "res://prototypes/anim_003/skins/"
