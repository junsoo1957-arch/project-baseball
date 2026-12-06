extends SceneTree

const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Session = preload("res://scripts/services/league_session.gd")
const Season = preload("res://scripts/domain/league_season.gd")

class FailingStore extends Store:
	var fail_save := false

	func _rename(from: String, to: String) -> Error:
		if fail_save and to.ends_with("/profile.json"):
			return ERR_CANT_CREATE
		return super._rename(from, to)

var failures := 0
var completed := 0
var last_frame := 0
var peak_frame := 0
var started := 0
var stop_after := 0
var last_report := 0
var peak_save := 0
var peak_slice := 0


func _initialize() -> void:
	run.call_deferred()


func require(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		printerr(reason)


func run() -> void:
	var catalog := Catalog.new()
	var resume_path := OS.get_environment("PB_SERIES_RESUME_USER_DIR")
	var path := resume_path if not resume_path.is_empty() else "user://league-series-" + Crypto.new().generate_random_bytes(6).hex_encode()
	if not catalog.load_files():
		quit(1)
		return
	var store := FailingStore.new(catalog, path)
	var session := Session.new()
	if not store.open_profile() or not session.open(store, catalog):
		printerr(session.last_error)
		quit(1)
		return
	started = Time.get_ticks_msec()
	last_frame = Time.get_ticks_usec()
	process_frame.connect(_observe_frame)
	var long_run := "--stress" in OS.get_cmdline_user_args()

	# A stop raised by the main loop during a fixture must commit that fixture only.
	var armed := [true]
	var stop := [false]
	var seen := [""]
	var stopper := func():
		if armed[0] and not session.active_fixture.is_empty():
			seen[0] = session.active_fixture["id"]
			stop[0] = true
	process_frame.connect(stopper)
	var first := await session.run_seasons(5, self, true, func(): return stop[0])
	process_frame.disconnect(stopper)
	require(first["games"] == 1 and store.league_snapshot()["results"].has(seen[0]), "Series stopped at the in-flight fixture")
	var snapshot := JSON.stringify(store.snapshot())
	store.fail_save = true
	var failed := await session.run_seasons(5, self, true, func(): return false)
	store.fail_save = false
	require(failed["games"] == 0 and not session.last_error.is_empty() and JSON.stringify(store.snapshot()) == snapshot,
		"Failed checkpoint rolled back results, XP, and gold")

	var earlier_seasons := store.league_history().size()
	var gold_before := store.gold()
	var xp_before := _xp(store)
	var existing_gold := int(session.season_summary().get("match_gold", 0))
	var existing_xp := int(session.season_summary().get("xp", 0))
	stop_after = 101 - earlier_seasons if long_run else 1
	var limit := Session.UNLIMITED if long_run else 1
	var totals := await session.run_seasons(limit, self, true, func(): return completed >= stop_after if long_run else false,
		_checkpoint.bind(session, store, long_run))
	require(totals["seasons"] == stop_after and session.season.is_complete(), "Completed requested seasons, then stopped before rollover")
	require(store.league_history().size() == earlier_seasons + stop_after - 1, "Each prior season archived once")
	require(store.gold() - gold_before + existing_gold == totals["gold"], "League ledger accounted for match and season GOLD")
	require(_xp(store) - xp_before + existing_xp == totals["xp"], "Participant XP exactly matched series totals")
	var balance := store.gold()
	require(store.save_league(session.season, true) and store.gold() == balance, "Repeat-save did not reissue a payout")
	var reopened := Store.new(catalog, path)
	# Compare the same JSON representation. The in-memory archive has ints;
	# the JSON parser produces floats for whole numbers.
	var expected_history: Variant = JSON.parse_string(JSON.stringify(store.league_history()))
	require(reopened.open_profile() and reopened.gold() == balance and reopened.league_history() == expected_history,
		"Reopen preserved archive, current season and ledger")
	require(reopened.snapshot()["matches"]["completed"] == store.snapshot()["matches"]["completed"], "Match totals persisted")
	if resume_path.is_empty():
		for file in DirAccess.get_files_at(path):
			DirAccess.remove_absolute(path.path_join(file))
		DirAccess.remove_absolute(path)
	print("PB-SYSTEM-003 totals=", totals, " elapsed_ms=", Time.get_ticks_msec() - started, " failures=", failures)
	quit(int(failures > 0))


func _xp(store: Store) -> int:
	var total := 0
	for card in store.snapshot()["club"]["cards"]:
		total += int(card["experience"])
	return total


func _observe_frame() -> void:
	var now := Time.get_ticks_usec()
	peak_frame = maxi(peak_frame, now - last_frame)
	last_frame = now


func _checkpoint(progress: Dictionary, session: Session, store: Store, long_run: bool) -> void:
	completed = int(progress["seasons"])
	peak_save = maxi(peak_save, session.last_save_usec)
	peak_slice = maxi(peak_slice, session.last_slice_usec)
	if completed == 0 or completed == last_report or (long_run and completed != 1 and completed % 10 != 0 and completed != stop_after):
		return
	last_report = completed
	print("season=", completed, " games=", progress["games"], " gold=", store.gold(),
		" elapsed_ms=", Time.get_ticks_msec() - started, " objects=", Performance.get_monitor(Performance.OBJECT_COUNT), " nodes=", Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		" max_frame_gap_usec=", peak_frame, " max_save_usec=", peak_save,
		" max_slice_usec=", peak_slice)
	peak_frame = 0
	peak_save = 0
	peak_slice = 0
