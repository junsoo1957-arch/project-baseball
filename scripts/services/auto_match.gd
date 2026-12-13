extends RefCounted
## Orchestrates draws and rules. The caller owns scheduling and presentation.

const Match = preload("res://scripts/domain/match_state.gd")
const Tactics = preload("res://scripts/domain/offense_tactics.gd")
const Growth = preload("res://scripts/domain/player_growth.gd")
const Club = preload("res://scripts/domain/club.gd")
const EngineModel = preload("res://scripts/domain/plate_appearance_engine.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const SignatureCatalog = preload("res://scripts/domain/signature_catalog.gd")
const SignatureGauge = preload("res://scripts/domain/signature_gauge.gd")
var _signature_gauge := SignatureGauge.new()
var _signature_max := 100
var _signature_armed := ""

enum Phase { IDLE, READY, AUTO, PAUSED, FINAL, ERROR }

const INTERVENTION_CONFIG := "res://data/config/match_intervention_config.json"
const MODES := ["auto", "semi_auto", "manual"]
const HISTORY_LIMIT := 8
const TICK_SECONDS := 0.7

var phase: Phase = Phase.IDLE
var error_text := ""
var plate_appearances := 0
var match_seed: int
var speed := 1
var _growth: Growth
var _tactics: Tactics
var _home_default: String
var _away_default: String
var _starting_tactics: Dictionary = {}
var _active_tactics: Dictionary = {}
var _changes: Dictionary = {}
var _limit := 0
var _engine := EngineModel.new()
var _match := Match.new()
var _rng := RandomNumberGenerator.new()
var _players: Dictionary = {}
var _outcomes: Dictionary = {}
var _events: Array[Dictionary] = []
var _mode := "auto"
var _intervention: Dictionary = {}
var _offer: Dictionary = {}
var _batting: Dictionary = {}
var _offer_count := 0
var _last_offered := -1
var _attempt := 0
var _regulation := 9
var _fast_finishing := false
var _direct_batter_id := ""


func _init(growth: Growth = null, tactics: Tactics = null,
		home_tactic: String = Tactics.DEFAULT, away_tactic: String = Tactics.DEFAULT) -> void:
	_growth = growth
	_tactics = tactics
	_home_default = home_tactic
	_away_default = away_tactic


func start_match(home: Club, away: Club, catalog: Catalog, rules: Variant,
		probabilities: Variant, schema: Variant, fixed_seed: Variant = null,
		mode: String = "auto", intervention: Variant = null, direct_batter_id := "") -> bool:
	if is_active():
		return false
	if (_tactics == null and (_home_default != Tactics.DEFAULT or _away_default != Tactics.DEFAULT)) \
			or (_tactics != null and (not _tactics.supports(_home_default) or not _tactics.supports(_away_default))):
		return _fail("Invalid team tactics.")
	if mode not in MODES or (mode != "auto" and not valid_intervention(intervention)):
		return _fail("Invalid match mode or intervention settings.")
	_mode = mode
	_intervention = {} if mode == "auto" else intervention["test_defaults"].duplicate(true)
	_offer.clear()
	_batting.clear()
	_offer_count = 0
	_last_offered = -1
	_attempt = 0
	_fast_finishing = false
	_starting_tactics = {Match.TeamSide.HOME: _home_default, Match.TeamSide.AWAY: _away_default}
	_active_tactics = _starting_tactics.duplicate()
	_changes = {Match.TeamSide.HOME: 0, Match.TeamSide.AWAY: 0}
	plate_appearances = 0
	_events.clear()
	_outcomes = {Match.TeamSide.AWAY: {}, Match.TeamSide.HOME: {}}
	_players.clear()
	_signature_gauge.reset_match()
	_signature_armed = ""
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
	if not direct_batter_id.is_empty() and (mode != "manual" or
			not direct_batter_id in _match.team_state(Match.TeamSide.HOME)["batting_order"]):
		return _fail("The selected batter is not in the home batting order.")
	_direct_batter_id = direct_batter_id
	_signature_max = int(schema["skill_max"])
	var special := SignatureCatalog.new()
	var special_loaded := false
	for side in [Match.TeamSide.AWAY, Match.TeamSide.HOME]:
		var participants: Dictionary = _match.team_state(side)["participants"]
		for card_id in participants:
			var player := catalog.find_player(participants[card_id]["player_id"])
			if player.is_empty() and str(participants[card_id]["player_id"]).begins_with("signature-"):
				if not special_loaded:
					special_loaded = special.load_files()
				if special_loaded:
					player = special.find_player(participants[card_id]["player_id"])
			if player.is_empty():
				return _fail("A lineup player is missing from the catalog.")
			_signature_gauge.register_player(card_id, player)
			if _growth != null:
				player["skills"] = _growth.effective_skills(player, participants[card_id]["level"], card_id, home.club_id if side == Match.TeamSide.HOME else away.club_id)
			_players[card_id] = player

	_regulation = int(rules["requirements"]["regulation_innings"])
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
	if phase != Phase.READY or not _batting.is_empty():
		return false
	phase = Phase.AUTO
	return true


func pause() -> bool:
	if phase != Phase.AUTO or not _batting.is_empty():
		return false
	phase = Phase.PAUSED
	return true


func resume() -> bool:
	if phase != Phase.PAUSED or not _batting.is_empty():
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
	if not prepare_fast_finish():
		return phase == Phase.FINAL
	while is_active():
		if not _advance():
			break
	return phase == Phase.FINAL


func state() -> Dictionary:
	return _match.state()


func team_state(side: int) -> Dictionary:
	return _match.team_state(side)


func stranded(side: int) -> Dictionary:
	return _match.stranded(side)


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


func signature_charge(card_id: String) -> int:
	return _signature_gauge.charge(card_id)


func signature_info(card_id: String) -> Dictionary:
	return _signature_gauge.ability_info(card_id) if is_active() else {}

func _signature_manual(card_id: String) -> bool:
	return _mode != "auto" and not _fast_finishing and _last_offered == plate_appearances \
		and _match.batting_side() == Match.TeamSide.HOME and state().get("batter_id", "") == card_id

func signature_armed(card_id: String) -> bool:
	return not card_id.is_empty() and _signature_armed == card_id

func arm_signature(card_id: String) -> bool:
	if not is_active() or _offer.is_empty() or not _offer.get("can_take", false) or not _batting.is_empty():
		return false
	if not _signature_manual(card_id) or not _signature_gauge.ready(card_id) or signature_armed(card_id):
		return false
	_signature_armed = card_id
	return true

func arm_direct_signature(ticket: Dictionary) -> Dictionary:
	if not _valid_ticket(ticket):
		return {}
	var id: String = state()["batter_id"]
	if not _signature_manual(id) or signature_armed(id) or not _signature_gauge.ready(id):
		return {}
	_signature_armed = id
	return {"skills": signature_skills(id), "ability": signature_preview(id)}


func debug_fill_signature(card_id: String) -> bool:
	if not OS.is_debug_build() or not is_active() or _offer.is_empty() or not _offer.get("can_take", false) or not _batting.is_empty():
		return false
	return _signature_manual(card_id) and _signature_gauge.debug_fill(card_id)

func signature_preview(card_id: String) -> Dictionary:
	if not is_active() or (_signature_manual(card_id) and not signature_armed(card_id)):
		return {}
	return _signature_gauge.preview(card_id)


func signature_skills(card_id: String) -> Dictionary:
	var skills := player_skills(card_id)
	var ability := signature_preview(card_id)
	if not ability.is_empty():
		var key: String = ability["skill"]
		if skills.has(key):
			skills[key] = mini(_signature_max, int(skills[key]) + int(ability["bonus"]))
	return skills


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


func team_tactics(side: int) -> Dictionary:
	return {"start": _starting_tactics.get(side, Tactics.DEFAULT),
		"active": _active_tactics.get(side, Tactics.DEFAULT), "changes": _changes.get(side, 0)}


func change_tactics(side: int, id: String) -> bool:
	if phase != Phase.PAUSED or not _batting.is_empty() or _tactics == null or not _active_tactics.has(side) or not _tactics.supports(id):
		return false
	var previous: String = _active_tactics[side]
	if previous == id:
		return true
	_active_tactics[side] = id
	_changes[side] += 1
	_add_event({"kind": "tactics", "side": side, "from": previous, "to": id})
	return true


func _add_event(event: Dictionary) -> void:
	_events.push_front(event)
	if _events.size() > HISTORY_LIMIT:
		_events.pop_back()


func current_probabilities() -> Dictionary:
	if not is_active():
		return {}
	var before := _match.state()
	var batter := signature_skills(before["batter_id"])
	var pitcher := signature_skills(before["pitcher_id"])
	var runners := 0
	for card in before["bases"]:
		runners += int(not card.is_empty())
	var distribution := _engine.probabilities(batter, pitcher, before["outs"], runners)
	return _tactics.apply(distribution, _active_tactics[_match.batting_side()]) \
		if _tactics != null else distribution


func _advance() -> bool:
	if not _batting.is_empty() or not offer().is_empty():
		return false
	return _automatic_result()


func _automatic_result() -> bool:
	if plate_appearances >= _limit:
		return _fail("Safety limit reached. Match ended without a result.")
	var distribution := current_probabilities()
	if distribution.is_empty():
		return _fail("Could not calculate the plate appearance distribution.")
	return _apply(_engine.sample(distribution, _rng), false)


func _apply(outcome: String, direct: bool) -> bool:
	if plate_appearances >= _limit:
		return _fail("Safety limit reached. Match ended without a result.")
	var side := _match.batting_side()
	var before := _match.state()
	var eligible: Dictionary = {}
	for id in [before["batter_id"], before["pitcher_id"]]:
		eligible[id] = not signature_preview(id).is_empty()
	var event := _match.apply_plate_appearance(outcome)
	if event.is_empty():
		return _fail("The rules engine rejected the plate appearance.")

	var activated: Array[Dictionary] = []
	for card_id in [before["batter_id"], before["pitcher_id"]]:
		var ability := _signature_gauge.activate(card_id) if eligible.get(card_id, false) else {}
		if not ability.is_empty():
			ability["card_id"] = card_id
			activated.append(ability)
		_signature_gauge.record_event(card_id, _plate_id(before["match_id"]), outcome)
	if not activated.is_empty():
		event["signature_abilities"] = activated
	_signature_armed = ""
	plate_appearances += 1
	_outcomes[side][outcome] = _outcomes[side].get(outcome, 0) + 1
	if direct:
		event["source"] = "direct"
	_add_event(event)
	if _match.state()["status"] == Match.Status.FINISHED:
		phase = Phase.FINAL
		_signature_gauge.reset_match()
	elif plate_appearances == _limit:
		return _fail("Safety limit reached. Match ended without a result.")
	return true


func pending_offer() -> Dictionary:
	return _offer.duplicate(true)


func offer() -> Dictionary:
	if not is_active() or _fast_finishing or _mode == "auto" or not _batting.is_empty():
		return {}
	if not _offer.is_empty():
		return pending_offer()
	if _match.batting_side() != Match.TeamSide.HOME or plate_appearances == _last_offered:
		return {}
	var snapshot := state()
	if not _direct_batter_id.is_empty() and snapshot["batter_id"] != _direct_batter_id:
		return {}
	var reasons: Array = _important_reasons(snapshot) if _mode == "semi_auto" else ["Home batting"]
	if reasons.is_empty() or (_mode == "semi_auto" and _offer_count >= int(_intervention["max_suggestions"])):
		return {}
	_last_offered = plate_appearances
	_offer_count += 1
	_offer = {"match_id": snapshot["match_id"], "plate_id": _plate_id(snapshot["match_id"]), "reasons": reasons, "can_take": true}
	return pending_offer()


func _important_reasons(snapshot: Dictionary) -> Array[String]:
	var reasons: Array[String] = []
	var bases: PackedStringArray = snapshot["bases"]
	var inning: int = snapshot["inning"]
	var deficit := score(Match.TeamSide.AWAY) - score(Match.TeamSide.HOME)
	if not bases[1].is_empty() or not bases[2].is_empty():
		reasons.append("Runner in scoring position")
	if inning >= int(_intervention["close_inning"]) and absi(deficit) <= int(_intervention["close_margin"]):
		reasons.append("Close game late in the innings")
	# A home run can score the batter plus all occupied bases.
	var max_runs := 1
	for runner in bases:
		max_runs += int(not runner.is_empty())
	if inning >= _regulation and deficit >= 0 and deficit <= int(_intervention["walkoff_margin"]) and deficit < max_runs:
		reasons.append("Walk-off chance")
	if not bases[0].is_empty() and not bases[1].is_empty() and not bases[2].is_empty():
		reasons.append("Bases loaded")
	if inning > _regulation and absi(deficit) <= int(_intervention["extra_inning_margin"]):
		reasons.append("Extra innings")
	return reasons


func begin_direct() -> Dictionary:
	if not is_active() or not _offer.get("can_take", false) or not _batting.is_empty() \
			or _match.batting_side() != Match.TeamSide.HOME:
		return {}
	var snapshot := state()
	if _offer["plate_id"] != _plate_id(snapshot["match_id"]):
		return {}
	_offer["can_take"] = false
	_attempt += 1
	_batting = {"match_id": snapshot["match_id"], "plate_id": _offer["plate_id"], "attempt": _attempt}
	var batter: String = snapshot["batter_id"]
	var pitcher: String = snapshot["pitcher_id"]
	var tactic: String = _active_tactics[Match.TeamSide.HOME]
	snapshot["home_score"] = score(Match.TeamSide.HOME)
	snapshot["away_score"] = score(Match.TeamSide.AWAY)
	var order: PackedStringArray = team_state(Match.TeamSide.HOME)["batting_order"]
	snapshot["runner_labels"] = {}
	for runner in snapshot["bases"]:
		if not runner.is_empty():
			snapshot["runner_labels"][runner] = str(order.find(runner) + 1)
	var abilities: Array[Dictionary] = []
	for id in [batter, pitcher]:
		var ability := signature_preview(id)
		if not ability.is_empty():
			abilities.append(ability)
	return {"ticket": _batting.duplicate(), "match_state": snapshot,
		"batter_ability": signature_info(batter), "charge": signature_charge(batter), "armed": signature_armed(batter), "signature_abilities": abilities,
		"card_id": batter, "batter_skills": signature_skills(batter), "pitcher_skills": signature_skills(pitcher),
		"tactic": tactic, "direct_tactic": _intervention["direct_tactics"][tactic].duplicate(),
		"batter_name": player_name(batter), "pitcher_name": player_name(pitcher),
		"seed": match_seed ^ ((plate_appearances + 1) * 2654435761), "pitch_type": "fastball"}


func submit_direct(ticket: Dictionary, result_data: Dictionary) -> bool:
	if not _valid_ticket(ticket) or result_data.get("completed") != true or result_data.get("cancelled") != false:
		return false
	var outcome: Variant = result_data.get("outcome")
	if outcome not in EngineModel.OUTCOMES:
		return false
	_batting.clear()
	_offer.clear()
	return _apply(outcome, true)


func cancel_direct(ticket: Dictionary) -> bool:
	if not _valid_ticket(ticket):
		return false
	_batting.clear()
	return true


func continue_automatically() -> bool:
	if not is_active() or _offer.is_empty() or not _batting.is_empty():
		return false
	_offer.clear()
	return _automatic_result()


func prepare_fast_finish() -> bool:
	if not is_active() or not _batting.is_empty():
		return false
	_offer.clear()
	_fast_finishing = true
	pause()
	return true


func stop_fast_finish() -> void:
	_fast_finishing = false


func _valid_ticket(ticket: Dictionary) -> bool:
	if not is_active() or _batting.is_empty() or ticket != _batting:
		return false
	var snapshot := state()
	return _match.batting_side() == Match.TeamSide.HOME and ticket["match_id"] == snapshot["match_id"] \
		and ticket["plate_id"] == _plate_id(snapshot["match_id"])


func _plate_id(match_id: String) -> String:
	return "%s:%d" % [match_id, plate_appearances + 1]


static func valid_intervention(config: Variant) -> bool:
	if config is not Dictionary or config.get("schema_version") != 1 or config.get("test_defaults") is not Dictionary:
		return false
	var defaults: Dictionary = config["test_defaults"]
	if defaults.get("default_mode") not in MODES or defaults.get("direct_tactics") is not Dictionary:
		return false
	for key in ["max_suggestions", "close_inning", "close_margin", "walkoff_margin", "extra_inning_margin"]:
		var value: Variant = defaults.get(key)
		if (value is not int and value is not float) or value != floor(value) or value < 0 or value > 100:
			return false
	if defaults["close_inning"] < 1:
		return false
	for tactic in Tactics.PROFILES:
		var factors: Variant = defaults["direct_tactics"].get(tactic)
		if factors is not Dictionary:
			return false
		for key in ["contact_delta", "extra_delta"]:
			var value: Variant = factors.get(key)
			if (value is not int and value is not float) or not is_finite(value) or absf(value) > 0.15 \
					or (tactic == Tactics.DEFAULT and value != 0.0):
				return false
	return true


func _fail(message: String) -> bool:
	error_text = message
	_signature_gauge.reset_match()
	phase = Phase.ERROR
	return false
