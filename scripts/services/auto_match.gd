extends RefCounted
## Orchestrates draws and rules. The caller owns scheduling and presentation.

const Match = preload("res://scripts/domain/match_state.gd")
const Growth = preload("res://scripts/domain/player_growth.gd")
const Club = preload("res://scripts/domain/club.gd")
const EngineModel = preload("res://scripts/domain/plate_appearance_engine.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")

enum Phase { IDLE, READY, AUTO, PAUSED, FINAL, ERROR }

const HISTORY_LIMIT := 8
const TICK_SECONDS := 0.7

var phase: Phase = Phase.IDLE
var error_text := ""
var plate_appearances := 0
var match_seed: int
var speed := 1
var _growth: Growth
var _limit := 0
var _engine := EngineModel.new()
var _match := Match.new()
var _rng := RandomNumberGenerator.new()
var _players: Dictionary = {}
var _outcomes: Dictionary = {}
var _events: Array[Dictionary] = []


func _init(growth: Growth = null) -> void:
	_growth = growth


func start_match(home: Club, away: Club, catalog: Catalog, rules: Variant,
		probabilities: Variant, schema: Variant, fixed_seed: Variant = null) -> bool:
	if is_active():
		return false
	plate_appearances = 0
	_events.clear()
	_outcomes = {Match.TeamSide.AWAY: {}, Match.TeamSide.HOME: {}}
	_players.clear()
	error_text = ""
	_match = Match.new()
	var defaults: Variant = rules.get("test_defaults") if rules is Dictionary else null
	var limit: Variant = defaults.get("max_plate_appearances") if defaults is Dictionary else null
	if (limit is not int and limit is not float) or limit < 1 or limit > 10000 or limit != floor(limit):
		return _fail("Invalid plate appearance safety limit.")
	if fixed_seed != null and fixed_seed is not int:
		return _fail("Invalid match seed.")
	if catalog == null or not _match.configure_rules(rules):
		return _fail("Invalid match configuration.")
	if not _engine.configure(probabilities, schema):
		return _fail(_engine.last_error)

	var entropy := Crypto.new().generate_random_bytes(16)
	if entropy.size() != 16:
		return _fail("Could not generate a match ID.")
	if not _match.start(entropy.hex_encode(), away, home):
		return _fail("Both clubs need a valid starting lineup.")
	for side in [Match.TeamSide.AWAY, Match.TeamSide.HOME]:
		var participants: Dictionary = _match.team_state(side)["participants"]
		for card_id in participants:
			var player := catalog.find_player(participants[card_id]["player_id"])
			if player.is_empty():
				return _fail("A lineup player is missing from the catalog.")
			if _growth != null:
				player["skills"] = _growth.effective_skills(player, participants[card_id]["level"])
			_players[card_id] = player

	_limit = int(limit)
	var next_seed := entropy.decode_s64(0) if fixed_seed == null else int(fixed_seed)
	if fixed_seed == null and next_seed == match_seed:
		next_seed ^= 1
	match_seed = next_seed
	_rng.seed = match_seed
	phase = Phase.READY
	return true


func is_active() -> bool:
	return phase in [Phase.READY, Phase.AUTO, Phase.PAUSED]


func auto_play() -> bool:
	if phase != Phase.READY:
		return false
	phase = Phase.AUTO
	return true


func pause() -> bool:
	if phase != Phase.AUTO:
		return false
	phase = Phase.PAUSED
	return true


func resume() -> bool:
	if phase != Phase.PAUSED:
		return false
	phase = Phase.AUTO
	return true


func set_speed(multiplier: int) -> bool:
	if multiplier not in [1, 2, 4]:
		return false
	speed = multiplier
	return true


func tick_seconds() -> float:
	return TICK_SECONDS / speed


func next_at_bat() -> bool:
	return (phase == Phase.READY or phase == Phase.PAUSED) and _advance()


func tick() -> bool:
	return phase == Phase.AUTO and _advance()


func finish_match() -> bool:
	while is_active():
		if not _advance():
			break
	return phase == Phase.FINAL


func state() -> Dictionary:
	return _match.state()


func team_state(side: int) -> Dictionary:
	return _match.team_state(side)


func score(side: int) -> int:
	return _match.score(side)


func player_name(card_id: String) -> String:
	var player: Dictionary = _players.get(card_id, {})
	return player.get("name", "—")


func completed_home_participants() -> PackedStringArray:
	var ids := PackedStringArray()
	if phase != Phase.FINAL:
		return ids
	var home := team_state(Match.TeamSide.HOME)
	for id in home["batting_order"]:
		if home["records"][id]["plate_appearances"] > 0:
			ids.append(id)
	var pitcher: String = home["pitcher_id"]
	if home["records"][pitcher]["batters_faced"] > 0:
		ids.append(pitcher)
	return ids


func player_skills(card_id: String) -> Dictionary:
	var player: Dictionary = _players.get(card_id, {})
	return player.get("skills", {}).duplicate()


func outcome_counts(side: int) -> Dictionary:
	var counts: Dictionary = _outcomes.get(side, {})
	return counts.duplicate()


func recent_events() -> Array[Dictionary]:
	return _events.duplicate(true)


func result() -> String:
	if phase != Phase.FINAL:
		return ""
	var home := score(Match.TeamSide.HOME)
	var away := score(Match.TeamSide.AWAY)
	if home == away:
		return "DRAW"
	return "WIN" if home > away else "LOSS"


func _advance() -> bool:
	if plate_appearances >= _limit:
		return _fail("Safety limit reached. Match ended without a result.")
	var before := _match.state()
	var batter: Dictionary = _players[before["batter_id"]]
	var pitcher: Dictionary = _players[before["pitcher_id"]]
	var runners := 0
	for card in before["bases"]:
		runners += int(not card.is_empty())
	var distribution := _engine.probabilities(batter["skills"], pitcher["skills"], before["outs"], runners)
	if distribution.is_empty():
		return _fail(_engine.last_error)
	var side := _match.batting_side()
	var outcome := _engine.sample(distribution, _rng)
	var event := _match.apply_plate_appearance(outcome)
	if event.is_empty():
		return _fail("The rules engine rejected the plate appearance.")

	plate_appearances += 1
	_outcomes[side][outcome] = _outcomes[side].get(outcome, 0) + 1
	_events.push_front(event)
	if _events.size() > HISTORY_LIMIT:
		_events.pop_back()
	if _match.state()["status"] == Match.Status.FINISHED:
		phase = Phase.FINAL
	elif plate_appearances == _limit:
		return _fail("Safety limit reached. Match ended without a result.")
	return true


func _fail(message: String) -> bool:
	error_text = message
	phase = Phase.ERROR
	return false
