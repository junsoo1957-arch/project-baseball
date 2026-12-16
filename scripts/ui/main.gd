extends Control

const Kit = preload("res://scripts/ui/roster_kit.gd")
const Style = preload("res://scripts/ui/career_style.gd")

const Presentation = preload("res://scripts/ui/presentation.gd")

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
const CareerScreen = preload("res://scenes/career/career_screen.tscn")
const CareerStore = preload("res://scripts/infrastructure/career_store.gd")

const LeagueScreen = preload("res://scripts/ui/league_screen.gd")
const LeagueSession = preload("res://scripts/services/league_session.gd")
const MissionsScreen = preload("res://scripts/ui/missions_screen.gd")
const FacilitiesScreen = preload("res://scripts/ui/facilities_screen.gd")
const EquipmentScreen = preload("res://scripts/ui/equipment_screen.gd")
var _missions_screen: Control
var _facilities_screen: Control
var _equipment_screen: Control
var _league_screen: Control
var _batting_screen: Control
var _offline_screen: Control
var _tactics_screen: Control
var _recruit_screen: Control
var _collection_screen: Control
var _growth_screen: Control
var save_directory := ProfileStore.DEFAULT_DIRECTORY
var career_directory := CareerStore.DEFAULT_DIRECTORY
var _career_screen: Control
var _store: ProfileStore
var _save_screen: Control
var _balance_screen: Control
var _art_preview: Control
var _character_lab: Control
## Developer tools (settings panel, character lab) exist only in debug builds; release exports hide and refuse them.
var developer_enabled := OS.is_debug_build()
var _play_screen: Control
var _club: Club
var _match_screen: Control
var _team_screen: Control
var _catalog := PlayerCatalog.new()
var _player_ids := PackedStringArray()
var _player_index: int = 0

@onready var status_label: Label = %Status


func _ready() -> void:
	_style_settings()
	_apply_developer_gate()
	_show_build_info()
	child_entered_tree.connect(_safe_screen)
	resized.connect(_resize_safe_screens)
	_resize_safe_screens.call_deferred()
	for id in Presentation.current().options:
		if id == "vibration":
			continue
		var button := get_node("%" + str(id).capitalize()) as CheckButton
		button.set_pressed_no_signal(Presentation.current().options[id])
		button.toggled.connect(_set_option.bind(id, button))
	# PB-GAMEPLAY-002-R1: Vibration off, weak, normal, strong.
	for level in Presentation.VIBRATION_LEVELS.size():
		%Vibration.add_item(tr("Vibration: " + Presentation.VIBRATION_LEVELS[level]))
	%Vibration.select(Presentation.current().vibration_level if Presentation.current().options["vibration"] else 0)
	%Vibration.item_selected.connect(_set_vibration)
	if not _catalog.load_files():
		%SaveStatus.text = Presentation.status(_catalog.last_error)
		%Lobby.notice(%SaveStatus.text)
		return
	if not _catalog.enable_signatures():
		%SaveStatus.text = Presentation.status(_catalog.last_error)
		%Lobby.notice(%SaveStatus.text)
		return
	if OS.is_debug_build() and save_directory == ProfileStore.DEFAULT_DIRECTORY:
		save_directory = "user://profile-dev"
	_store = ProfileStore.new(_catalog, save_directory)
	if _store.dev_allowed():
		var debug_button := Button.new()
		debug_button.text = "DEV · 테스트 재화 및 선수"
		Kit.paint(debug_button, "Glass")
		%SettingsPanel.add_child(debug_button)
		debug_button.pressed.connect(_open_dev_tools)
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
	status_label.text = tr("System check passed.")


func _on_test_players_pressed() -> void:
	if _player_ids.is_empty():
		if not _catalog.load_files():
			%PlayerDetails.text = _catalog.last_error
			return
		_player_ids = _catalog.player_ids()
		if _player_ids.is_empty():
			%PlayerDetails.text = tr("No test players found.")
			return

	var player := _catalog.find_player(_player_ids[_player_index])
	_player_index = (_player_index + 1) % _player_ids.size()
	var lines := PackedStringArray([
		tr(str(player["name"])),
		"%s · %s · Grade %s" % [player["role"].capitalize(), player["position"], player["grade"]]
	])
	for skill in player["skills"]:
		lines.append("%s  %d" % [tr(skill.capitalize()), player["skills"][skill]])
	%PlayerDetails.text = "\n".join(lines)
	%TestPlayers.text = tr("NEXT PLAYER")


func _ensure_club() -> bool:
	if _club != null:
		return true
	%SaveStatus.text = tr("Open SAVE DATA to check the local profile.")
	%Lobby.notice(%SaveStatus.text)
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
	_team_screen.show_club(_club, _catalog, _store.growth, _store)
	if not _store.tutorial_snapshot()["done"].has("team"):
		_store.tutorial_command("team")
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
		status_label.text = tr("Could not load the away club.")
		return null
	away.club_id = "test-silver-ridge"
	away.club_name = "Silver Ridge Owls"
	return away


