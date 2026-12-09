extends SceneTree
## PB-INTEGRATION-007: a Build 26 save (tests/fixtures/build26, made by tests/build26_save_fixture.gd on
## 422b6d05) opens on this build as an update install: club, cards (instance ids and player ids), gold, tactic,
## match records, league reward, equipment and settings read back unchanged; replaying a paid league season or
## claiming offline again pays nothing twice; a save round trip keeps the data; a broken primary file recovers
## from the Build 26 backup; vibration off in the saved settings silences batting haptics.

const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Season = preload("res://scripts/domain/league_season.gd")
const Codec = preload("res://scripts/infrastructure/profile_codec.gd")
const FIXTURE := "res://tests/fixtures/build26/"
const SETTINGS := "user://presentation.cfg"

var failures := 0
var expected: Dictionary


class Clock:
	var time := 0

	func now() -> int:
		return time


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", label)


func _initialize() -> void:
	expected = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE + "expected.json"))
	var catalog := Catalog.new()
	if not catalog.load_files() or expected.is_empty():
		printerr("setup failed")
		quit(1)
		return
	var clock := Clock.new()
	clock.time = int(expected["clock"])
	var directory := _copy_fixture()
	var store := Store.new(catalog, directory, clock.now)
	check(store.open_profile() and store.resume_offline(), "Build 26 profile opens: " + store.status)
	check(Codec.valid_profile(store.snapshot()), "profile valid under Build 27 codec")
	_compare(store, "opened")
	# No reward twice: the paid season saved again, and the offline reward claimed again at the same time.
	var season := Season.new()
	check(season.restore(store.league_snapshot()) and season.is_complete(), "saved season restores complete")
	var gold := store.gold()
	store.save_league(season)
	check(store.gold() == gold and store.league_reward() == expected["league_reward"], "league reward not paid twice")
	store.claim_offline()
	check(store.gold() == gold, "offline reward not paid twice (%d -> %d)" % [gold, store.gold()])
	# Round trip on the new build, then reopen.
	check(store.save_now(), "save on Build 27")
	var reopened := Store.new(catalog, directory, clock.now)
	check(reopened.open_profile() and reopened.resume_offline(), "reopen after Build 27 save")
	_compare(reopened, "reopened")
	# A broken primary file recovers from the Build 26 backup without losing the club or its cards.
	var broken := _copy_fixture()
	var file := FileAccess.open(broken.path_join("profile.json"), FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	var recovered := Store.new(catalog, broken, clock.now)
	check(recovered.open_profile() and recovered.status.begins_with("Recovered"), "backup recovery: " + recovered.status)
	check(recovered.club != null and recovered.club.club_id == expected["club_id"], "recovered club id")
	check(recovered.club != null and recovered.club.card_ids().size() >= 13, "recovered cards")
	await _settings()
	_remove(directory)
	_remove(broken)
	print("BUILD26_SAVE cards=%d gold=%d failures=%d" % [expected["cards"].size(), int(expected["gold"]), failures])
	quit(1 if failures > 0 else 0)


func _compare(store: Store, label: String) -> void:
	check(store.club.club_id == expected["club_id"], label + " club id")
	check(store.gold() == int(expected["gold"]), "%s gold %d" % [label, store.gold()])
	check(store.default_tactic() == expected["tactic"], label + " tactic")
	check(store.league_reward() == expected["league_reward"], label + " league reward")
	check(store.equipment_snapshot().get("items", []).size() == int(expected["equipment"]), label + " equipment")
	check(store.league_history().size() == int(expected["history"]), label + " league history")
	check(store.snapshot().get("matches", {}) == expected["matches"], label + " match records")
	var ids := store.club.card_ids()
	check(ids.size() == expected["cards"].size(), "%s card count %d" % [label, ids.size()])
	for id in expected["cards"]:
		var card = store.club.find_card(id)
		var want: Dictionary = expected["cards"][id]
		check(card != null and card.player_id == want["player_id"] and card.level == int(want["level"])
			and card.experience == int(want["experience"]), "%s card %s" % [label, id])


func _settings() -> void:
	var presentation = root.get_node_or_null("Presentation")
	check(presentation != null, "Presentation autoload")
	if presentation == null:
		return
	while presentation.haptics == null:
		await process_frame
	var had := FileAccess.file_exists(SETTINGS)
	var saved := FileAccess.get_file_as_bytes(SETTINGS) if had else PackedByteArray()
	DirAccess.copy_absolute(ProjectSettings.globalize_path(FIXTURE + "presentation.cfg"), ProjectSettings.globalize_path(SETTINGS))
	presentation.load_options()
	check(presentation.options == {"sound": true, "vibration": false, "shake": true, "effects": true},
		"Build 26 settings read: %s" % [presentation.options])
	check(presentation.haptic("homerun", "direct", "b26-1") == 0, "vibration off: no haptics")
	presentation.options["vibration"] = true
	check(presentation.haptic("hit", "direct", "b26-2") > 0, "vibration on: direct haptics")
	check(presentation.haptic("hit", "direct", "b26-2") == 0, "one play per event id")
	check(presentation.haptic("homerun", "auto", "b26-3") == 0, "auto matches never vibrate")
	if had:
		var file := FileAccess.open(SETTINGS, FileAccess.WRITE)
		file.store_buffer(saved)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	presentation.load_options()


func _copy_fixture() -> String:
	var directory := "user://build26-save-" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	for name in ["profile.json", "profile.backup.json"]:
		var bytes := FileAccess.get_file_as_bytes(FIXTURE + name)
		var file := FileAccess.open(directory.path_join(name), FileAccess.WRITE)
		file.store_buffer(bytes)
		file.close()
	return directory


func _remove(directory: String) -> void:
	var path := ProjectSettings.globalize_path(directory)
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)
