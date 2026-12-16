extends Control
## Displays prepared values and emits navigation intents. Domain and persistence stay in Main.
## PB-UI-007-R2 layout: one static hero illustration (pitcher and batter in the stadium) behind real Godot controls.
## Portrait: club header over the sky, the art in the middle, three primary cards (career, manager mode, match play),
## eight secondary menus and the tab bar at the bottom. Wide windows (Fold unfolded, split screen): art on the left,
## the same controls on the right. Buttons never cover the characters' heads.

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
## The three main modes, in the order of the approved concept.
const PRIMARY := ["Career", "AutoMatch", "PlayMatch"]
const MAX_WIDTH := 760
## The stage (header and art above the cards) keeps at least this height.
const STAGE_MIN := 420.0
## Hero art regions in source pixels (PB-LOBBY-HERO-001, 941 x 1672): both heads, from cap or helmet to chin, and
## the two figures from the batter's helmet to his shoes. Layout keeps the heads clear of every control.
const HEADS := [Rect2(430, 315, 320, 300), Rect2(140, 455, 205, 160)]
const FIGURES := Rect2(100, 315, 720, 1005)
## Windows at least this wide (logical px) put the art beside the controls instead of behind them.
const WIDE := 1000.0
## Primary cards stand side by side only when each gets this width; otherwise they stack as rows.
const CARD_COLUMN := 200.0
const MENU_COLUMN := 150.0

var wide := false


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


## Career design system (career_style.gd) on a navy night scene: white text, navy glass panels, accent highlights.
func _restyle() -> void:
	$Backdrop.color = Style.NAVY
	%HeroFill.color = Style.NAVY
	%TopShade.texture = _shade(Color(Style.NAVY, 0.85), Color(Style.NAVY, 0.0))
	%ClubPanel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_text(%ClubName, 30, Style.ON_NAVY, true)
	_text(%ClubRecord, 18, Style.ON_NAVY_MUTED)
	%WalletPanel.add_theme_stylebox_override("panel", Style.flat(Color(Style.NAVY, 0.62), 28, 14, 6))
	_text(%Wallet, 23, Style.ON_NAVY, true)
	%PowerPanel.add_theme_stylebox_override("panel", Style.flat(Color(Style.NAVY, 0.55), 18, 18, 8))
	$Layout/Scroll/Page/Stage/Header/Rows/PowerPanel/PowerRow/PowerIcon.hide()
	_text(%PowerTitle, 19, Style.ON_NAVY_MUTED)
	%PowerTitle.text = tr("Lineup rating")
	_text(%ClubPower, 27, Style.ON_NAVY, true)
	_gauge(%PowerGauge)
	_text(%Notice, 18, Style.HOLD_INK)
	%Notice.add_theme_stylebox_override("normal", Style.flat(Style.HOLD, 14, 18, 10))
	var tabs := Style.flat(Style.NAVY, 0, 8, 8)
	tabs.content_margin_bottom = 12
	tabs.border_color = Color(1, 1, 1, 0.08)
	tabs.border_width_top = 1
	%Navigation.add_theme_stylebox_override("panel", tabs)
	var settings := Style.flat(Color(Style.NAVY, 0.62), 32, 8, 8)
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


static func _shade(start: Color, end: Color, horizontal := false) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([start, end])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2(1, 0) if horizontal else Vector2(0, 1)
	texture.width = 128 if horizontal else 4
	texture.height = 4 if horizontal else 128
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


## Global rectangles of both heads in the hero art, for layout checks.
func hero_heads() -> Array[Rect2]:
	var heads: Array[Rect2] = []
	var scale_factor: float = %Hero.size.x / %Hero.texture.get_width()
	for head: Rect2 in HEADS:
		heads.append(Rect2(%Hero.global_position + head.position * scale_factor, head.size * scale_factor))
	return heads


