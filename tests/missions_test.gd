extends SceneTree
const M = preload("res://scripts/domain/missions.gd")
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)
func _initialize() -> void:
	var now := 1796252400
	var state := M.current({}, now)
	check(M.valid(state), "defaults")
	M.advance(state, "match", 3)
	check(M.ready(state, "daily_match"), "ready")
	check(not M.ready(state, "weekly_match"), "weekly incomplete")
	state["claimed"]["daily_match"] = true
	check(not M.ready(state, "daily_match"), "duplicate claim")
	check(M.valid(JSON.parse_string(JSON.stringify(state))), "JSON roundtrip")
	M.advance(state, "title")
	var next := M.current(state, now + 8 * 86400)
	check(not M.ready(next, "daily_match"), "daily reset")
	check(not next["progress"].has("weekly_match"), "weekly reset")
	check(M.ready(next, "first_title"), "lifetime retained")
	check(M.current(next, now)["day"] == next["day"], "clock rollback")
	print("Mission failures: ", failures)
	quit(0 if failures == 0 else 1)
