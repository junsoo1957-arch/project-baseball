extends RefCounted
## Stage league changes on a clone, publish only after ProfileStore commits.
const Season = preload("res://scripts/domain/league_season.gd")
const Runner = preload("res://scripts/services/league_runner.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
var season: Season
var last_error := ""
var _advancing := false
var last_save_usec := 0
var last_slice_usec := 0
var active_fixture: Dictionary = {}
var _store: Store
var _catalog: Catalog
var _rules: Dictionary
var _probabilities: Dictionary
var _schema: Dictionary

func open(store: Store, catalog: Catalog) -> bool:
	last_error = ""
	if store == null or store.club == null or catalog == null:
		return _fail("Profile unavailable.")
	_store = store
	_catalog = catalog
	var rules: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/config/match_config.json"))
	var probs: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/config/plate_appearance_config.json"))
	var schema: Variant = JSON.parse_string(FileAccess.get_file_as_string(Catalog.TEST_SCHEMA))
	if rules is not Dictionary or probs is not Dictionary or schema is not Dictionary:
		return _fail("League configuration unavailable.")
	_rules = rules
	_probabilities = probs
	_schema = schema
	var saved := store.league_snapshot()
	var candidate := Season.new()
	if saved.is_empty():
		candidate = Runner.new_default_season(store.club.club_id + ":season-1", store.club)
		if candidate == null:
			return _fail("Could not create season.")
	else:
		if not candidate.restore(saved):
			return _fail("Could not restore season.")
	if _runner(candidate) == null:
		return false
	if (saved.is_empty() or (candidate.is_complete() and store.league_reward().is_empty())) and not store.save_league(candidate):
		return _fail(store.status)
	season = candidate
	return true

const UNLIMITED := -1
const FAST_ROUNDS_PER_SAVE := 5
var series_running := false


func season_summary() -> Dictionary:
	return _store.league_season_summary(season)


func run_seasons(limit: int, tree: SceneTree, fast: bool, should_stop: Callable,
		on_progress: Callable = Callable()) -> Dictionary:
	if _advancing or series_running or season == null or (limit != UNLIMITED and limit <= 0):
		return {}
	series_running = true
	last_error = ""
	var progress := {"seasons": 0, "games": 0, "championships": 0, "gold": 0, "xp": 0, "level_ups": 0}
	_publish_series(progress, on_progress)
	while (limit == UNLIMITED or progress["seasons"] < limit) and not should_stop.call():
		if season.is_complete():
			if not _restart():
				break
			_publish_series(progress, on_progress)
		last_save_usec = 0
		last_slice_usec = 0
		var batch := FAST_ROUNDS_PER_SAVE if fast else 1
		var games := await _stage_cooperative(true, tree, should_stop, batch)
		if games.is_empty():
			if last_error.is_empty() and not should_stop.call():
				_fail("No league games were saved.")
			break
		progress["games"] += games.size()
		if season.is_complete():
			var receipt := reward_receipt()
			var summary := season_summary()
			progress["seasons"] += 1
			progress["championships"] += int(receipt.get("rank", 0) == 1)
			progress["gold"] += int(receipt.get("gold", 0)) + int(summary.get("match_gold", 0))
			progress["xp"] += int(summary.get("xp", 0))
			progress["level_ups"] += int(summary.get("level_ups", 0))
		_publish_series(progress, on_progress)
	series_running = false
	return progress


func _publish_series(progress: Dictionary, callback: Callable) -> void:
	if callback.is_valid():
		callback.call(progress.duplicate())


func history(limit := 0) -> Array:
	return _store.league_history(limit) if _store != null else []

func restart() -> bool:
	if series_running:
		return false
	return _restart()


func _restart() -> bool:
	last_error = ""
	if _advancing or _store == null or season == null or not season.is_complete():
		return _fail("Complete the season first.")
	if not _store.start_next_league():
		return _fail(_store.status)
	return open(_store, _catalog)

func reward_receipt() -> Dictionary:
	return _store.league_reward() if _store != null else {}

func _runner(candidate: Season) -> Runner:
	var runner := Runner.new()
	if not runner.setup(candidate, _store.club, _catalog, _rules, _probabilities, _schema, _store.growth, _store.tactics, _store.default_tactic()):
		_fail(runner.last_error)
		return null
	return runner

func advance(round_only: bool) -> Array:
	if _advancing or series_running:
		return []
	last_error = ""
	if season == null or season.is_complete():
		return []
	var candidate := Season.new()
	if not candidate.restore(season.export_data()):
		_fail("Could not stage season.")
		return []
	var runner := _runner(candidate)
	if runner == null:
		return []
	var completed: Array = []
	if round_only:
		completed = runner.play_day()
	else:
		var result := runner.play_next()
		if not result.is_empty():
			completed.append(result)
	if not runner.last_error.is_empty():
		_fail(runner.last_error)
		return []
	if completed.is_empty():
		return []
	if not _store.save_league(candidate, true):
		_fail(_store.status)
		return []
	season = candidate
	return completed

# UI-only cooperative advance. Stage all games and save once, as in advance().
func advance_cooperative(round_only: bool, tree: SceneTree, should_stop: Callable = Callable()) -> Array:
	if _advancing or series_running:
		return []
	_advancing = true
	last_save_usec = 0
	last_slice_usec = 0
	var completed := await _stage_cooperative(round_only, tree, should_stop)
	_advancing = false
	return completed


func _stage_cooperative(round_only: bool, tree: SceneTree, should_stop: Callable, round_limit := 1) -> Array:
	last_error = ""
	if season == null or season.is_complete():
		return []
	var candidate := Season.new()
	if not candidate.restore(season.export_data()):
		_fail("Could not stage season.")
		return []
	var runner := _runner(candidate)
	if runner == null:
		return []
	var completed: Array = []
	var first := candidate.next_fixture()
	if first.is_empty():
		return []
	var last_day := int(first["day"]) + round_limit - 1
	while true:
		var fixture := candidate.next_fixture()
		if fixture.is_empty() or fixture["day"] > last_day:
			break
		# Yield between matches as well as during a long simulation.
		await tree.process_frame
		if should_stop.is_valid() and should_stop.call():
			break
		active_fixture = fixture
		var result := await runner.play_next_cooperative(tree)
		active_fixture = {}
		last_slice_usec = maxi(last_slice_usec, runner.last_slice_usec)
		if result.is_empty():
			break
		completed.append(result)
		if not round_only:
			break
	if not runner.last_error.is_empty():
		_fail(runner.last_error)
		return []
	if completed.is_empty():
		return []
	await tree.process_frame
	var save_started := Time.get_ticks_usec()
	var saved := _store.save_league(candidate, true)
	last_save_usec = Time.get_ticks_usec() - save_started
	if not saved:
		_fail(_store.status)
		return []
	season = candidate
	return completed

func _fail(message: String) -> bool:
	last_error = message
	return false
