extends Control
## League season screen (PB-CLAUDE-004 layout on the PB-018C/R1 flow). The caller owns the season and
## persistence: games are played and saved by LeagueSession exactly as before; this view only shows them.
##
## Round and series controls share one progress panel. Only saved checkpoints update the view.
## The season-end ceremony is shown when a run leaves a completed season on screen.

const Presentation = preload("res://scripts/ui/presentation.gd")
const Season = preload("res://scripts/domain/league_season.gd")
const SeasonReward = preload("res://scripts/domain/season_reward.gd")
const Runner = preload("res://scripts/services/league_runner.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Session = preload("res://scripts/services/league_session.gd")
const Kit := preload("res://scripts/ui/roster_kit.gd")
const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Art := preload("res://scripts/ui/recruit_art.gd")
const League := preload("res://scripts/ui/league_art.gd")
const MATCH_ICON := preload("res://art/r5/icons/match.png")
const AUTO_ICON := preload("res://assets/ui/approved/icons/auto.png")

signal back_requested
signal season_changed
signal automatic_started(rounds: int, fast: bool)
signal round_finished(summary: Dictionary)
signal automatic_finished(summary: Dictionary)
signal season_finished(receipt: Dictionary)

const AUTO_ROUNDS := [1, 5, 10, 0]
const AUTO_LABELS := ["1라운드", "5라운드", "10라운드", "시즌 끝까지"]
const AUTO_SEASONS := [5, 10, Session.UNLIMITED]
const SERIES_LABELS := ["5시즌", "10시즌", "무한 시즌"]
const TABS := ["순위", "일정", "타자", "투수", "시즌 기록"]
const TIER_NAMES := ["루키 리그", "마이너 리그", "메이저 리그", "챔피언 리그"]
## Korean names for the generated league clubs; other clubs use the translation table.
const CLUB_NAMES := {"league-silver": "실버 리지 아울스", "league-crimson": "크림슨 드래곤즈", "league-iron": "아이언 불스",
	"league-thunder": "썬더 울브스", "league-frost": "프로스트 베어스"}
const MESSAGES := {
	"Complete the season first.": "시즌을 모두 마친 뒤 시작할 수 있습니다.",
	"Season reward must be saved first.": "시즌 보상을 저장한 뒤 시작할 수 있습니다.",
	"Season history limit reached.": "시즌 기록 한도에 도달했습니다.",
	"Could not create next season.": "다음 시즌을 만들지 못했습니다.",
	"League unavailable.": "리그 정보를 불러올 수 없습니다.",
	"Profile unavailable.": "프로필을 불러올 수 없습니다.",
	"Could not stage season.": "시즌 진행을 준비하지 못했습니다.",
}
const BATTING := [["경기", 56.0], ["타수", 58.0], ["안타", 58.0], ["홈런", 58.0], ["타점", 58.0], ["타율", 80.0]]
const PITCHING := [["경기", 56.0], ["이닝", 74.0], ["탈삼진", 76.0], ["실점", 58.0], ["RA9", 72.0]]

var _session: Session
var _season: Season
var _runner: Runner
var _catalog: Catalog
var _user_id := ""
var _root: VBoxContainer
var _body: VBoxContainer
var _summary: Label
var _status: Label
var _next: Button
var _day: Button
var _restart: Button
var _tab := 0
var _busy := false
var _ranges: League.Segmented
var _series_ranges: League.Segmented
var _scope: League.Segmented
var _speed: League.Segmented
var _auto: Button
var _stop: Button
var _stop_requested := false
var _back: Button
var last_advance_metrics: Dictionary = {}
var _progress: League.Meter
var _tabs: League.Segmented
var _auto_running := false
var _auto_fast := false
var _auto_tally := {"W": 0, "L": 0, "D": 0}
var _was_complete := false
var _ceremony_tween: Tween
var _meter_tween: Tween
var _margin_boxes: Array[MarginContainer] = []


func bind_season(season: Season, runner: Runner, user_id: String, catalog: Catalog = null) -> void:
	_season = season
	_runner = runner
	_user_id = user_id
	_catalog = catalog
	_was_complete = season != null and season.is_complete()
	if is_node_ready():
		refresh()


func bind_session(session: Session, user_id: String, catalog: Catalog) -> void:
	_session = session
	bind_season(session.season, null, user_id, catalog)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(Kit.backdrop())
	var margins := _margins(self, "Margins")
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", 10)
	_add(margins, _root, "Layout")
	_build_header()
	_build_season_card()
	_tabs = League.Segmented.new()
	for index in TABS.size():
		var chip := _tabs.add_item(TABS[index])
		chip.custom_minimum_size.y = 58
	_tabs.item_selected.connect(_select_tab)
	_add(_root, _tabs, "Tabs")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_add(_root, scroll, "BodyScroll")
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 6)
	_add(scroll, _body, "Body")
	_status = Kit.label("", 18, Tokens.GOLD)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_add(_root, _status, "Status")
	_build_dock()
	_build_auto_panel()
	_build_ceremony()
	_select_auto_scope(0)
	resized.connect(_layout)
	_layout()
	refresh()


# --- Building ------------------------------------------------------------------------------------------

func _build_header() -> void:
	var header := Kit.header("리그")
	_root.add_child(header)
	_back = header.get_node("Back")
	_own(_back)
	_back.pressed.connect(func():
		if not _busy:
			back_requested.emit())
	var chip := PanelContainer.new()
	var style := Kit.glass(24, 10)
	style.border_color = Color("#b08a3e")
	chip.add_theme_stylebox_override("panel", style)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_add(header, chip, "TierChip")
	var tier := Kit.label("", 20, Tokens.GOLD, true)
	_add(chip, tier, "Tier")


func _build_season_card() -> void:
	var card := Kit.panel(12)
	_add(_root, card, "SeasonCard")
	var column := _vbox(card, "SeasonColumn", 8)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	column.add_child(top)
	var emblem := League.Emblem.new()
	emblem.custom_minimum_size = Vector2(76, 76)
	emblem.user = true
	_add(top, emblem, "ClubEmblem")
	var names := _vbox(top, "ClubText", 2)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	var club := Kit.label("", 26, Color.WHITE, true)
	club.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_add(names, club, "ClubName")
	_add(names, Kit.label("", 17, Tokens.MUTED), "SeasonLine")
	_summary = Kit.label("", 21, Tokens.GOLD, true)
	_summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_add(names, _summary, "Summary")
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 8)
	_add(column, stats, "Stats")
	for spec in [["RankValue", "순위"], ["PctValue", "승률"], ["GapValue", "게임 차"]]:
		var tile := _stat_tile(stats, spec[1])
		var value := Kit.label("—", 24, Color.WHITE, true)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_add(tile.get_child(0), value, spec[0])
	var form_tile := _stat_tile(stats, "최근 5경기")
	form_tile.size_flags_stretch_ratio = 1.7
	var form := League.Form.new()
	form.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_add(form_tile.get_child(0), form, "Form")
	var progress_head := HBoxContainer.new()
	column.add_child(progress_head)
	var progress_title := Kit.label("시즌 진행", 17, Tokens.MUTED)
	progress_head.add_child(progress_title)
	var progress_text := Kit.label("", 17, Color.WHITE)
	progress_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_add(progress_head, progress_text, "ProgressText")
	_progress = League.Meter.new()
	_progress.custom_minimum_size.y = 16
	_progress.tint = Color("#4fc3ff")
	_add(column, _progress, "SeasonProgress")


