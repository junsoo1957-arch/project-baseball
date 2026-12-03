extends SceneTree
const T = preload("res://scripts/domain/tutorial.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)
func _initialize() -> void:
	var state := T.current({})
	check(T.valid(state), "defaults")
	check(not T.ready(state, "team"), "not ready")
	T.advance(state, "team")
	check(T.ready(state, "team"), "ready")
	state["claimed"]["team"] = true
	check(not T.ready(state, "team"), "duplicate")
	check(T.valid(JSON.parse_string(JSON.stringify(state))), "roundtrip")
	var catalog := Catalog.new()
	if not catalog.load_files():
		quit(1)
		return
	var directory := "user://tutorial-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var store := Store.new(catalog, directory)
	if not store.open_profile():
		quit(1)
		return
	var gold := store.gold()
	check(not store.tutorial_command("claim", "team"), "premature reward")
	check(store.tutorial_command("team"), "team visit")
	check(store.tutorial_command("claim", "team"), "claim")
	check(not store.tutorial_command("claim", "team"), "duplicate rejected")
	check(store.gold() == gold + 100, "gold once")
	check(store.tutorial_command("skip"), "skip")
	var reopened := Store.new(catalog, directory)
	check(reopened.open_profile(), "reopen")
	check(reopened.tutorial_snapshot()["skipped"] and reopened.tutorial_snapshot()["claimed"].has("team"), "persisted")
	check(reopened.tutorial_command("resume"), "resume")
	print("Tutorial failures: ", failures)
	quit(0 if failures == 0 else 1)
