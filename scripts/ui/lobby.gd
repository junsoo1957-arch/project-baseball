extends Control
## Displays prepared values and emits navigation intents. Domain and persistence stay in Main.

signal route_requested(route: StringName)

const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Approved := preload("res://scripts/ui/approved_ui.gd")

## Every destination appears exactly once on the lobby.
const BUTTON_ROUTES := {
	"Settings": &"settings", "PlayMatch": &"manual", "AutoMatch": &"auto",
	"OfflineRewards": &"rewards", "TutorialShortcut": &"tutorial", "BattingPractice": &"practice",
	"TeamTactics": &"tactics", "PlayerCollection": &"collection", "EquipmentShortcut": &"equipment",
	"FacilitiesShortcut": &"facilities", "MissionsShortcut": &"missions",
	"HomeTab": &"home", "MatchTab": &"match", "MyTeam": &"team",
	"RecruitPlayers": &"recruit", "PlayerGrowth": &"growth", "LeagueTab": &"league",
}


func _ready() -> void:
	%ClubPanel.add_theme_stylebox_override("panel", _glass(18, 12))
	%RecordPanel.add_theme_stylebox_override("panel", _glass(18, 10))
	var wallet := _glass(26, 8)
	wallet.border_color = Color("#b08a3e")
	%WalletPanel.add_theme_stylebox_override("panel", wallet)
	var navigation := Tokens.panel(Color(0.02, 0.06, 0.15, 0.97), Color("#3f72b3"), 0)
	navigation.set_corner_radius(CORNER_TOP_LEFT, 26)
	navigation.set_corner_radius(CORNER_TOP_RIGHT, 26)
	navigation.border_width_bottom = 0
	navigation.shadow_color = Color(0, 0, 0, 0.5)
	navigation.shadow_size = 14
	navigation.content_margin_top = 10
	navigation.content_margin_bottom = 12
	%Navigation.add_theme_stylebox_override("panel", navigation)
	Approved.gauge(%PowerGauge)
	%Settings.add_theme_constant_override("icon_max_width", 54)
	%Settings.accessibility_name = tr("Settings")
	%Settings.tooltip_text = tr("Settings")
	for name_key in BUTTON_ROUTES:
		var control := get_node("%" + name_key) as Button
		control.pressed.connect(route_requested.emit.bind(BUTTON_ROUTES[name_key]))
	resized.connect(_layout)
	_layout()


func present(club_name: String, record: String, rating: String, gold: int, reward: int) -> void:
	%ClubName.text = club_name
	%ClubRecord.text = record
	%ClubPower.text = tr("Lineup rating %s") % rating
	%PowerGauge.value = rating.to_float() if rating.is_valid_float() else 0.0
	%Wallet.text = Tokens.grouped(gold) if gold >= 0 else "—"
	%WalletPanel.tooltip_text = tr("GOLD  %d") % gold if gold >= 0 else tr("GOLD —")
	%WalletPanel.accessibility_name = %WalletPanel.tooltip_text
	%OfflineRewards.set_subtitle(tr("Ready to claim  +%d GOLD") % reward if reward > 0 else tr("No reward ready"))
	%OfflineRewards.set_alert("+" + Tokens.grouped(reward) if reward > 0 else "")


func notice(message: String) -> void:
	%Notice.text = message
	%Notice.visible = not message.is_empty()
	_layout()


func _layout() -> void:
	var inset := maxi(Tokens.EDGE, ceili((size.x - Tokens.MAX_WIDTH) * .5))
	for container in [%Header, %Body]:
		container.add_theme_constant_override("margin_left", inset)
		container.add_theme_constant_override("margin_right", inset)
	%Navigation.custom_minimum_size.y = Tokens.NAV_HEIGHT
	# Tall phones first enlarge the actions, then the stage takes the rest. Short windows scroll.
	var room := size.y - Tokens.NAV_HEIGHT - _body_height(Tokens.ACTION_HEIGHT, Tokens.TILE_HEIGHT)
	var extra := maxf(0.0, room - size.x * Tokens.STAGE_MAX_RATIO)
	var action := Tokens.ACTION_HEIGHT + minf(extra * 0.45, 40.0)
	var tile := Tokens.TILE_HEIGHT + minf(extra * 0.35, 28.0)
	for button in [%PlayMatch, %AutoMatch]:
		button.custom_minimum_size.y = action
	for button in %Menu.get_children():
		button.custom_minimum_size.y = tile
	var stage := maxf(Tokens.STAGE_MIN, size.y - Tokens.NAV_HEIGHT - _body_height(action, tile))
	%Stage.custom_minimum_size.y = stage
	var dock_top: float = %Header.get_combined_minimum_size().y + 18
	%LeftDock.position = Vector2(inset, dock_top)
	%RightDock.position = Vector2(size.x - inset - Tokens.BADGE_SIZE.x, dock_top)
	# Batter stands left of the plate (image centre) with the feet just above the fade.
	var height := minf(stage * 0.5, size.x * 0.54 / 0.951)
	var width := height * 0.951
	%Mascot.size = Vector2(width, height)
	%Mascot.position = Vector2(size.x * 0.5 - width * 0.9, stage - height - 6)


func _body_height(action: float, tile: float) -> float:
	var rows := %Body.get_node("Rows") as VBoxContainer
	var gap := rows.get_theme_constant("separation")
	var notice: float = %Notice.get_combined_minimum_size().y + gap if %Notice.visible else 0.0
	return action + gap + tile + notice + %Body.get_theme_constant("margin_top") + %Body.get_theme_constant("margin_bottom")


func _glass(radius: int, padding: int) -> StyleBoxFlat:
	var style := Tokens.panel(Color(0.03, 0.09, 0.2, 0.84), Color("#4a7cba"), radius)
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0, 3)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, padding)
	return style