func _stat_tile(parent: Node, caption: String) -> PanelContainer:
	var tile := PanelContainer.new()
	var style := Kit.glass(14, 5)
	style.bg_color = Color(0.02, 0.06, 0.15, 0.75)
	style.shadow_size = 0
	tile.add_theme_stylebox_override("panel", style)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(tile)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 0)
	tile.add_child(box)
	var label := Kit.label(caption, 14, Tokens.MUTED)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	return tile


func _build_dock() -> void:
	var dock := _vbox(_root, "Dock", 8)
	var manual := HBoxContainer.new()
	manual.add_theme_constant_override("separation", 8)
	_add(dock, manual, "ManualRow")
	_next = Kit.action("다음 경기", "Menu", MATCH_ICON)
	_day = Kit.action("다음 라운드", "Menu", MATCH_ICON)
	_add(manual, _next, "NextGame")
	_add(manual, _day, "NextRound")
	for button in [_next, _day]:
		button.set_meta(&"manual_click_sound", true)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next.pressed.connect(_advance.bind(false))
	_day.pressed.connect(_advance.bind(true))
	var auto_box := Kit.panel(6)
	_add(dock, auto_box, "AutoBox")
	var column := _vbox(auto_box, "AutoColumn", 4)
	var caption := HBoxContainer.new()
	column.add_child(caption)
	caption.add_child(Kit.label("자동 진행", 20, Color.WHITE, true))
	var hint := Kit.label("", 17, Tokens.MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_add(caption, hint, "AutoHint")
	_scope = League.Segmented.new()
	for label in ["라운드", "시즌"]:
		var chip := _scope.add_item(label)
		chip.custom_minimum_size = Vector2(70, 44)
	_add(caption, _scope, "AutoScope")
	_ranges = League.Segmented.new()
	for label in AUTO_LABELS:
		_ranges.add_item(label)
	_add(column, _ranges, "Ranges")
	_series_ranges = League.Segmented.new()
	for label in SERIES_LABELS:
		_series_ranges.add_item(label, Color("#c79bff"))
	_add(column, _series_ranges, "SeriesRanges")
	_scope.item_selected.connect(_select_auto_scope)
	var run_row := HBoxContainer.new()
	run_row.add_theme_constant_override("separation", 8)
	column.add_child(run_row)
	_speed = League.Segmented.new()
	_speed.add_item("▶ 일반", Color("#7fd0ff"))
	_speed.add_item("▶▶ 고속", Color("#c79bff"))
	_speed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add(run_row, _speed, "Speed")
	_auto = Kit.action("자동 진행", "Active", AUTO_ICON)
	_auto.set_meta(&"manual_click_sound", true)
	_auto.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add(run_row, _auto, "AutoRun")
	_auto.pressed.connect(_run_automatic)
	for control in [_ranges, _series_ranges]:
		control.item_selected.connect(func(_index: int) -> void: _update_auto_hint())
	_speed.item_selected.connect(func(_index: int) -> void: _update_auto_hint())
	var next_box := Kit.panel(12)
	_add(dock, next_box, "NextSeason")
	var next_column := _vbox(next_box, "NextColumn", 8)
	var tier_row := HBoxContainer.new()
	tier_row.add_theme_constant_override("separation", 10)
	next_column.add_child(tier_row)
	tier_row.add_child(Kit.label("다음 시즌", 20, Color.WHITE, true))
	var tier_text := Kit.label("", 20, Tokens.GOLD, true)
	tier_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tier_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tier_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_add(tier_row, tier_text, "NextTier")
	_add(next_column, Kit.label("", 17, Tokens.MUTED), "NextReward")
	_restart = Kit.action("다음 시즌 시작", "Active", MATCH_ICON)
	_add(next_column, _restart, "NextSeasonStart")
	_restart.pressed.connect(_restart_season)


func _build_auto_panel() -> void:
	var panel := PanelContainer.new()
	var style := Kit.glass(20, 14)
	style.border_color = Color("#c79bff")
	style.set_border_width_all(3)
	panel.add_theme_stylebox_override("panel", style)
	panel.visible = false
	_add(_root, panel, "AutoPanel")
	var column := _vbox(panel, "AutoPanelColumn", 8)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	column.add_child(head)
	var mode := PanelContainer.new()
	mode.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_add(head, mode, "AutoModeChip")
	_add(mode, Kit.label("", 18, Color.WHITE, true), "AutoMode")
	var title := Kit.label("자동 진행 중", 24, Color.WHITE, true)
	_add(head, title, "AutoTitle")
	var count := Kit.label("", 22, Tokens.GOLD, true)
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_add(head, count, "AutoCount")
	var meter := League.Meter.new()
	meter.custom_minimum_size.y = 26
	_add(column, meter, "AutoMeter")
	var facts := HBoxContainer.new()
	facts.add_theme_constant_override("separation", 12)
	column.add_child(facts)
	for id in ["AutoRound", "AutoGames", "AutoTally"]:
		var fact := Kit.label("", 18, Tokens.MUTED)
		fact.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fact.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_add(facts, fact, id)
	var live := Kit.label("", 19, Color.WHITE)
	live.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	live.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_add(column, live, "AutoLive")
	_stop = Button.new()
	_stop.text = "■  자동 진행 중단"
	_stop.set_meta(&"manual_click_sound", true)
	_stop.custom_minimum_size.y = 76
	_stop.add_theme_font_size_override("font_size", 26)
	_stop.add_theme_font_override("font", Tokens.title_font(_stop.get_theme_default_font()))
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box := Tokens.panel(Color("#d8334a") if state != "disabled" else Color("#5a2a36"),
			Color("#ffb3bd") if state != "disabled" else Color("#8a5a66"), 20)
		if state == "pressed":
			box.bg_color = Color("#a9203a")
		box.shadow_color = Color(0.85, 0.1, 0.2, 0.35)
		box.shadow_size = 10 if state == "normal" else 4
		_stop.add_theme_stylebox_override(state, box)
	_stop.add_theme_color_override("font_disabled_color", Color("#e7c6cc"))
	_stop.hide()
	_add(column, _stop, "Stop")
	_stop.pressed.connect(_request_stop)


func _build_ceremony() -> void:
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.visible = false
	_add(self, layer, "Ceremony")
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.02, 0.07, 0.86)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var rays := Art.Rays.new()
	rays.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rays.spin = 0.18
	_add(layer, rays, "CeremonyRays")
	var effects := Control.new()
	effects.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effects.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_add(layer, effects, "CeremonyEffects")
	var margins := _margins(layer, "CeremonyMargins")
	margins.add_theme_constant_override("margin_top", 40)
	margins.add_theme_constant_override("margin_bottom", 32)
	var column := _vbox(margins, "CeremonyColumn", 10)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	var stage := Control.new()
	stage.custom_minimum_size.y = 300
	_add(column, stage, "CeremonyStage")
	var trophy := League.Trophy.new()
	trophy.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_add(stage, trophy, "Trophy")
	var medal := League.Medal.new()
	medal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_add(stage, medal, "Medal")
	var title := Kit.label("", 64, Tokens.GOLD, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_constant_override("outline_size", 10)
	_add(column, title, "CeremonyTitle")
	for spec in [["CeremonySub", 26, Color.WHITE], ["CeremonyRecord", 22, Tokens.MUTED]]:
		var line := Kit.label("", spec[1], spec[2], spec[0] == "CeremonySub")
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_add(column, line, spec[0])
	var reward_box := PanelContainer.new()
	var reward_style := Kit.glass(26, 12)
	reward_style.border_color = Tokens.GOLD
	reward_box.add_theme_stylebox_override("panel", reward_style)
	reward_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_add(column, reward_box, "CeremonyRewardBox")
	var reward_column := _vbox(reward_box, "CeremonyRewardColumn", 4)
	for spec in [["CeremonyReward", 26, Tokens.GOLD], ["CeremonyTier", 20, Color.WHITE]]:
		var line := Kit.label("", spec[1], spec[2], true)
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_add(reward_column, line, spec[0])
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	_add(column, actions, "CeremonyActions")
	var close := Kit.action("순위 보기", "Menu")
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add(actions, close, "CeremonyClose")
	close.pressed.connect(close_ceremony)
	var next := Kit.action("다음 시즌 시작", "Active", MATCH_ICON)
	next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add(actions, next, "CeremonyNext")
	next.pressed.connect(func() -> void:
		close_ceremony()
		_restart_season())


# --- State ---------------------------------------------------------------------------------------------

func _request_stop() -> void:
	if not _stop.visible or _stop_requested:
		return
	_stop_requested = true
	_stop.disabled = true
	_stop.text = "중단 요청됨 · 진행 중인 경기까지 저장"
	_status.text = "중단 요청 · 진행 중인 경기까지 저장합니다."


func _should_stop() -> bool:
	return _stop_requested


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and is_node_ready():
		_request_stop()


func _select_tab(index: int) -> void:
	if _busy or _tab == index:
		_tabs.select(_tab)
		return
	_tab = index
	_tabs.select(index)
	refresh()


func refresh(rebuild_table := true) -> void:
	if not is_node_ready():
		return
	if rebuild_table:
		for child in _body.get_children():
			_body.remove_child(child)
			child.queue_free()
	_update_controls()
	if _season == null:
		_summary.text = "시즌 정보가 없습니다."
		return
	var counters := _season.progress()
	_progress.max_value = max(1, counters["scheduled"])
	_progress.value = counters["completed"]
	if not rebuild_table and _scope.selected == 1:
		%ProgressText.text = "%d / %d경기 저장" % [counters["completed"], counters["scheduled"]]
		return
	var data := _season.export_data()
	var rows := _season.standings()
	_fill_season_card(data, rows)
	if _season.is_complete():
		_fill_next_season(data, rows)
	_update_auto_hint()
	if not rebuild_table:
		return
	var next := _season.next_fixture()
	match _tab:
		0:
			if next.is_empty():
				_season_result_card(data, rows)
			else:
				var first := _next_user_fixture(data)
				if not first.is_empty():
					_body.add_child(_fixture_row(data, first, true))
			_body.add_child(Kit.section("순위표", "1·2위 승격 · 5·6위 강등" if rows.size() == SeasonReward.GOLD.size() else ""))
			var widths: Array = []
			var captions: Array = []
			for column in League.TABLE:
				captions.append(column[0])
				widths.append(column[1])
			_body.add_child(League.HeaderRow.new("순위 · 구단", captions, widths))
			for row in rows:
				_body.add_child(League.StandingRow.new(row, _club_name(row["club_id"]), row["club_id"] == _user_id,
					str(data["clubs"][row["club_id"]])))
		1:
			_schedule(data, next)
		4:
			_show_history()
		_:
			_records(_tab == 2)


func _show_history() -> void:
	_body.add_child(Kit.section("시즌 기록", "최근 20개 보관 시즌과 현재 정산"))
	if _session == null:
		_body.add_child(_empty("저장된 시즌 기록이 없습니다."))
		return
	var history := _session.history(20)
	var current := _receipt()
	if not current.is_empty():
		current["stats"] = _session.season_summary()
		history.append(current)
	history.reverse()
	if history.is_empty():
		_body.add_child(_empty("완료된 시즌이 없습니다."))
	for row in history:
		var card := Kit.panel(12)
		_body.add_child(card)
		var details := VBoxContainer.new()
		card.add_child(details)
		var season_id: String = row["season_id"]
		var title := "시즌 %d · %s · %d위" % [_season_number(season_id),
			TIER_NAMES[SeasonReward.tier(season_id)], row["rank"]]
		details.add_child(Kit.label(title, 21, Tokens.GOLD if row["rank"] == 1 else Color.WHITE, true))
		var stats: Dictionary = row.get("stats", {})
		var detail := "시즌 보상 +%s 골드" % Tokens.grouped(row["gold"])
		if not stats.is_empty():
			detail = "%d승 %d패 %d무 · 승률 %.1f%%\n총 %s 골드 · %s XP · 레벨 +%d" % [
				stats["wins"], stats["losses"], stats["draws"], 100.0 * stats["win_pct"],
				Tokens.grouped(row["gold"] + stats["match_gold"]), Tokens.grouped(stats["xp"]), stats["level_ups"]]
		var description := Kit.label(detail, 18, Tokens.MUTED)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		details.add_child(description)


func _fill_season_card(data: Dictionary, rows: Array) -> void:
	var season_id: String = data["season_id"]
	var tier := SeasonReward.tier(season_id)
	%Tier.text = TIER_NAMES[tier]
	%ClubEmblem.club_id = _user_id
	%ClubEmblem.club_name = str(data["clubs"].get(_user_id, ""))
	%ClubName.text = _club_name(_user_id)
	%SeasonLine.text = "시즌 %d · %s · %d개 구단" % [_season_number(season_id), TIER_NAMES[tier], rows.size()]
	var mine: Dictionary = {}
	for row in rows:
		if row["club_id"] == _user_id:
			mine = row
	if mine.is_empty():
		_summary.text = "—"
	else:
		_summary.text = "%d위 · %d승 %d패 %d무" % [mine["rank"], mine["wins"], mine["losses"], mine["draws"]]
		%RankValue.text = "%d위" % mine["rank"]
		%PctValue.text = League.pct(mine["win_pct"])
		%GapValue.text = "선두" if mine["rank"] == 1 else League.games_back(mine["games_back"])
	%Form.results = _form(data)
	var fixtures: Array = data["schedule"]
	var total_rounds: int = fixtures.back()["day"] if not fixtures.is_empty() else 0
	var played_rounds := total_rounds - _season.remaining_rounds()
	var percent := roundi(100.0 * data["results"].size() / maxf(1.0, fixtures.size()))
	%ProgressText.text = "라운드 %d / %d  ·  %d / %d경기  ·  %d%%" % [played_rounds, total_rounds, data["results"].size(),
		fixtures.size(), percent]


## The user's results in schedule order as "W", "L" or "D".
func _fill_next_season(data: Dictionary, rows: Array) -> void:
	var receipt := _receipt()
	var rank: int = receipt.get("rank", _row_of(rows, _user_id).get("rank", 0))
	%NextTier.text = _tier_change(SeasonReward.tier(data["season_id"]), rank)
	%NextReward.text = ("최종 %d위 · 시즌 보상 +%s 골드 지급 완료" % [rank, Tokens.grouped(receipt["gold"])]) if not receipt.is_empty() \
		else "최종 %d위" % rank


func _form(data: Dictionary) -> Array:
	var form: Array = []
	for fixture in data["schedule"]:
		var result: Dictionary = data["results"].get(fixture["id"], {})
		if result.is_empty() or _user_id not in [fixture["home"], fixture["away"]]:
			continue
		form.append(_outcome(fixture, result))
	return form


func _outcome(fixture: Dictionary, result: Dictionary) -> String:
	var home: bool = fixture["home"] == _user_id
	var mine: int = result["home_score"] if home else result["away_score"]
	var theirs: int = result["away_score"] if home else result["home_score"]
	return "W" if mine > theirs else ("L" if mine < theirs else "D")


func _next_match_card(data: Dictionary, rows: Array, next: Dictionary) -> void:
	var card := Kit.panel(14)
	card.name = "NextMatch"
	_body.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)
	var involved := _user_id in [next["home"], next["away"]]
	var heading := Kit.label("다음 경기 · 라운드 %d" % next["day"] if involved else "다음 경기 · 라운드 %d · 다른 구단 경기" % next["day"],
		18, Tokens.MUTED)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	var face := HBoxContainer.new()
	face.add_theme_constant_override("separation", 8)
	column.add_child(face)
	for side in ["home", "away"]:
		if side == "away":
			var versus := VBoxContainer.new()
			versus.alignment = BoxContainer.ALIGNMENT_CENTER
			versus.custom_minimum_size.x = 90
			face.add_child(versus)
			var big := Kit.label("VS", 40, Tokens.GOLD, true)
			big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			versus.add_child(big)
		var id: String = next[side]
		var team := VBoxContainer.new()
		team.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		team.add_theme_constant_override("separation", 4)
		face.add_child(team)
		var emblem := League.Emblem.new(id, str(data["clubs"][id]), id == _user_id)
		emblem.custom_minimum_size = Vector2(84, 84)
		emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		team.add_child(emblem)
		var name := Kit.label(_club_name(id), 20, Tokens.GOLD if id == _user_id else Color.WHITE, true)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		team.add_child(name)
		var row := _row_of(rows, id)
		var line := Kit.label("%s · %d위 · %d승 %d패 %d무" % ["홈" if side == "home" else "원정", row["rank"], row["wins"],
			row["losses"], row["draws"]], 16, Tokens.MUTED)
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		team.add_child(line)
	if involved:
		var opponent: String = next["away"] if next["home"] == _user_id else next["home"]
		var meeting := {"W": 0, "L": 0, "D": 0}
		for fixture in data["schedule"]:
			var result: Dictionary = data["results"].get(fixture["id"], {})
			if not result.is_empty() and _user_id in [fixture["home"], fixture["away"]] and opponent in [fixture["home"], fixture["away"]]:
				meeting[_outcome(fixture, result)] += 1
		var record := Kit.label("이번 시즌 상대 전적  %d승 %d패 %d무" % [meeting["W"], meeting["L"], meeting["D"]], 17, Color.WHITE)
		record.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(record)


