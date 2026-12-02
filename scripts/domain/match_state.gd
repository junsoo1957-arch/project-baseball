extends RefCounted
## Match state and the shared atomic transition for one resolved plate appearance.

const BaseRunning = preload("res://scripts/domain/base_running.gd")
const PlateAppearance = preload("res://scripts/domain/plate_appearance_engine.gd")
const EMPTY_BASES := ["", "", ""]

const Club = preload("res://scripts/domain/club.gd")

enum Half { TOP, BOTTOM }
enum TeamSide { AWAY, HOME }
enum Status { NOT_STARTED, IN_PROGRESS, FINISHED }

const BATTER_FIELDS = [
	"plate_appearances", "at_bats", "hits", "home_runs", "runs_batted_in",
	"runs", "walks", "strikeouts"
]
const PITCHER_FIELDS = [
	"batters_faced", "outs_recorded", "hits_allowed", "home_runs_allowed",
	"runs_allowed", "strikeouts"
]

var _regulation_innings := 0
var _max_innings := 0
var _tie_at_limit := false
var _match_id: String
var _status: Status = Status.NOT_STARTED
var _teams: Dictionary = {}
var _inning: int = 1
var _half: Half = Half.TOP
var _outs: int = 0
var _stranded: Dictionary = {}
var _bases := PackedStringArray(EMPTY_BASES)


func start(match_id: String, away: Club, home: Club) -> bool:
	if match_id.strip_edges().is_empty() or away == null or home == null \
			or away.club_id == home.club_id:
		return false
	var away_snapshot := _snapshot_lineup(away)
	var home_snapshot := _snapshot_lineup(home)
	if away_snapshot.is_empty() or home_snapshot.is_empty():
		return false
	for card_id in away_snapshot["participants"]:
		if home_snapshot["participants"].has(card_id):
			return false

	_match_id = match_id
	_teams = {TeamSide.AWAY: away_snapshot, TeamSide.HOME: home_snapshot}
	_stranded = {TeamSide.AWAY: {}, TeamSide.HOME: {}}
	_status = Status.IN_PROGRESS
	_inning = 1
	_half = Half.TOP
	_outs = 0
	_bases = PackedStringArray(EMPTY_BASES)
	return true


func finish() -> bool:
	if _status != Status.IN_PROGRESS:
		return false
	_status = Status.FINISHED
	return true


func state() -> Dictionary:
	return {
		"match_id": _match_id, "status": _status, "inning": _inning, "half": _half,
		"outs": _outs, "bases": _bases.duplicate(), "batter_id": current_batter_id(),
		"pitcher_id": current_pitcher_id(),
	}


func team_state(side: int) -> Dictionary:
	var team: Dictionary = _teams.get(side, {})
	return team.duplicate(true)


func stranded(side: int) -> Dictionary:
	return _stranded.get(side, {}).duplicate()


func batting_side() -> TeamSide:
	return TeamSide.AWAY if _half == Half.TOP else TeamSide.HOME


func current_batter_id() -> String:
	var team: Dictionary = _teams.get(batting_side(), {})
	return "" if team.is_empty() else team["batting_order"][team["batting_index"]]


func current_pitcher_id() -> String:
	var fielding := TeamSide.HOME if batting_side() == TeamSide.AWAY else TeamSide.AWAY
	var team: Dictionary = _teams.get(fielding, {})
	return team.get("pitcher_id", "")


func score(side: int) -> int:
	return _team_score(_teams.get(side, {}))


func set_situation(inning: int, half: int, outs: int, bases: PackedStringArray) -> bool:
	if _status != Status.IN_PROGRESS or inning < _inning or half not in [Half.TOP, Half.BOTTOM] \
			or outs < 0 or outs > 2 or bases.size() != 3:
		return false
	var side := TeamSide.AWAY if half == Half.TOP else TeamSide.HOME
	var seen: Dictionary = {}
	for card_id in bases:
		if card_id.is_empty():
			continue
		if seen.has(card_id) or card_id not in _teams[side]["batting_order"] \
				or card_id == _teams[side]["batting_order"][_teams[side]["batting_index"]]:
			return false
		seen[card_id] = true
	_inning = inning
	_half = half as Half
	_outs = outs
	_bases = bases.duplicate()
	return true


