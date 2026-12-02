extends SceneTree

const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")

class Clock extends RefCounted:
	var time := 1700000000

	func now() -> int:
		return time


class FaultStore extends Store:
	var block_primary := false

	func _rename(from: String, to: String) -> Error:
		if block_primary and to.ends_with("/profile.json"):
			return ERR_CANT_CREATE
		return super._rename(from, to)


var _catalog := Catalog.new()
var _clock := Clock.new()
var _failures := 0


func _initialize() -> void:
	if not _catalog.load_files():
		printerr(_catalog.last_error)
		quit(1)
		return
	var prefix := "user://test-economy-" + Crypto.new().generate_random_bytes(8).hex_encode()
	_test_idle(prefix + "-idle")
	_test_transactions(prefix + "-gold")
	_test_migration(prefix + "-legacy")
	for suffix in ["-idle", "-gold", "-legacy"]:
		var directory := ProjectSettings.globalize_path(prefix + suffix)
		for name in DirAccess.get_files_at(directory):
			DirAccess.remove_absolute(directory.path_join(name))
		DirAccess.remove_absolute(directory)
	if _failures == 0:
		print("PB-014 economy: offline clock, capped claims, atomic GOLD, journals and legacy migration passed.")
	quit(1 if _failures else 0)


func _test_idle(path: String) -> void:
	var store := FaultStore.new(_catalog, path, _clock.now)
	if not _check(store.open_profile() and store.resume_offline(), "Could not start idle profile"):
		return
	_check(store.gold() == 1000 and store.offline_status()["gold"] == 0, "First launch accrued idle GOLD")
	_clock.time += 600
	_check(store.checkpoint_foreground() and store.offline_status()["pending"] == 0,
		"Foreground counted as offline")
	_check(store.pause_offline(), "Could not save background transition")
	_clock.time += 59
	_check(store.resume_offline() and store.offline_status()["gold"] == 0, "Partial minute minted GOLD")
	_check(store.pause_offline(), "Could not pause again")
	_clock.time += 62
	store = FaultStore.new(_catalog, path, _clock.now)
	_check(store.open_profile() and store.resume_offline() and store.offline_status()["gold"] == 4,
		"Cold resume lost unclaimed seconds")
	store.block_primary = true
	_check(not store.claim_offline() and store.gold() == 1000 and store.offline_status()["gold"] == 4,
		"Failed claim partially changed GOLD or pending time")
	store = FaultStore.new(_catalog, path, _clock.now)
	_check(store.open_profile() and store.resume_offline() and store.claim_offline()
		and store.gold() == 1004 and store.offline_status()["pending"] == 1,
		"Claim retry after restart was not atomic")
	_check(not store.claim_offline() and store.gold() == 1004, "Claim duplicated GOLD")
	_check(store.pause_offline(), "Could not pause capped fixture")
	_clock.time += 40000
	_check(store.resume_offline() and store.offline_status()["gold"] == 960, "Long gap bypassed the cap")
	_check(store.pause_offline(), "Could not persist pending full cap")
	_clock.time += 14400
	_check(store.resume_offline() and store.offline_status()["gold"] == 960,
		"Multiple visits exceeded the shared cap")
	_check(store.pause_offline(), "Could not stage reversed clock")
	_clock.time -= 100000
	_check(store.resume_offline() and store.offline_status()["clock_reversed"]
		and store.offline_status()["gold"] == 960 and store.claim_offline()
		and store.gold() == 1964, "Clock rollback invalidated a legitimate pending reward")
	_check(store.pause_offline(), "Could not save before restoring clock")
	_clock.time += 100000
	_check(store.resume_offline() and store.offline_status()["gold"] == 0, "Clock catch-up minted GOLD")


