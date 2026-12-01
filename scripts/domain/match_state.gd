extends RefCounted
## Match data shared by future play modes. Changes are explicitly supplied by callers.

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

var _match_id: String
var _status: Status = Status.NOT_STARTED
var _teams: Dictionary = {}
var _inning: int = 1
var _half: Half = Half.TOP
var _outs: int = 0
var _bases := PackedStringArray(["", "", ""])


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
	_status = Status.IN_PROGRESS
	_inning = 1
	_half = Half.TOP
	_outs = 0
	_bases = PackedStringArray(["", "", ""])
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
	var total := 0
	var team: Dictionary = _teams.get(side, {})
	for runs in team.get("inning_runs", {}).values():
		total += runs
	return total


func set_situation(inning: int, half: int, outs: int, bases: PackedStringArray) -> bool:
	if _status != Status.IN_PROGRESS or inning < _inning or half not in [Half.TOP, Half.BOTTOM] \
			or outs < 0 or outs > 2 or bases.size() != 3:
		return false
	var side := TeamSide.AWAY if half == Half.TOP else TeamSide.HOME
	var seen: Dictionary = {}
	for card_id in bases:
		if card_id.is_empty():
			continue
		if seen.has(card_id) or card_id not in _teams[side]["batting_order"]:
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