func _on_lobby_route(route: StringName) -> void:
	match route:
		&"equipment": _on_equipment_pressed()
		&"facilities": _on_facilities_pressed()
		&"missions": _on_missions_pressed()
		&"tutorial": _on_tutorial_pressed()
		&"league": _on_league_pressed()
		&"manual": _on_play_match_pressed("manual")
		&"auto": _on_play_match_pressed("auto")
		&"match": _on_play_match_pressed()
		&"settings": _toggle_settings()
		&"home": _show_home()
		&"team": _on_my_team_pressed()
		&"recruit": _on_recruit_pressed()
		&"growth": _on_growth_pressed()
		&"collection": _on_collection_pressed()
		&"practice": _on_batting_practice_pressed()
		&"tactics": _on_tactics_pressed()
		&"rewards": _on_offline_rewards_pressed()
		&"career": _open_career()


func _open_career() -> void:
	if is_instance_valid(_career_screen):
		return
	_career_screen = CareerScreen.instantiate()
	_career_screen.save_directory = career_directory
	_career_screen.back_requested.connect(_close_career)
	add_child(_career_screen)
	$Margins.hide()


func _close_career() -> void:
	remove_child(_career_screen)
	_career_screen.queue_free()
	_career_screen = null
	_show_home()
	$Margins.show()


func _on_facilities_pressed() -> void:
	if is_instance_valid(_facilities_screen) or not _ensure_club():
		return
	var screen := FacilitiesScreen.new()
	_facilities_screen = screen
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.setup(_store)
	screen.back_requested.connect(_close_facilities_screen)
	add_child(screen)
	$Margins.hide()

func _close_facilities_screen() -> void:
	if is_instance_valid(_facilities_screen):
		remove_child(_facilities_screen)
		_facilities_screen.queue_free()
	_facilities_screen = null
	_update_save_status()
	$Margins.show()

func _on_equipment_pressed() -> void:
	if is_instance_valid(_equipment_screen) or not _ensure_club():
		return
	if not _store.initialize_equipment():
		%Lobby.notice(_store.status)
		return
	var screen := EquipmentScreen.new()
	_equipment_screen = screen
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.back_requested.connect(_close_equipment_screen)
	screen.setup(_store, _catalog)
	add_child(screen)
	$Margins.hide()


func _close_equipment_screen() -> void:
	if is_instance_valid(_equipment_screen):
		remove_child(_equipment_screen)
		_equipment_screen.queue_free()
	_equipment_screen = null
	_update_save_status()
	$Margins.show()


func _on_league_pressed() -> void:
	if is_instance_valid(_league_screen) or not _ensure_club():
		return
	var session := LeagueSession.new()
	if not session.open(_store, _catalog):
		%Lobby.notice(session.last_error)
		return
	var screen := LeagueScreen.new()
	_league_screen = screen
	screen.name = "LeagueScreen"
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.bind_session(session, _club.club_id, _catalog)
	screen.back_requested.connect(_close_league_screen)
	add_child(screen)
	$Margins.hide()


func _close_league_screen() -> void:
	if is_instance_valid(_league_screen):
		remove_child(_league_screen)
		_league_screen.queue_free()
	_league_screen = null
	_update_save_status()
	$Margins.show()


func _on_play_match_pressed(mode := "") -> void:
	if is_instance_valid(_play_screen) or not _ensure_club():
		return
	if _store.growth == null:
		%SaveStatus.text = tr("Invalid growth settings. Match cannot start.")
		%Lobby.notice(%SaveStatus.text)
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
	if mode in ["auto", "manual"]:
		_play_screen.launch_mode(mode)
	elif not mode.is_empty():
		_play_screen.select_mode(mode)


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
	_update_save_status()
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
		%SaveStatus.text = tr("Growth or economy settings are invalid.")
		return
	_growth_screen = GrowthScreen.instantiate()
	add_child(_growth_screen)
	_growth_screen.back_requested.connect($Margins.show)
	_growth_screen.save_status_changed.connect(_update_save_status)
	_growth_screen.setup(_store, _catalog)
	$Margins.hide()


func _update_save_status() -> void:
	%SaveStatus.text = Presentation.status(_store.status)
	if _club == null:
		%Lobby.notice(%SaveStatus.text)
		return
	var record: Dictionary = _store.snapshot()["matches"]
	var summary := tr("%d W  /  %d L  /  %d D") % [record["wins"], record["losses"], record["draws"]]
	%Lobby.present(tr(_club.club_name), summary, _lineup_rating(), _store.gold(), _store.offline_status()["gold"])
	%Lobby.notice("")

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
	_collection_screen.save_status_changed.connect(_update_save_status)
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


