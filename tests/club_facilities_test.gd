extends SceneTree
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const F = preload("res://scripts/domain/club_facilities.gd")
class FailedStore extends Store:
	var blocked := false
	func _rename(from: String, to: String) -> Error:
		if blocked and to.ends_with("/profile.json"):
			return ERR_CANT_CREATE
		return super._rename(from, to)
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)
func _initialize() -> void:
	var catalog := Catalog.new()
	if not catalog.load_files():
		quit(1)
		return
	var directory := "user://facilities-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var store := FailedStore.new(catalog, directory)
	if not store.open_profile():
		quit(1)
		return
	var gold := store.gold()
	check(F.valid(store.facilities_snapshot()), "default facilities")
	check(F.cost(1) == 300 and F.cost(20) == 0, "cost boundaries")
	var maxed := F.defaults()
	for key in maxed:
		maxed[key] = 20
	check(F.adjusted(100, maxed, "office") == 157, "office bonus")
	check(F.adjusted(100, maxed, "scout") == 81, "scout discount")
	check(F.adjusted(100, maxed, "batting") == 138, "training bonus")
	check(F.adjusted(100, maxed, "pitching") == 138, "pitcher bonus")
	check(F.adjusted(100, maxed, "workshop") == 81, "workshop discount")
	check(F.adjusted(100, maxed, "stadium") == 138, "stadium bonus")
	maxed["office"] = 21
	check(not F.valid(maxed), "invalid level")
	store.blocked = true
	check(not store.upgrade_facility("scout", 1), "failed save")
	check(store.gold() == gold and store.facilities_snapshot()["scout"] == 1, "rollback")
	store.blocked = false
	check(store.upgrade_facility("scout", 1), "upgrade")
	check(store.gold() == gold - 300, "payment")
	check(not store.upgrade_facility("scout", 1), "stale request rejected")
	check(store.facility_recruit_cost(1) == roundi(store.economy.recruit_cost(1) * 0.99), "discount")
	var reopened := Store.new(catalog, directory)
	check(reopened.open_profile(), "reopen")
	check(reopened.facilities_snapshot()["scout"] == 2 and reopened.gold() == gold - 300, "persisted upgrade")
	print("Facility failures: ", failures)
	quit(0 if failures == 0 else 1)