func set_batting_index(side: int, index: int) -> bool:
	if _status != Status.IN_PROGRESS or not _teams.has(side) \
			or index < 0 or index >= _teams[side]["batting_order"].size():
		return false
	if side == batting_side() and _teams[side]["batting_order"][index] in _bases:
		return false
	_teams[side]["batting_index"] = index
	return true


func set_inning_runs(side: int, inning: int, runs: int) -> bool:
	if _status != Status.IN_PROGRESS or not _teams.has(side) \
			or inning < 1 or inning > _inning or runs < 0:
		return false
	_teams[side]["inning_runs"][inning] = runs
	return true


func set_stat(side: int, card_id: String, field: String, value: int) -> bool:
	if _status != Status.IN_PROGRESS or not _teams.has(side) or value < 0:
		return false
	var record: Dictionary = _teams[side]["records"].get(card_id, {})
	if not record.has(field):
		return false
	var candidate := record.duplicate()
	candidate[field] = value
	if not _record_is_valid(candidate):
		return false
	record[field] = value
	return true


func _snapshot_lineup(club: Club) -> Dictionary:
	var order := PackedStringArray()
	var positions := club.batting_order()
	if club.club_id.strip_edges().is_empty() or club.club_name.strip_edges().is_empty() \
			or positions.size() != 9 or club.pitcher_position.is_empty() or club.pitcher_position in positions:
		return {}

	var participants: Dictionary = {}
	var players: Dictionary = {}
	var records: Dictionary = {}
	for position in positions + PackedStringArray([club.pitcher_position]):
		var card_id := club.starter_id(position)
		var card := club.find_card(card_id)
		if position.is_empty() or card == null or card.card_instance_id != card_id \
				or card.player_id.is_empty() or participants.has(card_id) or players.has(card.player_id):
			return {}
		var is_pitcher := position == club.pitcher_position
		if not is_pitcher:
			order.append(card_id)
		participants[card_id] = {
			"player_id": card.player_id, "position": position,
			"level": card.level, "experience": card.experience,
		}
		players[card.player_id] = true
		var record: Dictionary = {}
		for field in PITCHER_FIELDS if is_pitcher else BATTER_FIELDS:
			record[field] = 0
		records[card_id] = record

	return {
		"club_id": club.club_id, "name": club.club_name, "batting_order": order,
		"batting_index": 0, "pitcher_id": club.starter_id(club.pitcher_position),
		"participants": participants, "records": records, "inning_runs": {},
	}


func configure_rules(config: Variant) -> bool:
	if _status != Status.NOT_STARTED or config is not Dictionary or config.get("schema_version") != 1:
		return false
	var requirements: Variant = config.get("requirements")
	var defaults: Variant = config.get("test_defaults")
	if requirements is not Dictionary or defaults is not Dictionary:
		return false
	var regulation: Variant = requirements.get("regulation_innings")
	var max_innings: Variant = defaults.get("max_innings")
	if not _valid_inning_limit(regulation) or not _valid_inning_limit(max_innings) \
			or max_innings < regulation or defaults.get("tie_at_limit") is not bool:
		return false
	_regulation_innings = int(regulation)
	_max_innings = int(max_innings)
	_tie_at_limit = defaults["tie_at_limit"]
	return true


func _valid_inning_limit(value: Variant) -> bool:
	return (value is int or value is float) and value >= 1 and value <= 100 \
		and value == floor(value)


