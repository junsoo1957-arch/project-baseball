extends SceneTree
## PB-INTEGRATION-007: writes a played-in profile with the save code of the build it runs on, for the update-install
## check (tests/build26_save_test.gd). The committed fixture (tests/fixtures/build26) was made on Build 26
## (422b6d05ebd67e55468cad71b13a38d266d858d9) with:
##   git worktree add --detach <dir> 422b6d05ebd67e55468cad71b13a38d266d858d9
##   cp tests/build26_save_fixture.gd <dir>/tests/ && cd <dir> && godot --headless --path . --editor --import
##   godot --headless --path . --script res://tests/build26_save_fixture.gd -- --out=/abs/fixture/dir
## Fixed clock and seeds: free starter and daily packs, a recruited pack, card training, three recorded matches, a
## played and paid league season (equipment included), a claimed offline reward, a default tactic, and the
## presentation settings with vibration off. Writes profile files, presentation.cfg and expected.json (facts the
## new build must read back the same).

const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Runner = preload("res://scripts/services/league_runner.gd")
const START := 1_800_000_000


class Clock:
	var time := START

	func now() -> int:
		return time


func _initialize() -> void:
	var out := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	var catalog := Catalog.new()
	if out.is_empty() or not catalog.load_files():
		printerr("usage: -- --out=/abs/dir")
		quit(1)
		return
	var clock := Clock.new()
	var directory := "user://build-fixture-" + str(Time.get_ticks_usec())
	var store := Store.new(catalog, directory, clock.now)
	var ok := store.open_profile() and store.resume_offline()
	ok = ok and store.claim_free_recruitment("starter") and store.claim_free_recruitment("daily")
	var first: String = store.club.card_ids()[0]
	for index in 3:
		var scored: int = [5, 1, 3][index]
		var conceded: int = [2, 4, 3][index]
		ok = ok and store.record_result({"match_id": "fixture-%d" % index, "opponent": "Away Club", "runs_for": scored,
			"runs_against": conceded, "result": "DRAW" if scored == conceded else ("WIN" if scored > conceded else "LOSS")},
			[first])
	ok = ok and store.train_card(first) and store.set_default_tactic("power")
	var picks := PackedStringArray()
	for id in catalog.player_ids():
		if picks.size() < 1 and not id.begins_with("signature-"):
			picks.append(id)
	ok = ok and store.recruit("fixture-one", picks)
	var season := Runner.new_default_season("fixture-season", store.club)
	var runner := Runner.new()
	ok = ok and season != null and runner.setup(season, store.club, catalog, _json("res://data/config/match_config.json"),
		_json("res://data/config/plate_appearance_config.json"), _json(Catalog.TEST_SCHEMA))
	ok = ok and store.save_league(season)
	while ok and not season.is_complete():
		ok = not runner.play_next().is_empty()
	ok = ok and store.save_league(season)
	ok = ok and store.pause_offline()
	clock.time += 3 * 3600
	ok = ok and store.resume_offline() and store.claim_offline()
	ok = ok and store.save_now()
	if not ok:
		printerr("fixture steps failed: ", store.status)
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	var source := ProjectSettings.globalize_path(directory)
	for name in DirAccess.get_files_at(source):
		DirAccess.copy_absolute(source.path_join(name), out.path_join(name))
	var settings := ConfigFile.new()
	for key in ["sound", "vibration", "shake", "effects"]:
		settings.set_value("presentation", key, key != "vibration")
	settings.save(out.path_join("presentation.cfg"))
	var cards := {}
	for id in store.club.card_ids():
		var card = store.club.find_card(id)
		cards[id] = {"player_id": card.player_id, "level": card.level, "experience": card.experience}
	var expected := {"club_id": store.club.club_id, "gold": store.gold(), "cards": cards,
		"tactic": store.default_tactic(), "matches": store.snapshot().get("matches", {}),
		"league_reward": store.league_reward(), "equipment": store.equipment_snapshot().get("items", []).size(),
		"history": store.league_history().size(), "clock": clock.time}
	var file := FileAccess.open(out.path_join("expected.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(expected, " ", true) + "\n")
	file.close()
	for name in DirAccess.get_files_at(source):
		DirAccess.remove_absolute(source.path_join(name))
	DirAccess.remove_absolute(source)
	print("Fixture written: ", out, " cards=", cards.size(), " gold=", expected["gold"])
	quit(0)


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
