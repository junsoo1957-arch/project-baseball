extends Control

const PlayerCatalog = preload("res://scripts/infrastructure/player_catalog.gd")

const TestClubLoader = preload("res://scripts/infrastructure/test_club_loader.gd")
const TeamScreen = preload("res://scenes/roster/team_screen.tscn")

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


func _on_my_team_pressed() -> void:
	if _team_screen == null:
		if _catalog.player_ids().is_empty() and not _catalog.load_files():
			status_label.text = _catalog.last_error
			return
		var club := TestClubLoader.load_club(_catalog)
		if club == null:
			status_label.text = "Could not load the test club."
			return
		_team_screen = TeamScreen.instantiate()
		_team_screen.name = "TeamScreen"
		add_child(_team_screen)
		_team_screen.back_requested.connect($Margins.show)
		_team_screen.show_club(club, _catalog)
	$Margins.hide()
	_team_screen.show()