func _toggle_settings() -> void:
	if %SettingsView.visible:
		_show_home()
	else:
		%Lobby.hide()
		%SettingsView.show()
		%SettingsScroll.scroll_vertical = 0


## PB-UI-009: the settings view in the shared navy page look (backdrop, header with the icon back button, grouped
## glass panels). The same nodes and unique names stay in place, so every connection and test path still works.
func _style_settings() -> void:
	var view: MarginContainer = %SettingsView
	view.add_theme_constant_override("margin_top", 0)
	view.add_theme_constant_override("margin_bottom", 0)
	var backdrop := Kit.backdrop()
	view.add_child(backdrop)
	view.move_child(backdrop, 0)
	Kit.cap_width(view, 16)
	var panel: VBoxContainer = %SettingsPanel
	panel.add_theme_constant_override("separation", 12)
	var head := HBoxContainer.new()
	head.name = "SettingsHeader"
	head.add_theme_constant_override("separation", 10)
	head.custom_minimum_size.y = 76
	panel.add_child(head)
	Kit.back_button(%SettingsBack)
	%SettingsBack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for node in [%SettingsBack, %SettingsTitle]:
		node.reparent(head, false)
		node.owner = self
	Kit.text(%SettingsTitle, 30, Color.WHITE, true)
	%SettingsTitle.autowrap_mode = TextServer.AUTOWRAP_OFF
	%SettingsTitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	%SettingsTitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Kit.text(%BuildInfo, 17, Kit.MUTED)
	var order: Array = [head, %BuildInfo]
	for group in [["Sound and vibration", [%Sound, %Vibration]], ["Screen", [%Shake, %Effects]], ["Data", [%SaveData]]]:
		var card := Kit.panel(14)
		card.name = str(group[0]).to_pascal_case() + "Group"
		panel.add_child(card)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 8)
		card.add_child(column)
		column.add_child(Kit.section(tr(group[0])))
		for node in group[1]:
			node.reparent(column, false)
			node.owner = self
		order.append(card)
	order.append_array([%Developer, %DeveloperPanel, %SaveStatus])
	for index in order.size():
		panel.move_child(order[index], index)
	for toggle in [%Sound, %Shake, %Effects]:
		toggle.focus_mode = Control.FOCUS_NONE
		toggle.add_theme_font_size_override("font_size", 21)
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			toggle.add_theme_stylebox_override(state, Style.flat(Color(1, 1, 1, 0.06 if state != "hover" else 0.1), 16, 16, 8))
		for key in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			toggle.add_theme_color_override(key, Color.WHITE)
	Kit.style_option(%Vibration)
	%Vibration.custom_minimum_size.y = 64
	Kit.paint(%SaveData, "Menu")
	Kit.paint(%Developer, "Glass")
	for button in %DeveloperPanel.get_children():
		if button is Button:
			Kit.paint(button, "Glass")
		elif button is Label:
			Kit.text(button, 18, Kit.MUTED)
	Kit.text(%SaveStatus, 18, Kit.MUTED)


func _show_home() -> void:
	%SettingsView.hide()
	%Lobby.show()


func _toggle_developer() -> void:
	if not developer_enabled:
		_apply_developer_gate()
		return
	%DeveloperPanel.visible = not %DeveloperPanel.visible


func _apply_developer_gate() -> void:
	%Developer.visible = developer_enabled
	if not developer_enabled:
		%DeveloperPanel.hide()


## PB-DEV-001: character lab. The catalog is read-only here and the profile store is never passed in.
func _open_character_lab() -> void:
	if not developer_enabled or not %DeveloperPanel.is_visible_in_tree() or is_instance_valid(_character_lab):
		return
	var lab: Control = preload("res://scripts/ui/dev/character_lab.gd").new()
	lab.name = "CharacterLab"
	if not lab.setup(_catalog):
		lab.free()
		return
	_character_lab = lab
	add_child(lab)
	lab.back_requested.connect($Margins.show)
	$Margins.hide()


func _set_option(value: bool, id: String, button: CheckButton) -> void:
	if not Presentation.current().save_option(id, value):
		button.set_pressed_no_signal(Presentation.current().options[id])
		%SaveStatus.text = tr("Settings could not be saved.")


func _set_vibration(level: int) -> void:
	if not Presentation.current().save_vibration_level(level):
		%Vibration.select(Presentation.current().vibration_level if Presentation.current().options["vibration"] else 0)
		%SaveStatus.text = tr("Settings could not be saved.")
		return
	# A short sample at the chosen strength (Android only; nothing elsewhere).
	Presentation.current().haptic("hit", "practice", "settings-%d-%d" % [level, Time.get_ticks_msec()])


