extends SceneTree
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Runner = preload("res://scripts/services/league_runner.gd")
const Session = preload("res://scripts/services/league_session.gd")
const Reward = preload("res://scripts/domain/season_reward.gd")
const Codec = preload("res://scripts/infrastructure/profile_codec.gd")
class FailedStore extends Store:
	var block_primary := false
	func _rename(from: String, to: String) -> Error:
		if block_primary and to.ends_with("/profile.json"):
			return ERR_CANT_CREATE
		return super._rename(from, to)
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)
func config(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
func _initialize() -> void:
	var catalog := Catalog.new()
	if not catalog.load_files():
		quit(1)
		return
	var directory := "user://league-reward-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var store := FailedStore.new(catalog, directory)
	if not store.open_profile():
		quit(1)
		return
	var initial := store.gold()
	var season := Runner.new_default_season("reward-test", store.club)
	var runner := Runner.new()
	if season == null or not runner.setup(season, store.club, catalog, config("res://data/config/match_config.json"), config("res://data/config/plate_appearance_config.json"), config(Catalog.TEST_SCHEMA)):
		quit(1)
		return
	check(store.save_league(season) and store.gold() == initial and store.league_reward().is_empty(), "no early reward")
	while not season.is_complete():
		if runner.play_next().is_empty():
			printerr(runner.last_error)
			quit(1)
			return
	var expected := Reward.receipt(season, store.club.club_id)
	if expected.is_empty():
		quit(1)
		return
	store.block_primary = true
	check(not store.save_league(season) and store.gold() == initial and store.league_reward().is_empty(), "failed save pays nothing")
	store.block_primary = false
	check(store.equipment_snapshot().is_empty(), "failed save grants no equipment")
	check(store.save_league(season), "final save")
	var equipment_after := JSON.stringify(JSON.parse_string(JSON.stringify(store.equipment_snapshot())))
	check(store.equipment_snapshot().get("items", []).size() == 7, "season equipment awarded")
	var total := initial + int(expected["gold"])
	check(store.gold() == total, "reward credited")
	check(store.save_league(season) and store.gold() == total, "repeat save does not pay again")
	var reopened := Store.new(catalog, directory)
	check(reopened.open_profile() and reopened.gold() == total, "reward survives restart")
	check(JSON.stringify(JSON.parse_string(JSON.stringify(reopened.equipment_snapshot()))) == equipment_after, "equipment reward persisted once")
	var session := Session.new()
	check(session.open(reopened, catalog) and reopened.gold() == total, "reopen does not pay again")
	var receipt := reopened.league_reward()
	check(int(receipt.get("gold", 0)) == expected["gold"] and int(receipt.get("rank", 0)) == expected["rank"], "receipt restored")
	var broken := reopened.snapshot()
	broken["extensions"]["league_reward"]["gold"] = 999999
	check(not Codec.valid_profile(broken), "invalid receipt rejected")
	var count := 0
	for entry in reopened.snapshot()["extensions"]["currency"]["recent"]:
		if entry["kind"] == "season":
			count += 1
	check(count == 1, "single wallet entry")
	check(Reward.next_tier(0, 1) == 1 and Reward.next_tier(3, 1) == 3 and Reward.next_tier(0, 6) == 0 and Reward.next_tier(2, 5) == 1 and Reward.next_tier(2, 3) == 2, "tier boundaries")
	check(session.restart(), "next season saved")
	check(session.season.export_data()["results"].is_empty() and session.season.fixtures().size() == 90, "new schedule")
	check(reopened.gold() == total and reopened.league_reward().is_empty() and reopened.league_history().size() == 1, "rollover preserves reward and history")
	check(not session.restart() and not reopened.save_league(season), "active season cannot be replaced")
	var again := Store.new(catalog, directory)
	check(again.open_profile() and again.gold() == total and again.league_history().size() == 1, "rollover survives reopen")
	var absolute := ProjectSettings.globalize_path(directory)
	for name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute)
	print("League reward failures: ", failures)
	quit(0 if failures == 0 else 1)
