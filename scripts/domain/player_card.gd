extends RefCounted
## A card owns its growth state and keeps a reference to a catalog player by ID.

var card_instance_id: String
var player_id: String
var level: int = 1
var experience: int = 0


func _init(instance_id: String, source_id: String) -> void:
	card_instance_id = instance_id
	player_id = source_id