## Returns an event on success or an empty dictionary with no state changes.
func apply_plate_appearance(outcome: String) -> Dictionary:
	if _status != Status.IN_PROGRESS or _regulation_innings < 1 \
			or outcome not in PlateAppearance.OUTCOMES or not _valid_live_state():
		return {}

	var batting := batting_side()
	var fielding := TeamSide.HOME if batting == TeamSide.AWAY else TeamSide.AWAY
	var batter := current_batter_id()
	var pitcher := current_pitcher_id()
	if not _valid_bases(_bases, _teams[batting]["batting_order"], batter):
		return {}

	var teams := _teams.duplicate(true)
	var offense: Dictionary = teams[batting]
	var defense: Dictionary = teams[fielding]
	var motion := BaseRunning.resolve(_bases, batter, outcome)
	var bases: PackedStringArray = motion["bases"]
	var scoring: PackedStringArray = motion["scoring"]
	var scoring_candidates := scoring.size()
	var outs := _outs + int(outcome in ["strikeout", "out"])
	var inning := _inning
	var half := _half
	var status := _status

	# For a walk-off other than a home run, play stops when the winning run scores.
	if half == Half.BOTTOM and inning >= _regulation_innings and outcome != "home_run":
		var needed := _team_score(defense) - _team_score(offense) + 1
		if needed > 0 and scoring.size() > needed:
			scoring.resize(needed)

	_record_result(offense, defense, batter, pitcher, inning, outcome, scoring)
	var order: PackedStringArray = offense["batting_order"]
	offense["batting_index"] = (offense["batting_index"] + 1) % order.size()

	var away_score := _team_score(teams[TeamSide.AWAY])
	var home_score := _team_score(teams[TeamSide.HOME])
	if half == Half.BOTTOM and inning >= _regulation_innings and home_score > away_score:
		status = Status.FINISHED
	elif outs == 3:
		outs = 0
		bases = PackedStringArray(EMPTY_BASES)
		if half == Half.TOP:
			if inning >= _regulation_innings and home_score > away_score:
				status = Status.FINISHED
			else:
				half = Half.BOTTOM
		elif inning >= _regulation_innings and (away_score != home_score \
				or (_tie_at_limit and inning >= _max_innings)):
			status = Status.FINISHED
		else:
			inning += 1
			half = Half.TOP

	if status == Status.FINISHED:
		bases = PackedStringArray(EMPTY_BASES)
	else:
		var next_offense: Dictionary = teams[TeamSide.AWAY if half == Half.TOP else TeamSide.HOME]
		var next_order: PackedStringArray = next_offense["batting_order"]
		if not _valid_bases(bases, next_order, next_order[next_offense["batting_index"]]):
			return {}
	if not _valid_scorebook(teams):
		return {}

	var half_ended := _inning != inning or _half != half or status == Status.FINISHED
	if half_ended:
		var left := scoring_candidates - scoring.size()
		for runner in motion["bases"]:
			left += int(not runner.is_empty())
		_stranded[batting][_inning] = left

	var event := {
		"bases_before": _bases.duplicate(), "bases_after": bases.duplicate(),
		"scorers": scoring.duplicate(), "half_ended": half_ended,
		"outcome": outcome, "batter_id": batter, "pitcher_id": pitcher,
		"inning": _inning, "half": _half, "runs": scoring.size(),
	}
	_teams = teams
	_inning = inning
	_half = half
	_outs = outs
	_bases = bases
	_status = status
	return event


func _valid_live_state() -> bool:
	if _tie_at_limit and _inning > _max_innings:
		return false
	if _half == Half.BOTTOM and _inning >= _regulation_innings \
			and score(TeamSide.HOME) > score(TeamSide.AWAY):
		return false
	var completed_outs := (_inning - 1) * 3
	var home: Dictionary = _teams[TeamSide.HOME]
	var away: Dictionary = _teams[TeamSide.AWAY]
	var home_outs := completed_outs + (_outs if _half == Half.TOP else 3)
	var away_outs := completed_outs + (_outs if _half == Half.BOTTOM else 0)
	return home["records"][home["pitcher_id"]]["outs_recorded"] == home_outs \
		and away["records"][away["pitcher_id"]]["outs_recorded"] == away_outs \
		and _valid_scorebook(_teams)