func _layout() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var texture: Texture2D = %Hero.texture
	var art := Vector2(texture.get_width(), texture.get_height())
	# Wide windows keep the art at full height in a left pane, as wide as the heads need and at most half the window.
	var pane := minf(roundf(size.x * 0.5), art.x * size.y / art.y)
	var heads_span := (HEADS[0].end.x - HEADS[1].position.x) * size.y / art.y
	wide = size.x >= WIDE and pane >= heads_span + 40.0
	var layout_box: Control = $Layout
	layout_box.offset_left = pane if wide else 0.0
	var width := size.x - (pane if wide else 0.0)
	var inset := maxi(LobbyTheme.EDGE, ceili((width - MAX_WIDTH) * .5))
	for container in [%Header, %Body]:
		container.add_theme_constant_override("margin_left", inset)
		container.add_theme_constant_override("margin_right", inset)
	var content := width - 2 * inset
	%WalletPanel.custom_minimum_size.x = 150 if content < 600 else 176
	%Navigation.custom_minimum_size.y = LobbyTheme.NAV_HEIGHT
	# A notice sits as a banner at the foot of the stage, over the figures' legs and below both heads.
	%Notice.size = Vector2(content, 0)
	%Notice.size.y = %Notice.get_minimum_size().y
	var banner: float = %Notice.size.y + 12.0 if %Notice.visible else 0.0
	_arrange_menus(content, 0.0)
	var body := _body_height()
	if wide:
		# The control pane has room to spare under the header: taller cards and pills instead of an empty gap.
		var spare: float = size.y - LobbyTheme.NAV_HEIGHT - body - %Header.get_combined_minimum_size().y - 40.0 - banner
		if spare > 0.0:
			var rows: int = ceili(PRIMARY.size() / float(%Primary.columns))
			var pill_rows: int = ceili(%Menu.get_child_count() / float(%Menu.columns))
			_arrange_menus(content, minf(spare * 0.7 / (rows + pill_rows * 0.4), 48.0))
			body = _body_height()
	# Wide panes only need the header above the cards; portrait keeps room for the art.
	var least: float = %Header.get_combined_minimum_size().y + 40.0 + banner if wide else STAGE_MIN
	var stage := maxf(least, size.y - LobbyTheme.NAV_HEIGHT - body)
	%Stage.custom_minimum_size.y = stage
	%TopShade.offset_bottom = %Header.get_combined_minimum_size().y + 70
	%Notice.position = Vector2(inset, stage - %Notice.size.y - 12.0)
	if wide:
		_place_beside(art, pane)
	else:
		_place_behind(art, stage)


## Primary cards: three columns when each gets CARD_COLUMN, else one card per row. Secondary menus: four or two columns.
## `grow` adds height to every card and pill where the pane has spare room.
func _arrange_menus(content: float, grow: float) -> void:
	var columns := 3 if (content - 20.0) / 3.0 >= CARD_COLUMN else 1
	%Primary.columns = columns
	for id in PRIMARY:
		var card = get_node("%" + id)
		card.arrange(columns == 1, (card.ROW_HEIGHT if columns == 1 else card.CARD_HEIGHT) + grow)
	%Menu.columns = 4 if (content - 24.0) / 4.0 >= MENU_COLUMN else 2
	for pill in %Menu.get_children():
		pill.custom_minimum_size.y = pill.PILL_HEIGHT + grow * 0.4


## Height of the card area from the sizes set above (minimum sizes are only refreshed on the next frame).
func _body_height() -> float:
	var rows := %Body.get_node("Rows") as VBoxContainer
	var gap := float(rows.get_theme_constant("separation"))
	var height := float(%Body.get_theme_constant("margin_top") + %Body.get_theme_constant("margin_bottom"))
	var columns: int = %Primary.columns
	for index in range(0, PRIMARY.size(), columns):
		height += get_node("%" + PRIMARY[index]).custom_minimum_size.y + (float(%Primary.get_theme_constant("v_separation")) if index > 0 else 0.0)
	var pills: Array = %Menu.get_children()
	for index in range(0, pills.size(), %Menu.columns):
		height += gap + pills[index].custom_minimum_size.y if index == 0 else float(%Menu.get_theme_constant("v_separation")) + pills[index].custom_minimum_size.y
	return height


## Portrait: the art fills the width behind the header and fades into navy under the cards. Taller windows scale it
## up so the figures reach the cards, never wider than the figures can stay on screen.
func _place_behind(art: Vector2, stage: float) -> void:
	var cover := size.x / art.x
	var reach := (stage + 40.0) / FIGURES.end.y
	var scale_factor := maxf(cover, minf(reach, size.x / (FIGURES.size.x + 10.0)))
	var drawn := art * scale_factor
	var center := FIGURES.get_center().x * scale_factor
	var left := clampf(size.x * 0.5 - center, size.x - drawn.x, 0.0)
	%Hero.position = Vector2(left, 0)
	%Hero.size = drawn
	var fade_top := minf(stage - 220.0, drawn.y - 260.0)
	%HeroFade.texture = _shade(Color(Style.NAVY, 0.0), Style.NAVY)
	%HeroFade.position = Vector2(0, fade_top)
	%HeroFade.size = Vector2(size.x, stage + 110.0 - fade_top)
	%HeroFill.position = Vector2(0, stage + 110.0)
	%HeroFill.size = Vector2(size.x, maxf(0.0, size.y - stage - 110.0))


## Wide: the art keeps its full height in the left pane, centred on the heads, and fades into the navy control pane.
func _place_beside(art: Vector2, pane: float) -> void:
	var scale_factor := size.y / art.y
	var drawn := art * scale_factor
	var heads := (HEADS[1].position.x + HEADS[0].end.x) * 0.5 * scale_factor
	var left := clampf(pane * 0.5 - heads, pane - drawn.x, 0.0)
	%Hero.position = Vector2(left, 0)
	%Hero.size = drawn
	%HeroFade.texture = _shade(Color(Style.NAVY, 0.0), Style.NAVY, true)
	%HeroFade.position = Vector2(pane - 120.0, 0)
	%HeroFade.size = Vector2(120.0, size.y)
	%HeroFill.position = Vector2(pane, 0)
	%HeroFill.size = Vector2(size.x - pane, size.y)
