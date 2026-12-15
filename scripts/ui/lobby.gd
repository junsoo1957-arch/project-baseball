extends Control
## Displays prepared values and emits navigation intents. Domain and persistence stay in Main.
## PB-UI-004 layout (club identity header, lineup rating strip, idle hero batter, every control on screen),
## drawn since PB-UI-007 in the official career design system (career_style.gd).

signal route_requested(route: StringName)

const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const LobbyTheme := preload("res://scripts/ui/lobby_theme.gd")
const Style := preload("res://scripts/ui/career_style.gd")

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
	_restyle()
	%Settings.add_theme_constant_override("icon_max_width", 46)
	%Settings.accessibility_name = tr("Settings")
	%Settings.tooltip_text = tr("Settings")
	for name_key in BUTTON_ROUTES:
		var control := get_node("%" + name_key) as Button
		control.pressed.connect(route_requested.emit.bind(BUTTON_ROUTES[name_key]))
	resized.connect(_layout)
	_layout()


## PB-UI-007: the career design system (career_style.gd). A navy stage with the club, the lineup rating and the
## batter over a dimmed stadium photo, then plain white cards on the light page and a white tab bar.
## No gold rims, gloss, outlines or logo plates.
func _restyle() -> void:
	$Backdrop.texture = null
	var page := ColorRect.new()
	page.color = Style.PAGE
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(page)
	move_child(page, 0)
	var stage_fill := ColorRect.new()
	stage_fill.color = Style.NAVY
	stage_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	%Stage.add_child(stage_fill)
	%Stage.move_child(stage_fill, 0)
	$Layout/Scroll/Page/Stage/Field/Stadium.modulate = Color(1, 1, 1, 0.42)
	$Layout/Scroll/Page/Stage/Field/Stadium/ScoreboardLogo.hide()
	%TopShade.texture = _shade(Color(Style.NAVY, 0.92), Color(Style.NAVY, 0.0))
	$Layout/Scroll/Page/Stage/BottomShade.texture = _shade(Color(Style.NAVY, 0.0), Style.NAVY)
	%ClubPanel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_text(%ClubName, 30, Style.ON_NAVY, true)
	_text(%ClubRecord, 18, Style.ON_NAVY_MUTED)
	%WalletPanel.add_theme_stylebox_override("panel", Style.flat(Color(1, 1, 1, 0.14), 28, 14, 6))
	_text(%Wallet, 23, Style.ON_NAVY, true)
	%PowerPanel.add_theme_stylebox_override("panel", Style.flat(Color(1, 1, 1, 0.1), 18, 18, 8))
	$Layout/Scroll/Page/Stage/Header/Rows/PowerPanel/PowerRow/PowerIcon.hide()
	_text(%PowerTitle, 19, Style.ON_NAVY_MUTED)
	%PowerTitle.text = tr("Lineup rating")
	_text(%ClubPower, 27, Style.ON_NAVY, true)
	_gauge(%PowerGauge)
	_text(%MatchCaption, 24, Style.INK, true)
	%MatchCaption.text = tr("Start a match")
	_text(%Notice, 18, Style.HOLD_INK)
	%Notice.add_theme_stylebox_override("normal", Style.flat(Style.HOLD, 14, 18, 10))
	var tabs := Style.flat(Style.CARD, 0, 8, 8)
	tabs.corner_radius_top_left = 26
	tabs.corner_radius_top_right = 26
	tabs.content_margin_bottom = 12
	tabs.shadow_color = Color(Style.NAVY, 0.08)
	tabs.shadow_size = 14
	%Navigation.add_theme_stylebox_override("panel", tabs)
	var settings := Style.flat(Color(1, 1, 1, 0.14), 32, 8, 8)
	for state in ["normal", "hover", "pressed", "focus"]:
		%Settings.add_theme_stylebox_override(state, settings if state != "focus" else StyleBoxEmpty.new())
	%Settings.flat = false


static func _text(label: Label, size: int, color: Color, strong := false) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 0)
	label.remove_theme_color_override("font_outline_color")
	if strong:
		label.add_theme_font_override("font", Style.bold())


static func _shade(top: Color, bottom: Color) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([top, bottom])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2(0, 1)
	texture.width = 4
	texture.height = 128
	return texture


## A flat rounded bar (accent on a faint track) for the lineup rating.
static func _gauge(bar: TextureProgressBar) -> void:
	var track := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	track.fill(Color.WHITE)
	var plain := ImageTexture.create_from_image(track)
	bar.texture_under = plain
	bar.texture_progress = plain
	bar.texture_over = null
	bar.tint_under = Color(1, 1, 1, 0.16)
	bar.tint_progress = Style.ACCENT
	bar.nine_patch_stretch = true
	bar.custom_minimum_size.y = 12
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.max_value = 100.0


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
	var dock_top := header + 18
	# Shortcuts stack on the left of the stage (career first), the batter stands on the right.
	%RightDock.position = Vector2(inset, dock_top)
	%LeftDock.position = Vector2(inset, dock_top + %RightDock.get_combined_minimum_size().y + 14)
	_place_hero(stage, inset, dock_top)


## The batter stands left of the plate with the whole figure, bat included, inside the stage and
## clear of the header and the left badges.
func _place_hero(stage: float, inset: int, dock_top: float) -> void:
	var texture: Texture2D = %Mascot.texture
	var aspect := 0.951 if texture == null else float(texture.get_width()) / texture.get_height()
	var content := size.x - 2 * inset
	var top_room: float = dock_top
	var height := minf(stage * HERO_SHARE, stage - top_room - 10)
	# Taller stages (20:9 phones) let the batter take a little more width so it does not look lost.
	var share := clampf(0.58 + (stage / content - 1.2) * 0.2, 0.58, 0.8)
	height = minf(height, content * share / aspect)
	# The batter keeps clear of the shortcut column on the left: beside it, or below it when the stage is
	# tall enough (Fold cover screen) to show a bigger batter under the shortcuts.
	var badges: float = inset + %RightDock.get_combined_minimum_size().x + 12
	var docks_bottom: float = %LeftDock.position.y + %LeftDock.get_combined_minimum_size().y + 12
	var beside := minf(height, (size.x - inset - badges) / aspect)
	var below := minf(height, stage - 14 - docks_bottom)
	height = maxf(beside, below)
	var width := height * aspect
	%Mascot.size = Vector2(width, height)
	var leftmost: float = badges if height <= beside else float(inset)
	var left := clampf(size.x - inset - width * 1.02, leftmost, size.x - inset - width)
	%Mascot.position = Vector2(left, stage - height - 14)


func _body_height(action: float, tile: float) -> float:
	var rows := %Body.get_node("Rows") as VBoxContainer
	var gap := rows.get_theme_constant("separation")
	var notice: float = %Notice.get_combined_minimum_size().y + gap if %Notice.visible else 0.0
	var caption: float = %MatchCaption.get_combined_minimum_size().y + gap
	return caption + action + gap + tile + notice + %Body.get_theme_constant("margin_top") + %Body.get_theme_constant("margin_bottom")