func _record_result(offense: Dictionary, defense: Dictionary, batter: String, pitcher: String,
		inning: int, outcome: String, scoring: PackedStringArray) -> void:
	var batting_record: Dictionary = offense["records"][batter]
	var pitching_record: Dictionary = defense["records"][pitcher]
	batting_record["plate_appearances"] += 1
	pitching_record["batters_faced"] += 1
	if outcome == "walk":
		batting_record["walks"] += 1
	else:
		batting_record["at_bats"] += 1
	if outcome in ["strikeout", "out"]:
		pitching_record["outs_recorded"] += 1
	if outcome == "strikeout":
		batting_record["strikeouts"] += 1
		pitching_record["strikeouts"] += 1
	if BaseRunning.HIT_BASES.has(outcome):
		batting_record["hits"] += 1
		pitching_record["hits_allowed"] += 1
	if outcome == "home_run":
		batting_record["home_runs"] += 1
		pitching_record["home_runs_allowed"] += 1
	if not scoring.is_empty():
		for runner in scoring:
			offense["records"][runner]["runs"] += 1
		batting_record["runs_batted_in"] += scoring.size()
		pitching_record["runs_allowed"] += scoring.size()
		offense["inning_runs"][inning] = offense["inning_runs"].get(inning, 0) + scoring.size()


func _valid_bases(bases: PackedStringArray, order: PackedStringArray, batter: String) -> bool:
	if bases.size() != 3:
		return false
	var seen: Dictionary = {}
	for runner in bases:
		if runner.is_empty():
			continue
		if runner == batter or runner not in order or seen.has(runner):
			return false
		seen[runner] = true
	return true


func _record_is_valid(record: Dictionary) -> bool:
	for value in record.values():
		if value is not int or value < 0:
			return false
	if record.has("at_bats"):
		return record["at_bats"] <= record["plate_appearances"] - record["walks"] \
			and record["hits"] <= record["at_bats"] - record["strikeouts"] \
			and record["home_runs"] <= record["hits"]
	return record["home_runs_allowed"] <= record["hits_allowed"] \
		and record["strikeouts"] <= record["outs_recorded"] \
		and record["hits_allowed"] <= record["batters_faced"] - record["outs_recorded"]


func _valid_scorebook(teams: Dictionary) -> bool:
	for side in [TeamSide.AWAY, TeamSide.HOME]:
		var offense: Dictionary = teams[side]
		var defense: Dictionary = teams[TeamSide.HOME if side == TeamSide.AWAY else TeamSide.AWAY]
		var totals := {"plate_appearances": 0, "hits": 0, "home_runs": 0, "strikeouts": 0,
			"runs": 0, "runs_batted_in": 0, "outs": 0}
		for card in offense["batting_order"]:
			var record: Dictionary = offense["records"][card]
			if not _record_is_valid(record) \
					or record["plate_appearances"] != record["at_bats"] + record["walks"]:
				return false
			for field in totals:
				if field != "outs":
					totals[field] += record[field]
			totals["outs"] += record["at_bats"] - record["hits"]
		var pitching: Dictionary = defense["records"][defense["pitcher_id"]]
		if not _record_is_valid(pitching) or totals["plate_appearances"] != pitching["batters_faced"] \
				or totals["hits"] != pitching["hits_allowed"] or totals["home_runs"] != pitching["home_runs_allowed"] \
				or totals["strikeouts"] != pitching["strikeouts"] or totals["outs"] != pitching["outs_recorded"] \
				or totals["runs"] != pitching["runs_allowed"] or totals["runs"] != _team_score(offense) \
				or totals["runs"] != totals["runs_batted_in"]:
			return false
	return true


func _team_score(team: Dictionary) -> int:
	var total := 0
	for runs in team.get("inning_runs", {}).values():
		total += runs
	return total