func _safe_screen(child: Node) -> void:
	if child is not Control:
		return
	var safe := Presentation.safe_insets(get_viewport())
	child.offset_left = safe.x
	child.offset_top = safe.y
	child.offset_right = -safe.z
	child.offset_bottom = -safe.w


func _resize_safe_screens() -> void:
	for child in get_children():
		_safe_screen(child)


func _lineup_rating() -> String:
	if _store.growth == null:
		return "—"
	var total := 0.0
	var count := 0
	for position in _club.batting_order() + PackedStringArray([_club.pitcher_position]):
		var card := _club.find_card(_club.starter_id(position))
		if card == null:
			continue
		var skills := _store.growth.effective_skills(_catalog.find_player(card.player_id), card.level, card.card_instance_id, _club.club_id)
		for skill in skills:
			total += float(skills[skill])
			count += 1
	return "%.1f" % (total / maxi(1, count))


func _on_effect_preview_pressed() -> void:
	_on_batting_practice_pressed()
	if is_instance_valid(_batting_screen):
		_batting_screen.show_effect_preview()



func _show_build_info() -> void:
	var version: String = ProjectSettings.get_setting("application/config/version", "—")
	var source: Variant = null
	const BuildPath := "res://data/ui/android_build.json"
	if FileAccess.file_exists(BuildPath):
		source = JSON.parse_string(FileAccess.get_file_as_string(BuildPath))
	var version_code := "—"
	var run := "—"
	var commit := "—"
	if source is Dictionary and source.get("version") == version:
		version_code = str(source.get("version_code", "—"))
		var number := str(source.get("run_number", ""))
		if not number.is_empty():
			run = "#" + number + " / " + str(source.get("run_attempt", "—"))
		commit = str(source.get("commit", "—")).left(12)
	elif OS.has_feature("editor"):
		var preset := ConfigFile.new()
		if preset.load("res://export_presets.cfg") == OK:
			version_code = str(preset.get_value("preset.0.options", "version/code", "—"))
	%BuildInfo.text = tr("Development version %s · Android build %s\nGitHub run %s · Commit %s") % [version, version_code, run, commit]


func _open_art_preview() -> void:
	if not %DeveloperPanel.is_visible_in_tree() or is_instance_valid(_art_preview):
		return
	_art_preview = preload("res://scripts/ui/r3_art_preview.gd").new()
	_art_preview.name = "R3ArtPreview"
	_art_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_art_preview)
	_art_preview.back_requested.connect($Margins.show)
	$Margins.hide()

func _on_missions_pressed() -> void:
	if is_instance_valid(_missions_screen) or not _ensure_club():
		return
	var screen := MissionsScreen.new()
	_missions_screen = screen
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.setup(_store)
	screen.back_requested.connect(_close_missions_screen)
	add_child(screen)
	$Margins.hide()

func _close_missions_screen() -> void:
	if is_instance_valid(_missions_screen):
		remove_child(_missions_screen)
		_missions_screen.queue_free()
	_missions_screen = null
	_update_save_status()
	$Margins.show()

var _tutorial_screen: Control
func _on_tutorial_pressed() -> void:
	if is_instance_valid(_tutorial_screen) or not _ensure_club():
		return
	var screen = preload("res://scripts/ui/tutorial_screen.gd").new()
	_tutorial_screen = screen
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.setup(_store)
	screen.back_requested.connect(_close_tutorial_screen)
	screen.route_requested.connect(_tutorial_route)
	add_child(screen)
	$Margins.hide()
func _close_tutorial_screen() -> void:
	if is_instance_valid(_tutorial_screen):
		remove_child(_tutorial_screen)
		_tutorial_screen.queue_free()
	_tutorial_screen = null
	_update_save_status()
	$Margins.show()
func _tutorial_route(route: StringName) -> void:
	_close_tutorial_screen()
	_on_lobby_route(route)


func _open_dev_tools() -> void:
	if _store == null or not _store.dev_allowed():
		return
	var dialog := AcceptDialog.new()
	dialog.title = "DEV ONLY · 별도 테스트 저장"
	var content := VBoxContainer.new()
	dialog.add_child(content)
	var message := Label.new()
	message.text = "테스트 프로필 전용"
	content.add_child(message)
	var gold_button := Button.new()
	gold_button.text = "골드 +1,000,000"
	gold_button.custom_minimum_size = Vector2(280, 56)
	content.add_child(gold_button)
	gold_button.pressed.connect(func():
		_store.dev_grant_gold()
		message.text = _store.status
		_update_save_status())
	var cards_button := Button.new()
	cards_button.text = "미보유 시그니처 6종 지급"
	cards_button.custom_minimum_size = Vector2(280, 56)
	content.add_child(cards_button)
	cards_button.pressed.connect(func():
		_store.dev_grant_signatures()
		message.text = _store.status
		_update_save_status())
	add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(320, 240))
