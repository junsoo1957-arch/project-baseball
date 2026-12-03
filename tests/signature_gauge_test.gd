extends SceneTree
const G = preload("res://scripts/domain/signature_gauge.gd")
const C = preload("res://scripts/domain/signature_catalog.gd")
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)
func _initialize() -> void:
	var catalog := C.new()
	if not catalog.load_files():
		printerr(catalog.last_error)
		quit(1)
		return
	var batter: Dictionary = {}
	var pitcher: Dictionary = {}
	for id in catalog.player_ids():
		var player := catalog.find_player(id)
		if player["role"] == "batter":
			batter = player
		else:
			pitcher = player
	var gauge := G.new()
	check(gauge.register_player("b1", batter), "register batter")
	check(gauge.register_player("b2", batter), "independent copies")
	check(gauge.register_player("p1", pitcher), "register pitcher")
	check(not gauge.register_player("b1", batter), "duplicate registration")
	check(not gauge.register_player("bad", {}), "invalid player")
	check(gauge.activate("b1").is_empty(), "not ready")
	check(gauge.record_event("b1", "1", "single"), "hit")
	check(gauge.charge("b1") == 30, "hit charge")
	check(not gauge.record_event("b1", "1", "home_run"), "duplicate event")
	check(gauge.record_event("b1", "2", "home_run"), "home run")
	check(gauge.charge("b1") == 80, "home run charge")
	check(gauge.record_event("b1", "3", "single"), "cap")
	check(gauge.ready("b1") and gauge.charge("b1") == 100, "full")
	check(gauge.charge("b2") == 0, "copy isolation")
	check(not gauge.record_event("p1", "1", "single"), "wrong role")
	check(gauge.record_event("p1", "1", "strikeout"), "pitcher strikeout")
	check(gauge.charge("p1") == 25, "pitcher charge")
	var ability := gauge.activate("b1")
	check(int(ability.get("bonus", 0)) == 8, "activation payload")
	check(gauge.charge("b1") == 0 and gauge.activate("b1").is_empty(), "double activation")
	check(not gauge.record_event("b1", "3", "single"), "replay after activation")
	gauge.reset_match()
	check(gauge.charge("p1") == 0 and not gauge.record_event("p1", "2", "out"), "match reset")
	check(gauge.register_player("b1", batter) and gauge.record_event("b1", "1", "out"), "new match")
	print("Signature gauge failures: ", failures)
	quit(0 if failures == 0 else 1)
