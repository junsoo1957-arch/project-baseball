extends MarginContainer

signal back_requested

const MatchState = preload("res://scripts/domain/match_state.gd")
const Club = preload("res://scripts/domain/club.gd")
const PlayerCatalog = preload("res://scripts/infrastructure/player_catalog.gd")

var _match := MatchState.new()
var _home: Club
var _away: Club
var _catalog: PlayerCatalog


func show_match(home: Club, away: Club, catalog: PlayerCatalog) -> void:
	_home = home
	_away = away
	_catalog = catalog
	_reset()


func _reset() -> void:
	var match_id := Crypto.new().generate_random_bytes(16).hex_encode()
	if not _match.start(match_id, _away, _home):
		%Message.text = "Could not initialize the match lineup."
		return
	%Message.text = "Match state test"
	_refresh()


func _show_sample() -> void:
	var order: PackedStringArray = _match.team_state(MatchState.TeamSide.HOME).get("batting_order", [])
	if order.size() < 3:
		return
	_match.set_situation(2, MatchState.Half.BOTTOM, 1, PackedStringArray([order[0], "", order[1]]))
	_match.set_batting_index(MatchState.TeamSide.HOME, 2)
	_match.set_inning_runs(MatchState.TeamSide.HOME, 1, 1)
	_match.set_stat(MatchState.TeamSide.HOME, order[2], "plate_appearances", 1)
	_match.set_stat(MatchState.TeamSide.AWAY, _match.current_pitcher_id(), "batters_faced", 1)
	%Message.text = "Sample state loaded."
	_refresh()


func _refresh() -> void:
	var away := _match.team_state(MatchState.TeamSide.AWAY)
	var home := _match.team_state(MatchState.TeamSide.HOME)
	var state := _match.state()
	%Score.text = "AWAY   %s   %d\nHOME   %s   %d" % [
		away["name"], _match.score(MatchState.TeamSide.AWAY),
		home["name"], _match.score(MatchState.TeamSide.HOME)
	]
	var half := "TOP" if state["half"] == MatchState.Half.TOP else "BOTTOM"
	%Situation.text = "INNING %d · %s · OUT %d" % [state["inning"], half, state["outs"]]

	var batting := away if _match.batting_side() == MatchState.TeamSide.AWAY else home
	var fielding := home if _match.batting_side() == MatchState.TeamSide.AWAY else away
	var bases: PackedStringArray = state["bases"]
	var labels := [%FirstBase, %SecondBase, %ThirdBase]
	for index in labels.size():
		var label: Label = labels[index]
		var occupied := not bases[index].is_empty()
		var marker := "◆" if occupied else "◇"
		label.text = "%s %dB" % [marker, index + 1]
		if occupied:
			label.text += "\n" + _player_name(batting, bases[index])

	var batter: String = state["batter_id"]
	var pitcher: String = state["pitcher_id"]
	%Players.text = "BATTER   %s\nPITCHER   %s" % [
		_player_name(batting, batter), _player_name(fielding, pitcher)
	]
	%Order.text = _order_text(away) + "\n\n" + _order_text(home)
	%Records.text = _record_text("BATTER", batting, batter) + "\n\n" \
		+ _record_text("PITCHER", fielding, pitcher)


func _player_name(team: Dictionary, card_id: String) -> String:
	var player := _catalog.find_player(team["participants"][card_id]["player_id"])
	return player.get("name", "Unknown player")


func _order_text(team: Dictionary) -> String:
	var lines := PackedStringArray([team["name"]])
	for index in team["batting_order"].size():
		var marker := "▶ " if index == team["batting_index"] else "    "
		lines.append("%s%d. %s" % [marker, index + 1, _player_name(team, team["batting_order"][index])])
	return "\n".join(lines)


func _record_text(role: String, team: Dictionary, card_id: String) -> String:
	var record: Dictionary = team["records"][card_id]
	var lines := PackedStringArray([role + " · " + _player_name(team, card_id)])
	for field in record:
		lines.append("%s: %d" % [field.capitalize(), record[field]])
	return "\n".join(lines)


func _back() -> void:
	hide()
	back_requested.emit()