func _season_result_card(data: Dictionary, rows: Array) -> void:
	var mine := _row_of(rows, _user_id)
	var card := Kit.panel(14)
	card.name = "SeasonResult"
	var style := Kit.glass(18, 14)
	style.border_color = Tokens.GOLD
	card.add_theme_stylebox_override("panel", style)
	_body.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	var icon: Control
	if mine.get("rank", 0) == 1:
		icon = League.Trophy.new()
	else:
		var medal := League.Medal.new()
		medal.rank = mine.get("rank", 0)
		icon = medal
	icon.custom_minimum_size = Vector2(110, 110)
	row.add_child(icon)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(text)
	text.add_child(Kit.label("시즌 종료", 18, Tokens.MUTED))
	text.add_child(Kit.label("우승" if mine.get("rank", 0) == 1 else "최종 %d위" % mine.get("rank", 0), 34, Tokens.GOLD, true))
	text.add_child(Kit.label("%d승 %d패 %d무 · 승률 %s" % [mine.get("wins", 0), mine.get("losses", 0), mine.get("draws", 0),
		League.pct(mine.get("win_pct", 0.0))], 19, Color.WHITE))
	var receipt := _receipt()
	if not receipt.is_empty():
		var reward := Kit.label("시즌 보상 +%s 골드 지급 완료" % Tokens.grouped(receipt["gold"]), 19, Tokens.GOLD)
		reward.name = "SeasonReward"
		text.add_child(reward)
	var history: Array = _session.history() if _session != null else []
	if not history.is_empty():
		var past := HFlowContainer.new()
		past.add_theme_constant_override("h_separation", 6)
		past.add_theme_constant_override("v_separation", 6)
		_body.add_child(past)
		past.add_child(Kit.label("지난 시즌", 17, Tokens.MUTED))
		for index in range(maxi(0, history.size() - 6), history.size()):
			var entry: Dictionary = history[index]
			past.add_child(_chip("시즌 %d · %s · %d위" % [index + 1, TIER_NAMES[SeasonReward.tier(entry["season_id"])],
				entry["rank"]], Tokens.GOLD if entry["rank"] == 1 else Tokens.MUTED))


