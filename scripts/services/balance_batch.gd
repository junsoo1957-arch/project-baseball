extends RefCounted

const Growth = preload("res://scripts/domain/player_growth.gd")
const Tactics = preload("res://scripts/domain/offense_tactics.gd")
const Auto = preload("res://scripts/services/auto_match.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const HOME = Match.TeamSide.HOME
const AWAY = Match.TeamSide.AWAY

var completed := 0
var target: int
var errors: Array[Dictionary] = []
var _growth: Growth
var _game: Auto
var _tactics: Tactics
var _home_tactic: String
var _away_tactic: String
var _inputs: Array
var _first_seed: int
var _start_usec := Time.get_ticks_usec()
var _compute_usec := 0
var _max_usec := 0
var _max_runs := 0
var _min_runs := -1
var _extra := 0
var _wins := {"home": 0, "away": 0, "draw": 0}
var _totals := {HOME: {}, AWAY: {}}
var _regulation: int


func _init(inputs: Array, count: int, first_seed: int, growth: Growth = null, tactics: Tactics = null,
		home_tactic: String = Tactics.DEFAULT, away_tactic: String = Tactics.DEFAULT) -> void:
	_growth = growth
	_tactics = tactics
	_home_tactic = home_tactic
	_away_tactic = away_tactic
	_game = Auto.new(growth, tactics, home_tactic, away_tactic)
	_inputs = inputs
	target = count
	_first_seed = first_seed
	_regulation = int(inputs[3]["requirements"]["regulation_innings"])


func step() -> void:
	if completed >= target:
		return
	var started := Time.get_ticks_usec()
	var seed_value := _first_seed + completed
	var success := _game.start_match.callv(_inputs + [seed_value]) as bool
	var problem := ""
	while success and _game.is_active():
		if not _game.next_at_bat():
			success = false
			break
		if not _valid_bases():
			problem = "Invalid base occupancy"
			break
	var rows: Dictionary = {}
	if success and problem.is_empty() and _game.phase == Auto.Phase.FINAL:
		for side in [HOME, AWAY]:
			var row := _team_totals(side)
			if row.is_empty():
				problem = "Final scorebook mismatch"
				break
			rows[side] = row
		if problem.is_empty() and (_game.state()["inning"] < _regulation \
				or rows[HOME]["pa"] + rows[AWAY]["pa"] != _game.plate_appearances \
				or _game.next_at_bat()):
			problem = "Invalid final state"
	else:
		if problem.is_empty():
			problem = _game.error_text if not _game.error_text.is_empty() else "Unexpected match termination"
	if not problem.is_empty():
		errors.append({"seed": seed_value, "reason": problem, "state": _game.state(),
			"home": _game.score(HOME), "away": _game.score(AWAY), "recent": _game.recent_events()})
		_game = Auto.new(_growth, _tactics, _home_tactic, _away_tactic)
	else:
		for side in [HOME, AWAY]:
			for metric in rows[side]:
				_totals[side][metric] = _totals[side].get(metric, 0) + rows[side][metric]
		var home := _game.score(HOME)
		var away := _game.score(AWAY)
		_wins["home" if home > away else ("away" if away > home else "draw")] += 1
		_extra += int(_game.state()["inning"] > _regulation)
		var runs := home + away
		_max_runs = maxi(_max_runs, runs)
		_min_runs = runs if _min_runs < 0 else mini(_min_runs, runs)
	completed += 1
	var elapsed := Time.get_ticks_usec() - started
	_compute_usec += elapsed
	_max_usec = maxi(_max_usec, elapsed)


func summary() -> Dictionary:
	var normal := completed - errors.size()
	var combined: Dictionary = _totals[HOME].duplicate()
	for metric in _totals[AWAY]:
		combined[metric] = combined.get(metric, 0) + _totals[AWAY][metric]
	return {
		"games": completed, "normal": normal, "abnormal": errors.size(),
		"normal_rate": _ratio(normal, completed), "abnormal_rate": _ratio(errors.size(), completed),
		"home_wins": _wins["home"], "away_wins": _wins["away"], "draws": _wins["draw"],
		"home_win_rate": _ratio(_wins["home"], normal), "away_win_rate": _ratio(_wins["away"], normal),
		"draw_rate": _ratio(_wins["draw"], normal), "extras": _extra, "extra_rate": _ratio(_extra, normal),
		"min_runs": _min_runs if normal > 0 else null, "max_runs": _max_runs if normal > 0 else null,
		"avg_team_runs": _ratio(combined.get("runs", 0), normal * 2),
		"overall": _rates(combined, normal), "home": _rates(_totals[HOME], normal),
		"away": _rates(_totals[AWAY], normal), "errors": errors.duplicate(true),
		"compute_ms": _compute_usec / 1000.0, "max_game_ms": _max_usec / 1000.0,
		"elapsed_ms": (Time.get_ticks_usec() - _start_usec) / 1000.0,
	}


func _valid_bases() -> bool:
	var state := _game.state()
	var seen: Dictionary = {}
	for runner in state["bases"]:
		if runner.is_empty():
			continue
		if seen.has(runner) or runner == state["batter_id"]:
			return false
		seen[runner] = true
	return true


func _team_totals(side: int) -> Dictionary:
	var team := _game.team_state(side)
	var opponent := _game.team_state(AWAY if side == HOME else HOME)
	var totals := {"pa": 0, "ab": 0, "hits": 0, "hr": 0, "runs": 0, "rbi": 0, "bb": 0, "k": 0,
		"outs": 0, "runs_allowed": 0, "pitching_k": 0, "batters_faced": 0, "hits_allowed": 0}
	for card in team["batting_order"]:
		var line: Dictionary = team["records"][card]
		if line["hits"] > line["at_bats"] or line["at_bats"] + line["walks"] != line["plate_appearances"]:
			return {}
		for pair in [["pa","plate_appearances"],["ab","at_bats"],["hits","hits"],["hr","home_runs"],
				["runs","runs"],["rbi","runs_batted_in"],["bb","walks"],["k","strikeouts"]]:
			totals[pair[0]] += line[pair[1]]
	var opposing_pitcher: Dictionary = opponent["records"][opponent["pitcher_id"]]
	if totals["runs"] != _game.score(side) or totals["rbi"] != totals["runs"] \
			or opposing_pitcher["runs_allowed"] != totals["runs"] \
			or opposing_pitcher["batters_faced"] != totals["pa"] or opposing_pitcher["hits_allowed"] != totals["hits"] \
			or opposing_pitcher["home_runs_allowed"] != totals["hr"] or opposing_pitcher["strikeouts"] != totals["k"] \
			or opposing_pitcher["outs_recorded"] != totals["ab"] - totals["hits"]:
		return {}
	var outcomes := _game.outcome_counts(side)
	var singles: int = outcomes.get("single", 0)
	var doubles: int = outcomes.get("double", 0)
	var triples: int = outcomes.get("triple", 0)
	if singles + doubles + triples + outcomes.get("home_run", 0) != totals["hits"]:
		return {}
	totals["singles"] = singles
	totals["doubles"] = doubles
	totals["triples"] = triples
	totals["ordinary_outs"] = outcomes.get("out", 0)
	totals["bases"] = singles + 2 * doubles + 3 * triples + 4 * totals["hr"]
	var pitcher: Dictionary = team["records"][team["pitcher_id"]]
	totals["outs"] = pitcher["outs_recorded"]
	totals["runs_allowed"] = pitcher["runs_allowed"]
	totals["pitching_k"] = pitcher["strikeouts"]
	totals["batters_faced"] = pitcher["batters_faced"]
	totals["hits_allowed"] = pitcher["hits_allowed"]
	totals["pitching_bb"] = _game.outcome_counts(AWAY if side == HOME else HOME).get("walk", 0)
	return totals


static func _rates(totals: Dictionary, games: int) -> Dictionary:
	var ab: int = totals.get("ab", 0)
	var hits: int = totals.get("hits", 0)
	var pa: int = totals.get("pa", 0)
	var bb: int = totals.get("bb", 0)
	var obp := _ratio(hits + bb, pa)
	var slg := _ratio(totals.get("bases", 0), ab)
	return {
		"avg_pa": _ratio(pa, games), "avg_runs": _ratio(totals.get("runs", 0), games),
		"avg_hits": _ratio(hits, games), "avg_hr": _ratio(totals.get("hr", 0), games),
		"avg": _ratio(hits, ab), "obp": obp, "slg": slg, "ops": obp + slg,
		"ra9": _ratio(27 * totals.get("runs_allowed", 0), totals.get("outs", 0)),
		"k_rate": _ratio(totals.get("k", 0), pa), "bb_rate": _ratio(bb, pa),
		"pitching_bb_rate": _ratio(totals.get("pitching_bb", 0), totals.get("batters_faced", 0)),
		"pitching_k_rate": _ratio(totals.get("pitching_k", 0), totals.get("batters_faced", 0)),
		"pitching_hit_rate": _ratio(totals.get("hits_allowed", 0), totals.get("batters_faced", 0)),
		"totals": totals.duplicate(),
	}


static func _ratio(numerator: int, denominator: int) -> float:
	return float(numerator) / denominator if denominator > 0 else 0.0
