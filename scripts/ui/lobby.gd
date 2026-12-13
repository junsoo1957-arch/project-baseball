extends Control
## Displays prepared values and emits navigation intents. Domain and persistence stay in Main.
## PB-UI-004: navy and gold design system (lobby_theme.gd), club identity header, lineup rating
## strip, idle hero batter and portrait layout that keeps every control on screen.

signal route_requested(route: StringName)

const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const LobbyTheme := preload("res://scripts/ui/lobby_theme.gd")
const Approved := preload("res://scripts/ui/approved_ui.gd")

## Every destination appears exactly once on the lobby.
const BUTTON_ROUTES := {
	"Settings": &"settings", "PlayMatch": &"manual", "AutoMatch": &"auto",
	"OfflineRewards": &"rewards", "TutorialShortcut": &"tutorial", "BattingPractice": &"practice",
	"TeamTactics": &"tactics", "PlayerCollection": &"collection", "EquipmentShortcut": &"equipment", "Career": &"career",
	"FacilitiesShortcut": &"facilities", "MissionsShortcut": &"missions",
	"HomeTab": &"home", "MatchTab": &"match", "MyTeam": &"team",
	"RecruitPlayers": &"recruit", "PlayerGrowth": &"growth", "LeagueTab": &"league",
}
const MAX_WIDTH := 760
## The stage keeps at least this height; below it the body scrolls instead of squeezing the art.
const STAGE_MIN := 520.0
## Hero batter height as a share of the stage, capped by the content width.
const HERO_SHARE := 0.6


func _ready() -> void:
	%ClubPanel.add_theme_stylebox_override("panel", LobbyTheme.panel("Panel", 20, 8))
	%PowerPanel.add_theme_stylebox_override("panel", LobbyTheme.panel("Panel", 18, 8))
	var wallet := LobbyTheme.panel("Panel", 28, 8)
	wallet.border_color = LobbyTheme.GOLD_500
	wallet.bg_color = Color(LobbyTheme.NAVY_950, 0.9)
	%WalletPanel.add_theme_stylebox_override("panel", wallet)
	var navigation := LobbyTheme.panel("Panel", 0, 6)
	navigation.bg_color = Color(LobbyTheme.NAVY_950, 0.98)
	navigation.set_border_width_all(0)
	navigation.border_width_top = 2
	navigation.border_color = LobbyTheme.GOLD_700
	navigation.shadow_size = 16
	navigation.content_margin_left = 6
	navigation.content_margin_right = 6
	navigation.content_margin_top = 10
	navigation.content_margin_bottom = 12
	%Navigation.add_theme_stylebox_override("panel", navigation)
	LobbyTheme.heading(%ClubName, LobbyTheme.TITLE + 2, LobbyTheme.TEXT, 6)
	LobbyTheme.body(%ClubRecord, LobbyTheme.BODY - 1, LobbyTheme.GOLD_300)
	LobbyTheme.heading(%Wallet, LobbyTheme.TITLE, LobbyTheme.GOLD_300, 5)
	LobbyTheme.body(%PowerTitle, LobbyTheme.BODY, LobbyTheme.TEXT_DIM)
	%PowerTitle.text = tr("Lineup rating")
	LobbyTheme.heading(%ClubPower, 30, LobbyTheme.GOLD_300, 6)
	LobbyTheme.heading(%MatchCaption, LobbyTheme.BODY, LobbyTheme.GOLD_300, 5)
	%MatchCaption.text = tr("Start a match")
	Approved.gauge(%PowerGauge)
	%Settings.add_theme_constant_override("icon_max_width", 50)
	%Settings.accessibility_name = tr("Settings")
	%Settings.tooltip_text = tr("Settings")
	for name_key in BUTTON_ROUTES:
		var control := get_node("%" + name_key) as Button
		control.pressed.connect(route_requested.emit.bind(BUTTON_ROUTES[name_key]))
	resized.connect(_layout)
	_layout()


func present(club_name: String, record: String, rating: String, gold: int, reward: int) -> void:
	%ClubName.text = club_name
	%ClubRecord.text = "%s  %s" % [tr("Club record"), record]
	%ClubPower.text = rating
	%PowerPanel.accessibility_name = tr("Lineup rating %s") % rating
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
	var inset := maxi(LobbyTheme.EDGE, ceili((size.x - MAX_WIDTH) * .5))
	for container in [%Header, %Body]:
		container.add_theme_constant_override("margin_left", inset)
		container.add_theme_constant_override("margin_right", inset)
	%Navigation.custom_minimum_size.y = LobbyTheme.NAV_HEIGHT
	# Narrow canvases get a smaller wallet and caption so the club name keeps its room.
	var narrow := size.x - 2 * inset < 600
	%WalletPanel.custom_minimum_size.x = 150 if narrow else 176
	# Tall phones grow the actions a little, then the stage takes the rest. Short windows scroll.
	var room := size.y - LobbyTheme.NAV_HEIGHT - _body_height(LobbyTheme.ACTION_HEIGHT, LobbyTheme.TILE_HEIGHT)
	var extra := maxf(0.0, room - size.x * 1.25)
	var action := LobbyTheme.ACTION_HEIGHT + minf(extra * 0.4, 24.0)
	var tile := LobbyTheme.TILE_HEIGHT + minf(extra * 0.3, 20.0)
	for button in [%PlayMatch, %AutoMatch]:
		button.custom_minimum_size.y = action
	for button in %Menu.get_children():
		button.custom_minimum_size.y = tile
	var stage := maxf(STAGE_MIN, size.y - LobbyTheme.NAV_HEIGHT - _body_height(action, tile))
	%Stage.custom_minimum_size.y = stage
	var header: float = %Header.get_combined_minimum_size().y
	%TopShade.offset_bottom = header + 90
	var dock_top := header + 14
	%LeftDock.position = Vector2(inset, dock_top)
	%RightDock.position = Vector2(size.x - inset - LobbyTheme.BADGE_SIZE.x, dock_top)
	_place_hero(stage, inset, dock_top)


## The batter stands left of the plate with the whole figure, bat included, inside the stage and
## clear of the header and the left badges.
func _place_hero(stage: float, inset: int, dock_top: float) -> void:
	var texture: Texture2D = %Mascot.texture
	var aspect := 0.951 if texture == null else float(texture.get_width()) / texture.get_height()
	var content := size.x - 2 * inset
	var top_room: float = dock_top + %LeftDock.get_combined_minimum_size().y * 0.55
	var height := minf(stage * HERO_SHARE, stage - top_room - 10)
	# Taller stages (20:9 phones) let the batter take a little more width so it does not look lost.
	var share := clampf(0.58 + (stage / content - 1.2) * 0.2, 0.58, 0.68)
	height = minf(height, content * share / aspect)
	var width := height * aspect
	%Mascot.size = Vector2(width, height)
	var left := clampf(size.x * 0.5 - width * 0.78, inset, size.x - inset - width)
	%Mascot.position = Vector2(left, stage - height - 14)


func _body_height(action: float, tile: float) -> float:
	var rows := %Body.get_node("Rows") as VBoxContainer
	var gap := rows.get_theme_constant("separation")
	var notice: float = %Notice.get_combined_minimum_size().y + gap if %Notice.visible else 0.0
	var caption: float = %MatchCaption.get_combined_minimum_size().y + gap
	return caption + action + gap + tile + notice + %Body.get_theme_constant("margin_top") + %Body.get_theme_constant("margin_bottom")