func _schedule(data: Dictionary, next: Dictionary) -> void:
	var played: Array = []
	var upcoming: Array = []
	for fixture in data["schedule"]:
		if _user_id not in [fixture["home"], fixture["away"]]:
			continue
		if data["results"].has(fixture["id"]):
			played.push_front(fixture)
		else:
			upcoming.append(fixture)
	# Next game first, then results newest first, then the rest of the schedule.
	if not next.is_empty():
		_next_match_card(data, _season.standings(), next if upcoming.is_empty() else upcoming[0])
	_body.add_child(Kit.section("최근 경기 결과", "%d경기 · %s" % [played.size(), _tally_text(_form(data))]))
	if played.is_empty():
		_body.add_child(_empty("아직 치른 경기가 없습니다."))
	for fixture in played:
		_body.add_child(_fixture_row(data, fixture, false))
	_body.add_child(Kit.section("남은 일정", "%d경기" % maxi(upcoming.size() - 1, 0)))
	if upcoming.size() <= 1:
		_body.add_child(_empty("남은 일정이 없습니다." if upcoming.is_empty() else "이번 시즌 마지막 경기입니다."))
	for index in range(1, upcoming.size()):
		_body.add_child(_fixture_row(data, upcoming[index], false))


func _fixture_row(data: Dictionary, fixture: Dictionary, is_next: bool) -> Control:
	var home: bool = fixture["home"] == _user_id
	var opponent: String = fixture["away"] if home else fixture["home"]
	var result: Dictionary = data["results"].get(fixture["id"], {})
	var kind := "" if result.is_empty() else _outcome(fixture, result)
	var score := ""
	if not result.is_empty():
		score = "%d : %d" % [result["home_score"] if home else result["away_score"], result["away_score"] if home else result["home_score"]]
	return League.FixtureRow.new(fixture["day"], home, opponent, _club_name(opponent), kind, score, is_next,
		str(data["clubs"].get(opponent, opponent)))