func _test_transactions(path: String) -> void:
	var store := FaultStore.new(_catalog, path, _clock.now)
	if not _check(store.open_profile(), "Could not start transaction profile"):
		return
	var card_id: String = store.club.card_ids()[0]
	var starter_count := store.club.card_ids().size()
	var picks := PackedStringArray(["test-cinder-01"])
	var five := PackedStringArray(["test-cinder-01", "test-cinder-01", "test-cinder-01",
		"test-cinder-01", "test-cinder-01"])
	_check(not store.recruit("insufficient", five) and store.gold() == 1000
		and store.club.card_ids().size() == starter_count, "Over-budget pack was accepted")
	store.block_primary = true
	_check(not store.record_result(_result("win", 4, 1), [card_id]) and store.gold() == 1000
		and store.club.find_card(card_id).experience == 0
		and store.snapshot()["matches"]["completed"] == 0, "Failed match partially applied")
	store = FaultStore.new(_catalog, path, _clock.now)
	_check(store.open_profile() and store.gold() == 1150 and store.club.find_card(card_id).experience == 20
		and store.snapshot()["matches"]["completed"] == 1, "Match journal did not recover")
	_check(store.record_result(_result("win", 4, 1), [card_id]) and store.gold() == 1150,
		"Match ID duplicated GOLD")
	_check(store.record_result(_result("loss", 1, 3)) and store.record_result(_result("draw", 3, 3))
		and store.gold() == 1325, "Loss or draw GOLD was incorrect")
	_check(store.record_result(_result("win-2", 4, 1)) and store.record_result(_result("loss-2", 1, 3))
		and store.gold() == 1550, "Could not fund the five-card fixture")
	store.block_primary = true
	var xp := store.club.find_card(card_id).experience
	_check(not store.train_card(card_id) and store.club.find_card(card_id).experience == xp
		and store.gold() == 1550, "Failed training partially applied")
	_check(not store.recruit("five", five) and store.club.card_ids().size() == starter_count
		and store.gold() == 1550 and store.has_pending_recruitment(), "Five-card transaction partially applied")
	store = FaultStore.new(_catalog, path, _clock.now)
	_check(store.open_profile() and store.gold() == 50 and store.club.card_ids().size() == starter_count + 5
		and not store.has_pending_recruitment(), "Restart did not recover the original five-card draw")
	_check(store.recruit("five", five) and store.gold() == 50
		and not store.recruit("one", picks) and not store.train_card(card_id), "Duplicate or low funds check failed")
	_check(store.record_result(_result("win-3", 4, 1)) and store.train_card(card_id)
		and store.gold() == 100 and store.club.find_card(card_id).experience == xp + 30,
		"Paid training did not commit XP and cost")
	var wallet: Dictionary = store.snapshot()["extensions"]["currency"]
	_check(wallet["gold"] == wallet["earned"] - wallet["spent"] and wallet["spent"] == 1600,
		"GOLD ledger did not match the balance")


func _test_migration(path: String) -> void:
	var store := Store.new(_catalog, path, _clock.now)
	if not _check(store.open_profile() and store.set_default_tactic("contact"), "Could not stage migration"):
		return
	var id: String = store.club.card_ids()[0]
	_check(store.record_result(_result("legacy-win", 2, 1), [id]), "Could not stage legacy result")
	var old := store.snapshot()
	old["extensions"]["currency"] = {}
	old["extensions"].erase("offline")
	for filename in ["profile.json", "profile.backup.json"]:
		var file := FileAccess.open(path.path_join(filename), FileAccess.WRITE)
		file.store_string(JSON.stringify(old))
		file.close()
	_clock.time += 86400
	for attempt in 2:
		store = Store.new(_catalog, path, _clock.now)
		_check(store.open_profile() and store.resume_offline() and store.gold() == 1000
			and store.offline_status()["gold"] == 0 and store.default_tactic() == "contact"
			and store.snapshot()["matches"]["wins"] == 1 and store.club.find_card(id).experience == 20,
			"Migration lost prior data or backdated rewards")


func _result(id: String, scored: int, conceded: int) -> Dictionary:
	return {"match_id": id, "opponent": "Away Club", "runs_for": scored, "runs_against": conceded,
		"result": "DRAW" if scored == conceded else ("WIN" if scored > conceded else "LOSS")}


func _check(ok: bool, message: String) -> bool:
	if not ok:
		printerr(message)
		_failures += 1
	return ok
