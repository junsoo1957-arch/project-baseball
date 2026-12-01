extends Control

const PlayerCatalog = preload("res://scripts/infrastructure/player_catalog.gd")

const TestClubLoader = preload("res://scripts/infrastructure/test_club_loader.gd")
const TeamScreen = preload("res://scenes/roster/team_screen.tscn")

const Club = preload("res://scripts/domain/club.gd")
const MatchScreen = preload("res://scenes/match/match_screen.tscn")

const PlayMatchScreen = preload("res://scenes/match/play_match_screen.tscn")

const BalanceScreen = preload("res://scenes/match/balance_screen.tscn")

var _balance_screen: Control
var _play_screen: Control
var _club: Club
var _match_screen: Control
var _team_screen: Control
var _catalog := PlayerCatalog.new()
var _player_ids := PackedStringArray()
var _player_index: int = 0

@onready var status_label: Label = %Status


func _on_system_check_pressed() -> void:
	status_label.text = "System check passed."


func _on_test_players_pressed() -> void:
	if _player_ids.is_empty():
		if not _catalog.load_files():
			%PlayerDetails.text = _catalog.last_error
			return
		_player_ids = _catalog.player_ids()
		if _player_ids.is_empty():
			%PlayerDetails.text = "No test players found."
			return

	var player := _catalog.find_player(_player_ids[_player_index])
	_player_index = (_player_index + 1) % _player_ids.size()
	var lines := PackedStringArray([
		player["name"],
		"%s · %s · Grade %s" % [player["role"].capitalize(), player["position"], player["grade"]]
	])
	for skill in player["skills"]:
		lines.append("%s  %d" % [skill.capitalize(), player["skills"][skill]])
	%PlayerDetails.text = "\n".join(lines)
	%TestPlayers.text = "NEXT PLAYER"


func _ensure_club() -> bool:
	if _club != null:
		return true
	if _catalog.player_ids().is_empty() and not _catalog.load_files():
		status_label.text = _catalog.last_error
		return false
	_club = TestClubLoader.load_club(_catalog)
	if _club == null:
		status_label.text = "Could not load the test club."
	return _club != null


func _on_my_team_pressed() -> void:
	if _team_screen == null:
		if not _ensure_club():
			return
		_team_screen = TeamScreen.instantiate()
		_team_screen.name = "TeamScreen"
		add_child(_team_screen)
		_team_screen.back_requested.connect($Margins.show)
		_team_screen.show_club(_club, _catalog)
	$Margins.hide()
	_team_screen.show()


func _on_match_test_pressed() -> void:
	if not _ensure_club():
		return
	if _match_screen == null:
		var away := _load_opponent()
		if away == null:
			return
		_match_screen = MatchScreen.instantiate()
		_match_screen.name = "MatchScreen"
		add_child(_match_screen)
		_match_screen.back_requested.connect($Margins.show)
		_match_screen.show_match(_club, away, _catalog)
	$Margins.hide()
	_match_screen.show()


func _load_opponent() -> Club:
	var away := TestClubLoader.load_club(_catalog)
	if away == null:
		status_label.text = "Could not load the away club."
		return null
	away.club_id = "test-silver-ridge"
	away.club_name = "Silver Ridge Owls"
	return away


func _on_play_match_pressed() -> void:
	if is_instance_valid(_play_screen) or not _ensure_club():
		return
	var away := _load_opponent()
	if away == null:
		return
	_play_screen = PlayMatchScreen.instantiate()
	add_child(_play_screen)
	_play_screen.back_requested.connect($Margins.show)
	_play_screen.setup(_club, away, _catalog)
	$Margins.hide()


func _on_balance_test_pressed() -> void:
	if is_instance_valid(_balance_screen) or not _ensure_club():
		return
	var away := _load_opponent()
	if away == null:
		return
	_balance_screen = BalanceScreen.instantiate()
	add_child(_balance_screen)
	_balance_screen.back_requested.connect($Margins.show)
	_balance_screen.setup(_club, away, _catalog)
	$Margins.hide()
