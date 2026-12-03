extends SceneTree
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)

func _initialize() -> void:
	var catalog := Catalog.new()
	if not catalog.load_files() or not catalog.enable_signatures():
		quit(1)
		return
	var directory := "user://profile-dev/test-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var store := Store.new(catalog, directory)
	if not store.open_profile():
		quit(1)
		return
	var gold := store.gold()
	var count := store.club.card_ids().size()
	check(store.dev_grant_gold() and store.gold() == gold + 1000000, "debug gold")
	check(store.dev_grant_signatures() and store.club.card_ids().size() == count + 6, "debug cards")
	check(store.dev_grant_signatures() and store.club.card_ids().size() == count + 6, "no duplicate grant")
	var reopened := Store.new(catalog, directory)
	check(reopened.open_profile(), "reload")
	check(reopened.gold() == gold + 1000000 and reopened.club.card_ids().size() == count + 6, "saved grants")
	var normal := Store.new(catalog)
	check(not normal.dev_allowed() and not normal.dev_grant_gold() and not normal.dev_grant_signatures(), "normal profile blocked")
	var absolute := ProjectSettings.globalize_path(directory)
	for name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute)
	quit(0 if failures == 0 else 1)