func _next_user_fixture(data: Dictionary) -> Dictionary:
	for fixture in data["schedule"]:
		if not data["results"].has(fixture["id"]) and _user_id in [fixture["home"], fixture["away"]]:
			return fixture
	return {}


func _records(batting: bool) -> void:
	var spec: Array = BATTING if batting else PITCHING
	var captions: Array = []
	var widths: Array = []
	for column in spec:
		captions.append(column[0])
		widths.append(column[1])
	var rows: Array = []
	for row in _season.player_records():
		if row["club_id"] == _user_id and row["stats"].has("at_bats") == batting:
			rows.append(row)
	if batting:
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return (-1.0 if a["avg"] == null else float(a["avg"])) > (-1.0 if b["avg"] == null else float(b["avg"])))
	else:
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["stats"]["outs_recorded"]) > int(b["stats"]["outs_recorded"]))
	_body.add_child(Kit.section("타자 기록" if batting else "투수 기록", "우리 구단 · %d명 · 타율순" % rows.size() if batting
		else "우리 구단 · %d명 · 이닝순" % rows.size()))
	if rows.is_empty():
		_body.add_child(_empty("리그 경기를 치르면 기록이 표시됩니다."))
		return
	_body.add_child(League.HeaderRow.new("선수", captions, widths))
	for row in rows:
		var player: Dictionary = _catalog.find_player(row["player_id"]) if _catalog != null else {}
		var name := tr(str(player.get("name", row["player_id"])))
		var stats: Dictionary = row["stats"]
		var values: Array
		if batting:
			values = [row["games"], stats["at_bats"], stats["hits"], stats["home_runs"], stats["runs_batted_in"],
				"—" if row["avg"] == null else "%.3f" % row["avg"]]
		else:
			var outs: int = stats["outs_recorded"]
			@warning_ignore("integer_division")
			var innings := "%d.%d" % [outs / 3, outs % 3]
			values = [row["games"], innings, stats["strikeouts"], stats["runs_allowed"],
				"—" if row["ra9"] == null else "%.2f" % row["ra9"]]
		_body.add_child(League.StatRow.new(name, str(player.get("position", "")), values, widths, captions))


func _restart_season() -> void:
	if _busy or _session == null:
		return
	_busy = true
	var ok := _session.restart()
	_season = _session.season
	_status.text = _new_season_text() if ok else _message(_session.last_error)
	_busy = false
	if ok:
		_was_complete = false
	refresh()
	if ok:
		_pop(%SeasonCard)
		Presentation.current().play("level")
		season_changed.emit()


func _update_controls() -> void:
	var unavailable := _busy or _season == null or _season.is_complete()
	_back.disabled = _busy
	_next.disabled = unavailable or (_runner == null and _session == null)
	_day.disabled = _next.disabled
	var auto_unavailable := _busy or _session == null or _season == null
	var complete := _season != null and _season.is_complete()
	_auto.disabled = auto_unavailable or (complete and _scope.selected == 0)
	_ranges.disabled = auto_unavailable or complete
	_series_ranges.disabled = auto_unavailable
	_scope.disabled = auto_unavailable
	_speed.disabled = auto_unavailable
	_tabs.disabled = _busy
	_tabs.select(_tab)
	_restart.visible = _session != null and _season != null and _season.is_complete()
	_restart.disabled = _busy
	%ManualRow.visible = not complete and not _auto_running
	%AutoBox.visible = _session != null and not _auto_running
	%NextSeason.visible = _restart.visible and not _auto_running
	%AutoPanel.visible = _auto_running
	_status.visible = not _status.text.is_empty()


