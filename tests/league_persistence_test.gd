extends SceneTree
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Session = preload("res://scripts/services/league_session.gd")
const Season = preload("res://scripts/domain/league_season.gd")
const Codec = preload("res://scripts/infrastructure/profile_codec.gd")

class FailedStore extends Store:
	var block_primary := false
	func _rename(from: String, to: String) -> Error:
		if block_primary and to.ends_with("/profile.json"):
			return ERR_CANT_CREATE
		return super._rename(from, to)

var failures := 0
func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr(label)

func _initialize() -> void:
	var catalog := Catalog.new()
	if not catalog.load_files():
		quit(1)
		return
	var directory := "user://league-persistence-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var store := FailedStore.new(catalog, directory)
	if not store.open_profile():
		quit(1)
		return
	var original := JSON.parse_string(JSON.stringify(store.snapshot())) as Dictionary
	check(not original["extensions"].has("league") and Codec.valid_profile(original), "old profile compatible")
	var session := Session.new()
	if not session.open(store, catalog):
		printerr(session.last_error)
		quit(1)
		return
	var before := session.season.export_data()
	store.block_primary = true
	check(session.advance(true).is_empty() and not session.last_error.is_empty(), "save failure reported")
	check(session.season.export_data() == before and store.league_snapshot() == before, "failed save does not publish")
	store.block_primary = false
	check(session.advance(true).size() == 3, "round saved")
	var after := session.season.export_data()
	check(after["results"].size() == 3, "three completed fixtures")
	var stale := Season.new()
	check(stale.restore(before) and not store.save_league(stale), "stale season rejected")
	var malformed := store.snapshot()
	malformed["extensions"]["league"]["schedule"][0]["day"] = 999
	check(not Codec.valid_profile(malformed), "invalid league rejected")
	var reopened := Store.new(catalog, directory)
	check(reopened.open_profile(), "profile reopened")
	var resumed := Session.new()
	if not resumed.open(reopened, catalog):
		printerr(resumed.last_error)
		quit(1)
		return
	check(resumed.season.standings() == session.season.standings(), "standings restored")
	check(resumed.season.player_records() == session.season.player_records(), "player records restored")
	check(resumed.advance(false).size() == 1 and resumed.season.export_data()["results"].size() == 4, "continue after reopen")
	var current := reopened.snapshot()
	print("MATCH BEFORE: ", original["matches"])
	print("MATCH AFTER: ", current["matches"])
	print("WALLET BEFORE: ", original["extensions"]["currency"])
	print("WALLET AFTER: ", current["extensions"]["currency"])
	print("MATCH BEFORE: ", original["matches"])
	print("MATCH AFTER: ", current["matches"])
	print("WALLET BEFORE: ", original["extensions"]["currency"])
	print("WALLET AFTER: ", current["extensions"]["currency"])
	check(JSON.stringify(current["matches"]) == JSON.stringify(original["matches"]), "match history unchanged")
	check(reopened.gold() == int(original["extensions"]["currency"]["gold"]), "gold unchanged")
	check(JSON.stringify(current["extensions"]["currency"]) == JSON.stringify(original["extensions"]["currency"]), "reward ledger unchanged")
	check(JSON.stringify(JSON.parse_string(JSON.stringify(current["club"]))) == JSON.stringify(original["club"]), "existing roster unchanged")
	var absolute := ProjectSettings.globalize_path(directory)
	for name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute)
	print("League persistence failures: ", failures)
	quit(0 if failures == 0 else 1)
