extends MarginContainer

signal back_requested

const MatchState = preload("res://scripts/domain/match_state.gd")
const Club = preload("res://scripts/domain/club.gd")
const PlayerCatalog = preload("res://scripts/infrastructure/player_catalog.gd")

const Tactics = preload("res://scripts/domain/offense_tactics.gd")
const EngineModel = preload("res://scripts/domain/plate_appearance_engine.gd")
const RULES_PATH = "res://data/config/match_config.json"
const CONFIG_PATH = "res://data/config/plate_appearance_config.json"
const TEST_SEED := 6006
const BATCH_SIZE := 1000
const HISTORY_LIMIT := 8

var _tactics: Tactics
var _profile := Tactics.DEFAULT
var _engine := EngineModel.new()
var _rng := RandomNumberGenerator.new()
var _game_rng := RandomNumberGenerator.new()
var _game_log := PackedStringArray()
var _distribution: Dictionary = {}
var _recent := PackedStringArray()
var _match := MatchState.new()
var _rules_ready := false
var _home: Club
var _away: Club
var _catalog: PlayerCatalog


func show_match(home: Club, away: Club, catalog: PlayerCatalog, tactics: Tactics = null) -> void:
	_tactics = tactics
	for profile in Tactics.PROFILES:
		%TacticsPreview.add_item(profile.to_upper())
	%TacticsPreview.item_selected.connect(_change_tactics_preview)
	_home = home
	_away = away
	_catalog = catalog
	_engine.configure(
		JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH)),
		JSON.parse_string(FileAccess.get_file_as_string(PlayerCatalog.TEST_SCHEMA))
	)
	_rules_ready = _match.configure_rules(JSON.parse_string(FileAccess.get_file_as_string(RULES_PATH)))
	if not _rules_ready:
		%Message.text = "Invalid match rules configuration."
		%PlayNext.disabled = true
		%ForceResult.disabled = true
		return
	for outcome in EngineModel.OUTCOMES:
		%ForcedOutcome.add_item(outcome.capitalize())
	_reset()


func _reset() -> void:
	if not _rules_ready:
		return
	var match_id := Crypto.new().generate_random_bytes(16).hex_encode()
	if not _match.start(match_id, _away, _home):
		%Message.text = "Could not initialize the match lineup."
		return
	_game_rng.seed = TEST_SEED
	_game_log.clear()
	%GameLog.text = ""
	%Message.text = "Match state test"
	_refresh()


func _show_sample() -> void:
	if not _rules_ready:
		return
	_reset()
	for outcome in ["out", "out", "out", "home_run", "out", "out", "out", "out", "out", "out",
			"double", "single", "out"]:
		if _match.apply_plate_appearance(outcome).is_empty():
			%Message.text = "Could not load the sample state."
			return
	%Message.text = "Sample state loaded."
	_refresh()


func _play_next() -> void:
	var outcome := _engine.sample(_distribution, _game_rng)
	_apply_live_result(outcome, "RANDOM")


func _force_result() -> void:
	var index: int = %ForcedOutcome.selected
	if index >= 0 and index < EngineModel.OUTCOMES.size():
		_apply_live_result(EngineModel.OUTCOMES[index], "FORCED TEST")


func _apply_live_result(outcome: String, source: String) -> void:
	var team := _match.team_state(_match.batting_side())
	var batter := _player_name(team, _match.current_batter_id())
	var event := _match.apply_plate_appearance(outcome)
	if event.is_empty():
		%Message.text = "Plate appearance rejected."
		return
	var half := "TOP" if event["half"] == MatchState.Half.TOP else "BOTTOM"
	var line := "%s · %d %s · %s: %s · %d run(s)" % [
		source, event["inning"], half, batter, outcome.capitalize(), event["runs"],
	]
	_game_log.insert(0, line)
	if _game_log.size() > HISTORY_LIMIT:
		_game_log.resize(HISTORY_LIMIT)
	%GameLog.text = "\n".join(_game_log)
	%Message.text = "Plate appearance applied."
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
	_refresh_probabilities(batting, fielding, batter, pitcher, state)
	var finished: bool = state["status"] == MatchState.Status.FINISHED
	%PlayNext.disabled = finished or _distribution.is_empty()
	%ForceResult.disabled = finished
	if finished:
		var away_score := _match.score(MatchState.TeamSide.AWAY)
		var home_score := _match.score(MatchState.TeamSide.HOME)
		var result: String = home["name"] if home_score > away_score else away["name"]
		%Message.text = "Final · Tie" if home_score == away_score else "Final · " + result + " wins"