func _advance(round_only: bool) -> void:
	if _busy or (_runner == null and _session == null) or _season == null or _season.is_complete():
		return
	_busy = true
	Presentation.current().play("click")
	_update_controls()
	_status.text = "라운드 진행 중..." if round_only else "경기 진행 중..."
	var started := Time.get_ticks_usec()
	await get_tree().process_frame
	var completed: Array = []
	if _session != null:
		completed = await _session.advance_cooperative(round_only, get_tree())
		_season = _session.season
		_status.text = "%d경기 저장 완료" % completed.size() if _session.last_error.is_empty() else _message(_session.last_error)
	else:
		if round_only:
			completed = _runner.play_day()
		else:
			var result := _runner.play_next()
			if not result.is_empty():
				completed.append(result)
		_status.text = "%d경기 완료" % completed.size() if _runner.last_error.is_empty() else _message(_runner.last_error)
	var committed := Time.get_ticks_usec()
	_unlock()
	last_advance_metrics = {"games": completed.size(), "advance_usec": committed - started,
		"save_usec": _session.last_save_usec if _session != null else 0,
		"peak_simulation_slice_usec": _session.last_slice_usec if _session != null else 0,
		"refresh_usec": Time.get_ticks_usec() - committed}
	if not completed.is_empty():
		_status.text += " · " + _user_line(completed)
		season_changed.emit()


func _unlock() -> void:
	# Buffered taps are delivered while the guard and buttons are still locked.
	Input.flush_buffered_events()
	_busy = false
	refresh()
	_check_season_end()


## Starts an automatic run of the given length (one of AUTO_ROUNDS) at normal or high speed.
func start_automatic(rounds: int, fast: bool) -> void:
	if _busy:
		return
	_select_auto_scope(0)
	_ranges.select(maxi(AUTO_ROUNDS.find(rounds), 0))
	_speed.select(1 if fast else 0)
	_run_automatic()


func _select_auto_scope(index: int) -> void:
	_scope.select(index)
	_ranges.visible = index == 0
	_series_ranges.visible = index == 1
	_update_controls()
	_update_auto_hint()


func start_season_series(limit: int, fast: bool) -> void:
	var index := AUTO_SEASONS.find(limit)
	if _busy or index < 0:
		return
	_select_auto_scope(1)
	_series_ranges.select(index)
	_speed.select(1 if fast else 0)
	_run_automatic()


func request_stop() -> void:
	_request_stop()


func start_next_season() -> void:
	_restart_season()


func _run_automatic() -> void:
	if _busy or _session == null or _season == null:
		return
	var series := _scope.selected == 1
	if _season.is_complete() and not series:
		return
	_busy = true
	_stop_requested = false
	_stop.disabled = false
	_stop.show()
	_update_controls()
	Presentation.current().play("click")
	if series:
		await _run_season_series(AUTO_SEASONS[_series_ranges.selected], _speed.selected == 1)
		return
	var requested: int = AUTO_ROUNDS[_ranges.selected]
	var target := _season.remaining_rounds()
	if requested > 0:
		target = mini(target, requested)
	var fast := _speed.selected == 1
	_auto_begin(target, fast)
	var games := 0
	var rounds := 0
	var failure := ""
	while rounds < target and not _stop_requested and not _season.is_complete():
		var day: int = _season.next_fixture()["day"]
		_status.text = "%d라운드 진행 중 · %d/%d라운드 완료 · %d경기 저장" % [day, rounds, target, games]
		var completed := await _session.advance_cooperative(true, get_tree(), _should_stop)
		_season = _session.season
		failure = _session.last_error
		if completed.is_empty():
			if not _stop_requested and failure.is_empty():
				failure = "경기 결과를 저장하지 못했습니다."
			break
		games += completed.size()
		if _season.is_complete() or _season.next_fixture()["day"] != day:
			rounds += 1
		refresh(not fast)
		season_changed.emit()
		_auto_tick(completed, day, rounds, target, games)
		if not fast and not _stop_requested and failure.is_empty():
			_status.text = "%d라운드 저장 완료 · %d/%d라운드 · %d경기 누적" % [day, rounds, target, games]
			await get_tree().process_frame
	_stop.hide()
	var ending := "시즌 종료" if _season.is_complete() else ("자동 진행 중단" if _stop_requested else "자동 진행 완료")
	if not failure.is_empty():
		ending = "저장 또는 진행 실패 · " + _message(failure)
	_status.text = "%s · %d/%d라운드 · %d경기 저장" % [ending, rounds, target, games]
	_auto_end({"rounds": rounds, "target": target, "games": games, "fast": fast, "stopped": _stop_requested,
		"failure": failure, "record": _auto_tally.duplicate()})
	_unlock()


func _run_season_series(limit: int, fast: bool) -> void:
	_auto_begin(limit, fast, true)
	var totals := await _session.run_seasons(limit, get_tree(), fast, _should_stop,
		_render_series.bind(limit, fast))
	_season = _session.season
	_stop.hide()
	var failure := _session.last_error
	var ending := "연속 시즌 중단" if _stop_requested else "연속 시즌 완료"
	if not failure.is_empty():
		ending = "저장 또는 진행 실패 · " + _message(failure)
	_status.text = "%s · %s" % [ending, _series_totals(totals, limit)]
	_auto_end({"seasons": totals.get("seasons", 0), "games": totals.get("games", 0), "target": limit,
		"fast": fast, "stopped": _stop_requested, "failure": failure, "totals": totals})
	_unlock()
	if totals.get("games", 0) > 0:
		season_changed.emit()


func _render_series(totals: Dictionary, limit: int, fast: bool) -> void:
	# Continuing past a completed season must re-arm the end ceremony for the next one.
	var rolled_over: bool = _season.progress()["season_id"] != _session.season.progress()["season_id"]
	if rolled_over:
		_was_complete = false
	_season = _session.season
	var next := _season.next_fixture()
	%AutoRound.text = "시즌 정산 완료" if next.is_empty() else "시즌 %d · R%d" % [
		_season_number(_season.progress()["season_id"]), next["day"]]
	%AutoCount.text = _series_count(totals["seasons"], limit)
	%AutoGames.text = "저장 %d경기" % totals["games"]
	%AutoTally.text = "우승 %d회" % totals["championships"]
	%AutoLive.text = "정산 %s 골드 · %s XP · 레벨 +%d" % [
		Tokens.grouped(totals["gold"]), Tokens.grouped(totals["xp"]), totals["level_ups"]]
	_status.text = "진행 중인 경기까지 저장합니다." if _stop_requested else ""
	refresh(not fast or rolled_over)
	_set_meter_progress(_progress.ratio() if limit == Session.UNLIMITED else totals["seasons"], false)


func _series_count(completed: int, limit: int) -> String:
	var target := "∞" if limit == Session.UNLIMITED else str(limit)
	return "%d / %s 시즌" % [completed, target]


