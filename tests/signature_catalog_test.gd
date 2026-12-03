extends SceneTree
const S = preload("res://scripts/domain/signature_catalog.gd")
const C = preload("res://scripts/infrastructure/player_catalog.gd")
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)
func _initialize() -> void:
	var ordinary := C.new()
	var special := S.new()
	check(ordinary.load_files(), ordinary.last_error)
	check(special.load_files(), special.last_error)
	check(ordinary.player_ids().size() == 62, "ordinary pool unchanged")
	check(special.player_ids().size() == 6, "signature count")
	var batters := 0
	var pitchers := 0
	for id in special.player_ids():
		var player := special.find_player(id)
		check(ordinary.find_player(id).is_empty(), "separate recruitment pool")
		check(S.valid_ability(player.get("signature"), player["skills"]), "valid ability")
		if player["role"] == "batter":
			batters += 1
		else:
			pitchers += 1
		player["signature"]["bonus"] = 999
		check(not S.valid_ability(player["signature"], player["skills"]), "reject invalid bonus")
		check(int(special.find_player(id)["signature"]["bonus"]) == 8, "lookup copy")
	check(batters == 3 and pitchers == 3, "role balance")
	check(special.find_player("unknown").is_empty(), "unknown id")
	print("Signature catalog failures: ", failures)
	quit(0 if failures == 0 else 1)
