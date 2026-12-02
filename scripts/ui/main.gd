extends Control

const PlayerCatalog = preload("res://scripts/infrastructure/player_catalog.gd")

const TestClubLoader = preload("res://scripts/infrastructure/test_club_loader.gd")
const TeamScreen = preload("res://scenes/roster/team_screen.tscn")

const Club = preload("res://scripts/domain/club.gd")
const MatchScreen = preload("res://scenes/match/match_screen.tscn")

const PlayMatchScreen = preload("res://scenes/match/play_match_screen.tscn")

const BalanceScreen = preload("res://scenes/match/balance_screen.tscn")

const ProfileStore = preload("res://scripts/infrastructure/profile_store.gd")
const SaveScreen = preload("res://scenes/home/save_screen.tscn")

const GrowthScreen = preload("res://scenes/training/growth_screen.tscn")

const RecruitScreen = preload("res://scenes/recruit/recruit_screen.tscn")
const CollectionScreen = preload("res://scenes/roster/collection_screen.tscn")

const TacticsScreen = preload("res://scenes/home/tactics_screen.tscn")

const OfflineScreen = preload("res://scenes/home/offline_screen.tscn")

const BattingScreen = preload("res://scenes/batting/batting_screen.tscn")

var _batting_screen: Control
var _offline_screen: Control
var _tactics_screen: Control
var _recruit_screen: Control
var _collection_screen: Control
var _growth_screen: Control
var save_directory := ProfileStore.DEFAULT_DIRECTORY
var _store: ProfileStore
var _save_screen: Control
var _balance_screen: Control
var _play_screen: Control
var _club: Club
var _match_screen: Control
var _team_screen: Control
var _catalog := PlayerCatalog.new()
var _player_ids := PackedStringArray()
var _player_index: int = 0

@onready var status_label: Label = %Status


func _ready() -> void:
	if not _catalog.load_files():
		%SaveStatus.text = _catalog.last_error
		return
	_store = ProfileStore.new(_catalog, save_directory)
	if _store.open_profile():
		_store.resume_offline()
		_club = _store.club
	_update_save_status()
	if _store.economy != null:
		var heartbeat := Timer.new()
		add_child(heartbeat)
		heartbeat.timeout.connect(_checkpoint)
		heartbeat.start(_store.economy.heartbeat_seconds)


func _notification(what: int) -> void:
	if _store == null:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_store.pause_offline()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_store.resume_offline()
	else:
		return
	_update_save_status()
	if is_instance_valid(_offline_screen):
		_offline_screen.refresh()
	if is_instance_valid(_play_screen):
		var match_id: String = _play_screen.displayed_match_id()
		if not match_id.is_empty():
			_show_match_save(match_id)


func _checkpoint() -> void:
	_store.checkpoint_foreground()
	_update_save_status()
	if is_instance_valid(_play_screen):
		var match_id: String = _play_screen.displayed_match_id()
		if not match_id.is_empty():
			_show_match_save(match_id)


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
	%SaveStatus.text = "Open SAVE DATA to check the local profile."
	return false


func _on_my_team_pressed() -> void:
	if _team_screen == null:
		if not _ensure_club():
			return
		_team_screen = TeamScreen.instantiate()
		_team_screen.name = "TeamScreen"
		add_child(_team_screen)
		_team_screen.back_requested.connect($Margins.show)
		_team_screen.club_changed.connect(_on_club_changed)
	_team_screen.show_club(_club, _catalog)
	$Margins.hide()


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
		_match_screen.show_match(_club, away, _catalog, _store.tactics)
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
	if _store.growth == null:
		%SaveStatus.text = "Invalid growth settings. Match cannot start."
		return
	var away := _load_opponent()
	if away == null:
		return
	_play_screen = PlayMatchScreen.instantiate()
	add_child(_play_screen)
	_play_screen.back_requested.connect($Margins.show)
	_play_screen.match_completed.connect(_on_match_completed)
	_play_screen.setup(_club, away, _catalog, _store.growth, _store.tactics, _store.default_tactic())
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
	_balance_screen.setup(_club, away, _catalog, _store.growth)
	$Margins.hide()