func _change_tactics_preview(index: int) -> void:
	_profile = Tactics.PROFILES[index]
	_refresh()


func _refresh_probabilities(batting: Dictionary, fielding: Dictionary, batter: String,
		pitcher: String, state: Dictionary) -> void:
	var batter_skills: Dictionary = _player(batting, batter).get("skills", {})
	var pitcher_skills: Dictionary = _player(fielding, pitcher).get("skills", {})
	%Abilities.text = "BATTER   " + _skills_text(batter_skills) + "\nPITCHER   " + _skills_text(pitcher_skills)
	var runners := 0
	for card_id in state["bases"]:
		if not card_id.is_empty():
			runners += 1
	_distribution = _engine.probabilities(batter_skills, pitcher_skills, state["outs"], runners)
	if _tactics != null and _tactics.supports(_profile):
		_distribution = _tactics.apply(_distribution, _profile)
	%Simulate.disabled = _distribution.is_empty()
	%RunBatch.disabled = _distribution.is_empty()
	if _distribution.is_empty():
		%Expected.text = _engine.last_error
	else:
		var lines := PackedStringArray()
		for outcome in EngineModel.OUTCOMES:
			lines.append("%s   %.2f%%" % [outcome.capitalize(), _distribution[outcome] * 100.0])
		%Expected.text = "\n".join(lines)
	_clear_probability_tests()


func _skills_text(skills: Dictionary) -> String:
	var values := PackedStringArray()
	for skill in skills:
		values.append("%s %d" % [skill.capitalize(), skills[skill]])
	return " · ".join(values)


func _simulate_at_bat() -> void:
	var outcome := _engine.sample(_distribution, _rng)
	if outcome.is_empty():
		return
	var label := outcome.capitalize()
	_recent.insert(0, label)
	if _recent.size() > HISTORY_LIMIT:
		_recent.resize(HISTORY_LIMIT)
	%AtBatResult.text = "Result: " + label
	%Recent.text = "Recent: " + ", ".join(_recent)


func _run_batch() -> void:
	if _distribution.is_empty():
		return
	var counts: Dictionary = {}
	for outcome in EngineModel.OUTCOMES:
		counts[outcome] = 0
	var batch_rng := RandomNumberGenerator.new()
	batch_rng.seed = TEST_SEED
	for index in BATCH_SIZE:
		var outcome := _engine.sample(_distribution, batch_rng)
		if outcome.is_empty():
			%BatchResult.text = "Invalid probability distribution."
			return
		counts[outcome] += 1
	var lines := PackedStringArray(["1,000 trials"])
	for outcome in EngineModel.OUTCOMES:
		lines.append("%s   %d (%.1f%%)" % [outcome.capitalize(), counts[outcome], counts[outcome] * 100.0 / BATCH_SIZE])
	%BatchResult.text = "\n".join(lines)


func _clear_probability_tests() -> void:
	_rng.seed = TEST_SEED
	_recent.clear()
	%AtBatResult.text = ""
	%Recent.text = ""
	%BatchResult.text = ""


func _player(team: Dictionary, card_id: String) -> Dictionary:
	return _catalog.find_player(team["participants"][card_id]["player_id"])


func _player_name(team: Dictionary, card_id: String) -> String:
	var player := _player(team, card_id)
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