func _series_totals(totals: Dictionary, limit: int) -> String:
	return "%s · %d경기 · 우승 %d회\n정산 %s 골드 · %s XP · 레벨 +%d" % [
		_series_count(totals.get("seasons", 0), limit), totals.get("games", 0), totals.get("championships", 0),
		Tokens.grouped(totals.get("gold", 0)), Tokens.grouped(totals.get("xp", 0)), totals.get("level_ups", 0)]


# --- Automatic run panel -------------------------------------------------------------------------------

func _auto_begin(target: int, fast: bool, series := false) -> void:
	_auto_running = true
	_auto_fast = fast
	_auto_tally = {"W": 0, "L": 0, "D": 0}
	_stop.text = "■  자동 진행 중단"
	var tone := Color("#c79bff") if fast else Color("#7fd0ff")
	%AutoMode.text = "▶▶ 고속" if fast else "▶ 일반"
	var chip := Kit.glass(18, 8)
	chip.bg_color = tone.darkened(0.45)
	chip.border_color = tone
	%AutoModeChip.add_theme_stylebox_override("panel", chip)
	var panel_style: StyleBoxFlat = %AutoPanel.get_theme_stylebox("panel")
	panel_style.border_color = tone
	%AutoTitle.text = "고속 자동 진행 중" if fast else "자동 진행 중"
	%AutoMeter.tint = tone
	%AutoMeter.max_value = maxf(1.0, target)
	_set_meter_progress(0.0, false)
	%AutoMeter.stripes = Presentation.current().options["effects"]
	%AutoLive.text = "표는 진행이 끝나면 갱신됩니다." if fast else "라운드마다 순위표와 결과를 갱신합니다."
	%AutoLive.add_theme_color_override("font_color", Tokens.MUTED)
	if series:
		%AutoTitle.text = "연속 시즌 진행"
		%AutoCount.text = _series_count(0, target)
		%AutoRound.text = "시즌 준비"
		%AutoGames.text = "저장 0경기"
		%AutoTally.text = "우승 0회"
	else:
		_auto_progress(0, target, 0)
	_update_controls()
	automatic_started.emit(target, fast)


func _auto_tick(completed: Array, day: int, rounds: int, target: int, games: int) -> void:
	for item in completed:
		var fixture: Dictionary = item["fixture"]
		if _user_id in [fixture["home"], fixture["away"]]:
			var kind := _outcome(fixture, item)
			_auto_tally[kind] += 1
			if not _auto_fast:
				var home: bool = fixture["home"] == _user_id
				%AutoLive.text = "R%d · %s %d : %d · %s" % [day, League.result_text(kind),
					item["home_score"] if home else item["away_score"], item["away_score"] if home else item["home_score"],
					_club_name(fixture["away"] if home else fixture["home"])]
				%AutoLive.add_theme_color_override("font_color", League.result_color(kind).lightened(0.25))
				_pop(%AutoLive)
	_auto_progress(rounds, target, games)
	round_finished.emit({"day": day, "rounds": rounds, "target": target, "games": games, "record": _auto_tally.duplicate()})


func _auto_progress(rounds: int, target: int, games: int) -> void:
	%AutoCount.text = "%d / %d 라운드" % [rounds, target]
	_set_meter_progress(rounds, true)
	var next := _season.next_fixture() if _season != null else {}
	%AutoRound.text = "현재 R%d" % next["day"] if not next.is_empty() else "시즌 종료"
	%AutoGames.text = "저장 %d경기" % games
	%AutoTally.text = _tally_text_from(_auto_tally)


func _set_meter_progress(value: float, animated: bool) -> void:
	if _meter_tween != null:
		_meter_tween.kill()
		_meter_tween = null
	if animated and Presentation.current().options["effects"] and is_inside_tree():
		_meter_tween = create_tween()
		_meter_tween.tween_property(%AutoMeter, "value", value, 0.18)
	else:
		%AutoMeter.value = value


func _auto_end(summary: Dictionary) -> void:
	_auto_running = false
	%AutoMeter.stripes = false
	automatic_finished.emit(summary)


# --- Season end ----------------------------------------------------------------------------------------

func _check_season_end() -> void:
	if _season == null or not _season.is_complete() or _was_complete:
		return
	_was_complete = true
	var receipt := _receipt()
	_show_ceremony(receipt)
	season_finished.emit(receipt)


