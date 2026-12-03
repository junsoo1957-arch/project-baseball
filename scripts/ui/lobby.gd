extends Control
## Displays prepared values and emits navigation intents. Domain and persistence stay in Main.

signal route_requested(route: StringName)

const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Clubhouse := preload("res://scripts/ui/clubhouse_theme.gd")

const BUTTON_ROUTES := {
	"Settings": &"settings", "PlayMatch": &"manual", "AutoMatch": &"auto",
	"OfflineRewards": &"rewards", "PlayerCollection": &"collection",
	"TeamTactics": &"tactics", "BattingPractice": &"practice", "HomeTab": &"home",
	"MatchTab": &"match", "MyTeam": &"team", "RecruitPlayers": &"recruit",
	"PlayerGrowth": &"growth", "RosterTile": &"team",
	"RecruitTile": &"recruit", "GrowthTile": &"growth",
}


func _ready() -> void:
	%ClubPanel.add_theme_stylebox_override("panel", Tokens.panel(Tokens.INK, Tokens.BORDER))
	%WalletPanel.add_theme_stylebox_override("panel", Tokens.panel(Tokens.PANEL, Color("#526344")))
	%RecordPanel.add_theme_stylebox_override("panel", Tokens.panel(Tokens.PANEL, Color("#4d80b3"), 10))
	%Navigation.add_theme_stylebox_override("panel", Tokens.panel(Tokens.INK, Tokens.BORDER))
	Clubhouse.button(%Settings, "Neutral", preload("res://art/r5/icons/settings.png"))
	%Settings.accessibility_name = tr("Settings")
	for name_key in BUTTON_ROUTES:
		var control := get_node("%" + name_key) as Button
		control.pressed.connect(route_requested.emit.bind(BUTTON_ROUTES[name_key]))
	# The bottom navigation owns team, recruit and growth destinations.
	for duplicate in [%RosterTile, %RecruitTile, %GrowthTile]:
		duplicate.hide()
	var league := Button.new()
	league.name = "LeagueSeason"
	league.text = tr("LEAGUE SEASON")
	league.custom_minimum_size.y = Tokens.TARGET
	Clubhouse.button(league, "Primary")
	var content := $Insets/Layout/Scroll/Content
	content.add_child(league)
	content.move_child(league, content.get_node("Match").get_index() + 1)
	league.pressed.connect(route_requested.emit.bind(&"league"))
	# Put the reward immediately after the league, then group management shortcuts.
	content.move_child(%OfflineRewards, league.get_index() + 1)
	var management := GridContainer.new()
	management.name = "ManagementGrid"
	management.columns = 2
	management.add_theme_constant_override("h_separation", 6)
	management.add_theme_constant_override("v_separation", 6)
	content.add_child(management)
	content.move_child(management, %OfflineRewards.get_index() + 1)
	var equipment := Button.new()
	equipment.text = "장비 관리"
	equipment.custom_minimum_size.y = Tokens.TARGET
	Clubhouse.button(equipment, "Primary")
	equipment.name = "EquipmentShortcut"
	equipment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	management.add_child(equipment)
	equipment.pressed.connect(route_requested.emit.bind(&"equipment"))
	var facilities := Button.new()
	facilities.text = "구단 시설"
	facilities.custom_minimum_size.y = Tokens.TARGET
	Clubhouse.button(facilities, "Primary")
	facilities.name = "FacilitiesShortcut"
	facilities.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	management.add_child(facilities)
	facilities.pressed.connect(route_requested.emit.bind(&"facilities"))
	var missions := Button.new()
	missions.text = "미션 · 업적"
	missions.custom_minimum_size.y = Tokens.TARGET
	Clubhouse.button(missions, "Primary")
	missions.name = "MissionsShortcut"
	missions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	management.add_child(missions)
	missions.pressed.connect(route_requested.emit.bind(&"missions"))
	var tutorial := Button.new()
	tutorial.text = "신인 구단 가이드"
	tutorial.custom_minimum_size.y = Tokens.TARGET
	Clubhouse.button(tutorial, "Primary")
	tutorial.name = "TutorialShortcut"
	tutorial.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	management.add_child(tutorial)
	tutorial.pressed.connect(route_requested.emit.bind(&"tutorial"))
	resized.connect(_layout)
	_layout()


func present(club_name: String, record: String, rating: String, gold: int, reward: int) -> void:
	%ClubName.text = club_name
	%ClubRecord.text = record
	%ClubPower.text = tr("Lineup rating %s") % rating
	%Wallet.text = tr("GOLD  %d") % gold if gold >= 0 else tr("GOLD —")
	%OfflineRewards.set_subtitle(tr("Ready to claim  +%d GOLD") % reward if reward > 0 else tr("No reward ready"))


func notice(message: String) -> void:
	%Notice.text = message
	%Notice.visible = not message.is_empty()


func _layout() -> void:
	var inset := maxi(Tokens.EDGE, ceili((size.x - Tokens.MAX_WIDTH) * .5))
	$Insets.add_theme_constant_override("margin_left", inset)
	$Insets.add_theme_constant_override("margin_right", inset)
	%Hero.custom_minimum_size.y = clampf(size.y * 0.29, 220, 450)
	%PlayMatch.custom_minimum_size.y = Tokens.ACTION_HEIGHT
	%AutoMatch.custom_minimum_size.y = Tokens.ACTION_HEIGHT
	%Navigation.custom_minimum_size.y = Tokens.NAV_HEIGHT
	%Settings.custom_minimum_size = Vector2.ONE * Tokens.TARGET
	for tile in [%RosterTile, %RecruitTile, %GrowthTile, %PlayerCollection, %TeamTactics]:
		tile.custom_minimum_size.y = Tokens.TILE_HEIGHT
	%OfflineRewards.custom_minimum_size.y = Tokens.REWARD_HEIGHT
