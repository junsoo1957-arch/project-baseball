extends SceneTree

const Tactics = preload("res://scripts/domain/offense_tactics.gd")
const EngineModel = preload("res://scripts/domain/plate_appearance_engine.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Auto = preload("res://scripts/services/auto_match.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const HOME = Match.TeamSide.HOME
const AWAY = Match.TeamSide.AWAY
const PREFIX := "user://test-tactics-"

class FailedStore extends Store:
	var block := false

	func _rename(from: String, to: String) -> Error:
		return ERR_CANT_CREATE if block and to.ends_with("/profile.json") else super._rename(from, to)

var _catalog := Catalog.new()
var _tactics := Tactics.new()
var _rules: Dictionary
var _probabilities: Dictionary
var _schema: Dictionary
var _failures := 0


func _initialize() -> void:
	if not _catalog.load_files() or not _tactics.configure(_json(Tactics.CONFIG)):
		printerr("Could not initialize tactics fixtures.")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--restore" and args[1].begins_with(PREFIX):
		var store := Store.new(_catalog, args[1])
		quit(0 if store.open_profile() and store.default_tactic() == "contact" else 1)
		return
	_rules = _json("res://data/config/match_config.json")
	_probabilities = _json("res://data/config/plate_appearance_config.json")
	_schema = _json(Catalog.TEST_SCHEMA)
	_test_weights()
	_test_match()
	_test_save()
	if _failures == 0:
		print("Tactic probabilities, snapshots, paused changes and persistent defaults passed.")
	quit(1 if _failures else 0)


func _test_weights() -> void:
	var engine := EngineModel.new()
	_check(engine.configure(_probabilities, _schema), "Invalid engine fixtures.")
	for stat in [1, 50, 100]:
		var base := engine.probabilities({"contact": stat, "power": stat, "discipline": stat},
			{"velocity": 101 - stat, "control": 101 - stat, "stamina": stat}, 2, 3)
		var contact := _tactics.apply(base, "contact")
		var power := _tactics.apply(base, "power")
		_check(_tactics.apply(base, "balanced") == base, "Balanced altered baseline odds.")
		_check(contact["single"] > base["single"] and contact["strikeout"] < base["strikeout"]
			and contact["home_run"] < base["home_run"] and _extra(contact) < _extra(base),
			"Contact direction failed.")
		_check(power["home_run"] > base["home_run"] and power["strikeout"] > base["strikeout"]
			and power["single"] < base["single"] and _extra(power) > _extra(base), "Power direction failed.")
		for distribution in [contact, power]:
			var sum := 0.0
			for value in distribution.values():
				_check(value >= 0.0 and is_finite(value), "Invalid adjusted odds.")
				sum += value
			_check(absf(sum - 1.0) < 0.000000001, "Adjusted outcomes did not sum to one.")
	var bad := _json(Tactics.CONFIG)
	bad["test_defaults"]["multipliers"]["balanced"]["out"] = 1.01
	_check(not Tactics.new().configure(bad), "Modified balanced setting accepted.")
	bad = _json(Tactics.CONFIG)
	bad["test_defaults"]["multipliers"]["power"]["out"] = -1
	_check(not Tactics.new().configure(bad) and _tactics.apply({"out":1}, "unknown").is_empty(),
		"Invalid profile or multiplier accepted.")


func _test_match() -> void:
	var home := Loader.load_club(_catalog)
	var away := Loader.load_club(_catalog)
	away.club_id = "opponent"
	var baseline := Auto.new()
	var balanced := Auto.new(null, _tactics)
	_check(baseline.start_match(home, away, _catalog, _rules, _probabilities, _schema, 13013)
		and balanced.start_match(home, away, _catalog, _rules, _probabilities, _schema, 13013)
		and baseline.finish_match() and balanced.finish_match()
		and baseline.team_state(HOME) == balanced.team_state(HOME)
		and baseline.team_state(AWAY) == balanced.team_state(AWAY)
		and baseline.recent_events() == balanced.recent_events(), "Balanced changed a fixed-seed match.")

	var game := Auto.new(null, _tactics, "contact", "power")
	var mirror := Auto.new(null, _tactics, "balanced", "power")
	_check(game.start_match(home, away, _catalog, _rules, _probabilities, _schema, 13013)
		and mirror.start_match(home, away, _catalog, _rules, _probabilities, _schema, 13013)
		and game.current_probabilities() == mirror.current_probabilities(), "Home tactic affected away batting.")
	_check(game.auto_play() and game.tick() and not game.change_tactics(HOME, "power")
		and game.pause(), "Pause-only gate failed.")
	var before := game.state()
	var recorded := game.recent_events()
	var odds := game.current_probabilities()
	_check(game.change_tactics(HOME, "power") and game.state() == before
		and game.recent_events()[1] == recorded[0] and game.current_probabilities() == odds
		and game.team_tactics(AWAY) == {"start":"power","active":"power","changes":0}
		and game.team_tactics(HOME) == {"start":"contact","active":"power","changes":1},
		"Change modified past results or away tactic.")
	# Advance to home batting with the same away tactic and verify active home adjustment.
	_check(game.resume() and mirror.auto_play(), "Auto resume failed.")
	while game.is_active() and game.state()["half"] == Match.Half.TOP:
		game.tick()
	while mirror.is_active() and mirror.state()["half"] == Match.Half.TOP:
		mirror.tick()
	_check(game.team_state(AWAY) == mirror.team_state(AWAY)
		and game.current_probabilities() != mirror.current_probabilities(), "Next attacking side did not use its tactic.")
	_check(game.finish_match() and mirror.finish_match(), "Quick finish failed with tactics.")


func _test_save() -> void:
	var directory := PREFIX + Crypto.new().generate_random_bytes(8).hex_encode()
	var store := FailedStore.new(_catalog, directory)
	if not store.open_profile():
		_check(false, "Could not create a test save.")
		return
	var first := store.snapshot()
	_check(first["extensions"]["tactics"].is_empty() and store.default_tactic() == "balanced",
		"Old save did not default to balanced.")
	_check(store.set_default_tactic("contact") and not store.set_default_tactic("unknown"), "Tactic save failed.")
	store.block = true
	_check(not store.set_default_tactic("power") and store.default_tactic() == "contact",
		"Failed write changed the selected tactic.")
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path",
		ProjectSettings.globalize_path("res://"), "--script", "res://tests/tactics_test.gd",
		"--", "--restore", directory], output, true)
	_check(code == 0, "Fresh process did not restore tactics.")
	var restored := Store.new(_catalog, directory)
	_check(restored.open_profile() and restored.club.card_ids() == store.club.card_ids()
		and restored.snapshot()["matches"]["completed"] == 0, "Cards or records changed.")
	var path := ProjectSettings.globalize_path(directory)
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)


func _extra(odds: Dictionary) -> float:
	return odds["double"] + odds["triple"] + odds["home_run"]


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