func _show_ceremony(receipt: Dictionary) -> void:
	var rows := _season.standings()
	var mine := _row_of(rows, _user_id)
	var rank: int = receipt.get("rank", mine.get("rank", 0))
	var tier := SeasonReward.tier(_season.export_data()["season_id"])
	var champion := rank == 1
	%Trophy.visible = champion
	%Medal.visible = not champion
	%Medal.rank = rank
	%CeremonyTitle.text = "우승!" if champion else "시즌 종료"
	%CeremonyTitle.add_theme_color_override("font_color", Tokens.GOLD if champion else Color.WHITE)
	%CeremonySub.text = "%s · %s" % [TIER_NAMES[tier], "정규 시즌 1위" if champion else "최종 %d위" % rank]
	%CeremonyRecord.text = "%d승 %d패 %d무 · 승률 %s · %d개 구단" % [mine.get("wins", 0), mine.get("losses", 0),
		mine.get("draws", 0), League.pct(mine.get("win_pct", 0.0)), rows.size()]
	%CeremonyRewardBox.visible = not receipt.is_empty()
	if not receipt.is_empty():
		%CeremonyReward.text = "시즌 보상 +%s 골드" % Tokens.grouped(receipt["gold"])
		%CeremonyTier.text = "다음 시즌  " + _tier_change(tier, rank)
	%CeremonyNext.visible = _session != null
	%CeremonyRays.color = Tokens.GOLD if champion else Color("#7fb2ef")
	var layer: Control = %Ceremony
	layer.show()
	var effects: bool = Presentation.current().options["effects"]
	Presentation.current().play("signature" if champion else ("rare" if rank <= 3 else "reward"))
	Presentation.current().vibrate(80 if champion else 30)
	if not effects:
		layer.modulate.a = 1.0
		%CeremonyRays.strength = 0.6
		return
	var stage: Control = %CeremonyStage
	stage.pivot_offset = stage.size * 0.5
	stage.scale = Vector2(0.2, 0.2)
	layer.modulate.a = 0.0
	%CeremonyRays.strength = 0.0
	%CeremonyTitle.pivot_offset = %CeremonyTitle.size * 0.5
	%CeremonyTitle.scale = Vector2(1.6, 1.6)
	%CeremonyTitle.modulate.a = 0.0
	if _ceremony_tween != null:
		_ceremony_tween.kill()
	_ceremony_tween = create_tween()
	_ceremony_tween.tween_property(layer, "modulate:a", 1.0, 0.2)
	_ceremony_tween.parallel().tween_property(%CeremonyRays, "strength", 1.0 if champion else 0.55, 0.6)
	_ceremony_tween.parallel().tween_property(stage, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_ceremony_tween.tween_callback(_confetti.bind(champion))
	_ceremony_tween.tween_property(%CeremonyTitle, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_ceremony_tween.parallel().tween_property(%CeremonyTitle, "modulate:a", 1.0, 0.2)
	if champion:
		for wave in 2:
			_ceremony_tween.tween_interval(0.55)
			_ceremony_tween.tween_callback(_confetti.bind(true))


func _confetti(champion: bool) -> void:
	var effects: Control = %CeremonyEffects
	var centre: Vector2 = %CeremonyStage.get_global_rect().get_center() - effects.get_global_rect().position
	if not champion:
		Art.burst(effects, centre, Color("#9fd4ff"), 26, 0.9)
		return
	for tint in [Tokens.GOLD, Color("#ff6b6b"), Color("#4fc3ff"), Color("#6ff0a4"), Color.WHITE]:
		Art.burst(effects, centre + Vector2(randf_range(-160, 160), randf_range(-60, 40)), tint, 22, 1.4)


## Hides the season result layer; the season stays complete until the next season is started.
func close_ceremony() -> void:
	if _ceremony_tween != null:
		_ceremony_tween.kill()
		_ceremony_tween = null
	%Ceremony.hide()
	%Ceremony.modulate.a = 1.0
	%CeremonyStage.scale = Vector2.ONE
	%CeremonyTitle.scale = Vector2.ONE
	%CeremonyTitle.modulate.a = 1.0
	for effect in %CeremonyEffects.get_children():
		effect.queue_free()


# --- Text helpers --------------------------------------------------------------------------------------

func _club_name(id: String) -> String:
	if CLUB_NAMES.has(id):
		return CLUB_NAMES[id]
	if _season == null:
		return id
	return tr(str(_season.export_data()["clubs"].get(id, id)))


func _season_number(season_id: String) -> int:
	var found := RegEx.create_from_string("season-(\\d+)").search(season_id)
	return int(found.get_string(1)) if found != null else 1


func _receipt() -> Dictionary:
	return _session.reward_receipt() if _session != null else {}


func _tier_change(tier: int, rank: int) -> String:
	var next := SeasonReward.next_tier(tier, rank)
	var move := "승격" if next > tier else ("강등" if next < tier else "잔류")
	return "%s → %s · %s" % [TIER_NAMES[tier], TIER_NAMES[next], move]


func _new_season_text() -> String:
	var season_id: String = _season.export_data()["season_id"]
	return "시즌 %d 시작 · %s" % [_season_number(season_id), TIER_NAMES[SeasonReward.tier(season_id)]]


func _message(text: String) -> String:
	return MESSAGES.get(text, tr(text))


func _tally_text(form: Array) -> String:
	var tally := {"W": 0, "L": 0, "D": 0}
	for kind in form:
		tally[kind] += 1
	return _tally_text_from(tally)


func _tally_text_from(tally: Dictionary) -> String:
	return "%d승 %d패 %d무" % [tally["W"], tally["L"], tally["D"]]


## The user's game among the completed fixtures, as "승 5 : 3 · opponent".
func _user_line(completed: Array) -> String:
	for item in completed:
		var fixture: Dictionary = item["fixture"]
		if _user_id in [fixture["home"], fixture["away"]]:
			var home: bool = fixture["home"] == _user_id
			return "%s %d : %d · %s" % [League.result_text(_outcome(fixture, item)), item["home_score"] if home else item["away_score"],
				item["away_score"] if home else item["home_score"], _club_name(fixture["away"] if home else fixture["home"])]
	return "다른 구단 경기"


func _update_auto_hint() -> void:
	if _season == null or not is_node_ready():
		return
	if _scope.selected == 1:
		%AutoHint.text = SERIES_LABELS[_series_ranges.selected] + " · 시즌 보상 자동 정산"
		return
	var remaining := _season.remaining_rounds()
	var requested: int = AUTO_ROUNDS[_ranges.selected]
	var rounds := remaining if requested == 0 else mini(requested, remaining)
	%AutoHint.text = "남은 %d라운드 중 %d라운드 · %s" % [remaining, rounds, "고속: 종료 시 표 갱신" if _speed.selected == 1
		else "일반: 라운드마다 표 갱신"]


func _row_of(rows: Array, id: String) -> Dictionary:
	for row in rows:
		if row["club_id"] == id:
			return row
	return {}


func _chip(text: String, color: Color) -> PanelContainer:
	var chip := PanelContainer.new()
	var style := Kit.glass(16, 8)
	style.shadow_size = 0
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	chip.add_theme_stylebox_override("panel", style)
	chip.add_child(Kit.label(text, 16, color))
	return chip


func _empty(text: String) -> Control:
	var panel := Kit.panel(18)
	var label := Kit.label(text, 19, Tokens.MUTED)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(label)
	return panel


func _pop(node: Control) -> void:
	if not Presentation.current().options["effects"] or not node.is_inside_tree():
		return
	node.pivot_offset = node.size * 0.5
	var tween := node.create_tween()
	tween.tween_property(node, "scale", Vector2(1.04, 1.04), 0.08)
	tween.tween_property(node, "scale", Vector2.ONE, 0.14)


# --- Layout --------------------------------------------------------------------------------------------

func _layout() -> void:
	if not is_node_ready():
		return
	for margins in _margin_boxes:
		margins.add_theme_constant_override("margin_left", _side())
		margins.add_theme_constant_override("margin_right", _side())
	%CeremonyStage.custom_minimum_size.y = clampf(size.y * 0.26, 180.0, 380.0)


## Side margin that centres content within Tokens.MAX_WIDTH like the lobby, from the screen size alone.
func _side() -> int:
	return maxi(Tokens.EDGE, floori((size.x - Tokens.MAX_WIDTH) * 0.5))


func _margins(parent: Node, id: String) -> MarginContainer:
	var margins := MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margins.add_theme_constant_override("margin_top", 10)
	margins.add_theme_constant_override("margin_bottom", 12)
	_add(parent, margins, id)
	_margin_boxes.append(margins)
	return margins


func _vbox(parent: Node, id: String, gap: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	_add(parent, box, id)
	return box


func _add(parent: Node, node: Node, id: String) -> void:
	node.name = id
	parent.add_child(node)
	_own(node)


func _own(node: Node, id := "") -> void:
	if not id.is_empty():
		node.name = id
	node.owner = self
	node.unique_name_in_owner = true