func _on_club_changed() -> void:
	_store.club_changed()
	%SaveStatus.text = _store.status
	_team_screen.show_save_status(_store.status)


func _on_match_completed(result: Dictionary, participants: PackedStringArray) -> void:
	_store.record_result(result, participants)
	_update_save_status()
	_show_match_save(result["match_id"])


func _show_match_save(match_id: String) -> void:
	_play_screen.show_save_status(_store.status)
	_play_screen.show_match_growth(_store.match_awards(match_id))
	_play_screen.show_match_gold(_store.match_gold_award(match_id))


func _on_save_data_pressed() -> void:
	if _store == null or is_instance_valid(_save_screen):
		return
	_save_screen = SaveScreen.instantiate()
	add_child(_save_screen)
	_save_screen.back_requested.connect(_close_save_screen)
	_save_screen.profile_replaced.connect(_on_profile_replaced)
	_save_screen.setup(_store)
	$Margins.hide()


func _close_save_screen() -> void:
	_update_save_status()
	$Margins.show()


func _on_profile_replaced() -> void:
	_club = _store.club
	_store.resume_offline()
	_update_save_status()
	for screen in [_team_screen, _match_screen]:
		if is_instance_valid(screen):
			remove_child(screen)
			screen.queue_free()
	_team_screen = null
	_match_screen = null


func _on_growth_pressed() -> void:
	if is_instance_valid(_growth_screen) or not _ensure_club():
		return
	if _store.growth == null or _store.economy == null:
		%SaveStatus.text = "Growth or economy settings are invalid."
		return
	_growth_screen = GrowthScreen.instantiate()
	add_child(_growth_screen)
	_growth_screen.back_requested.connect($Margins.show)
	_growth_screen.save_status_changed.connect(_update_save_status)
	_growth_screen.setup(_store, _catalog)
	$Margins.hide()


func _update_save_status() -> void:
	%SaveStatus.text = _store.status
	%Wallet.text = "GOLD  %d" % _store.gold() if _store.club != null else "GOLD  —"
	var pending: int = _store.offline_status()["gold"]
	%OfflineRewards.text = "OFFLINE REWARDS  (+%d GOLD)" % pending if pending > 0 else "OFFLINE REWARDS"


func _on_offline_rewards_pressed() -> void:
	if is_instance_valid(_offline_screen) or not _ensure_club() or _store.economy == null:
		return
	_offline_screen = OfflineScreen.instantiate()
	add_child(_offline_screen)
	_offline_screen.setup(_store)
	_offline_screen.wallet_changed.connect(_update_save_status)
	_offline_screen.back_requested.connect($Margins.show)
	$Margins.hide()


func _on_recruit_pressed() -> void:
	if is_instance_valid(_recruit_screen) or not _ensure_club():
		return
	_recruit_screen = RecruitScreen.instantiate()
	add_child(_recruit_screen)
	_recruit_screen.setup(_store, _catalog)
	_recruit_screen.back_requested.connect($Margins.show)
	_recruit_screen.collection_requested.connect(_on_collection_pressed)
	_recruit_screen.save_status_changed.connect(_update_save_status)
	$Margins.hide()


func _on_collection_pressed() -> void:
	if is_instance_valid(_collection_screen) or not _ensure_club():
		return
	_collection_screen = CollectionScreen.instantiate()
	add_child(_collection_screen)
	_collection_screen.setup(_store, _catalog)
	_collection_screen.back_requested.connect($Margins.show)
	$Margins.hide()


func _on_tactics_pressed() -> void:
	if is_instance_valid(_tactics_screen) or not _ensure_club():
		return
	_tactics_screen = TacticsScreen.instantiate()
	add_child(_tactics_screen)
	_tactics_screen.setup(_store)
	_tactics_screen.back_requested.connect($Margins.show)
	_tactics_screen.save_status_changed.connect(_update_save_status)
	$Margins.hide()



func _on_batting_practice_pressed() -> void:
	if is_instance_valid(_batting_screen) or not _ensure_club() or _store.growth == null:
		return
	_batting_screen = BattingScreen.instantiate()
	add_child(_batting_screen)
	_batting_screen.setup(_club, _catalog, _store.growth)
	_batting_screen.back_requested.connect($Margins.show)
	$Margins.hide()
