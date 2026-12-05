extends Control
const Presentation = preload("res://scripts/ui/presentation.gd")
## Standalone PB-018C view. Caller owns season lifetime and persistence.
const Season = preload("res://scripts/domain/league_season.gd")
const SeasonReward = preload("res://scripts/domain/season_reward.gd")
const Runner = preload("res://scripts/services/league_runner.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Session = preload("res://scripts/services/league_session.gd")
var _session: Session
signal back_requested
signal season_changed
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
const INPUT_SETTLE_SECONDS := 0.22
var last_advance_metrics: Dictionary = {}
var _progress: ProgressBar

func bind_season(season: Season, runner: Runner, user_id: String, catalog: Catalog = null) -> void:
	_season = season
	_runner = runner
	_user_id = user_id
	_catalog = catalog
	if is_node_ready():
		refresh()

func bind_session(session: Session, user_id: String, catalog: Catalog) -> void:
	_session = session
	bind_season(session.season, null, user_id, catalog)

func _ready() -> void:
	var background := ColorRect.new()
	background.color = Color("#101c32")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	var inset := MarginContainer.new()
	inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		inset.add_theme_constant_override("margin_" + side, 16)
	add_child(inset)
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", 12)
	inset.add_child(_root)
	var header := HBoxContainer.new()
	_root.add_child(header)
	var back := _button("‹  BACK", header)
	back.pressed.connect(func():
		if not _busy:
			back_requested.emit())
	var title := _label("LEAGUE  /  SEASON", header, 26, Color("#f4d37d"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary = _label("", _root, 20)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_progress = ProgressBar.new()
	_progress.custom_minimum_size.y = 22
	_root.add_child(_progress)
	var tabs := HBoxContainer.new()
	_root.add_child(tabs)
	var labels := ["STANDINGS", "SCHEDULE", "BATTING", "PITCHING"]
	for i in range(labels.size()):
		var tab := _button(labels[i], tabs)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(_select_tab.bind(i))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_root.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 6)
	scroll.add_child(_body)
	_status = _label("", _root, 17, Color("#f4d37d"))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := HBoxContainer.new()
	_root.add_child(actions)
	_next = _button("NEXT GAME", actions, true)
	_day = _button("NEXT ROUND", actions, true)
	for button in [_next, _day]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next.pressed.connect(_advance.bind(false))
	_day.pressed.connect(_advance.bind(true))
	_restart = _button("NEXT SEASON", _root)
	_restart.pressed.connect(_restart_season)
	refresh()

func _label(value: String, parent: Node, font_size: int = 18, color: Color = Color("#eef3ff")) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _button(value: String, parent: Node, manual_sound := false) -> Button:
	var button := Button.new()
	button.text = value
	if manual_sound:
		button.set_meta(&"manual_click_sound", true)
	button.custom_minimum_size.y = 48
	button.add_theme_font_size_override("font_size", 16)
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#253c60") if state == "normal" else Color("#365784")
		style.border_color = Color("#a68b52")
		style.set_border_width_all(1)
		style.set_corner_radius_all(8)
		button.add_theme_stylebox_override(state, style)
	parent.add_child(button)
	return button

func _select_tab(index: int) -> void:
	if _busy or _tab == index:
		return
	_tab = index
	refresh()

func refresh() -> void:
	if not is_node_ready():
		return
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_next.disabled = _busy or _season == null or (_runner == null and _session == null)
	_day.disabled = _next.disabled
	_restart.visible = _session != null and _season != null and _season.is_complete()
	_restart.disabled = _busy
	if _season == null:
		_summary.text = "No season loaded"
		return
	var data := _season.export_data()
	var fixtures: Array = data["schedule"]
	var results: Dictionary = data["results"]
	var rows := _season.standings()
	var my_rank := "—"
	for row in rows:
		if row["club_id"] == _user_id:
			my_rank = str(row["rank"])
	_summary.text = "%s  •  Rank %s\nLeague games %d / %d" % [SeasonReward.TIERS[SeasonReward.tier(data["season_id"])], my_rank, results.size(), fixtures.size()]
	_progress.max_value = max(1, fixtures.size())
	_progress.value = results.size()
	var next := _season.next_fixture()
	if next.is_empty():
		_next.disabled = true
		_day.disabled = true
		_label("SEASON COMPLETE", _body, 22, Color("#f4d37d"))
		if _session != null:
			var receipt := _session.reward_receipt()
			if not receipt.is_empty():
				_line("CHAMPION" if receipt["rank"] == 1 else "FINAL RANK %d" % receipt["rank"], "SEASON REWARD  +%d GOLD (SAVED)" % receipt["gold"], true)
				var tier := SeasonReward.tier(receipt["season_id"])
				var next_tier := SeasonReward.next_tier(tier, int(receipt["rank"]))
				_label("%s  →  %s" % [SeasonReward.TIERS[tier], SeasonReward.TIERS[next_tier]], _body, 18)
	else:
		_label("Next: %s vs %s" % [data["clubs"][next["home"]], data["clubs"][next["away"]]], _body, 17).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	match _tab:
		0:
			for row in rows:
				_line("%d  %s" % [row["rank"], row["name"]], "%d G   %d W  %d L  %d D   %.3f   GB %.1f" % [row["games"], row["wins"], row["losses"], row["draws"], row["win_pct"], row["games_back"]], row["club_id"] == _user_id)
		1:
			for fixture in fixtures:
				if _user_id not in [fixture["home"], fixture["away"]]:
					continue
				var home: bool = fixture["home"] == _user_id
				var opponent: String = fixture["away"] if home else fixture["home"]
				var result: Dictionary = results.get(fixture["id"], {})
				var detail := "UPCOMING" if result.is_empty() else "%d : %d (home : away)" % [result["home_score"], result["away_score"]]
				_line("ROUND %d  •  %s  %s" % [fixture["day"], "HOME" if home else "AWAY", data["clubs"][opponent]], detail, false)
		_:
			for row in _season.player_records():
				if row["club_id"] != _user_id:
					continue
				var stats: Dictionary = row["stats"]
				if stats.has("at_bats") != (_tab == 2):
					continue
				var name: String = row["player_id"]
				if _catalog != null:
					name = _catalog.find_player(name).get("name", name)
				if _tab == 2:
					var avg := "—" if row["avg"] == null else "%.3f" % row["avg"]
					_line(name, "AVG %s   H %d   HR %d   RBI %d" % [avg, stats["hits"], stats["home_runs"], stats["runs_batted_in"]], false)
				else:
					var outs: int = stats["outs_recorded"]
					var ra9 := "—" if row["ra9"] == null else "%.2f" % row["ra9"]
					@warning_ignore("integer_division")
					_line(name, "IP %d.%d   SO %d   RA9 %s" % [outs / 3, outs % 3, stats["strikeouts"], ra9], false)

func _line(title: String, detail: String, highlight: bool) -> void:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#293d59") if highlight else Color("#192b45")
	style.border_color = Color("#e7c36b") if highlight else Color("#36516c")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
	_body.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	_label(title, box, 19, Color("#f4d37d") if highlight else Color("#eef3ff")).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(detail, box, 16).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _restart_season() -> void:
	if _busy or _session == null:
		return
	_busy = true
	var ok := _session.restart()
	_season = _session.season
	_status.text = "New season saved" if ok else _session.last_error
	_busy = false
	refresh()
	if ok:
		season_changed.emit()

func _advance(round_only: bool) -> void:
	if _busy or (_runner == null and _session == null) or _season == null or _season.is_complete():
		return
	_busy = true
	Presentation.current().play("click")
	_next.disabled = true
	_day.disabled = true
	_restart.disabled = true
	_status.text = "라운드 진행 중..." if round_only else "경기 진행 중..."
	var started := Time.get_ticks_usec()
	await get_tree().process_frame
	var completed: Array = []
	if _session != null:
		completed = await _session.advance_cooperative(round_only, get_tree())
		_season = _session.season
		_status.text = "%d game(s) saved" % completed.size() if _session.last_error.is_empty() else _session.last_error
	else:
		if round_only:
			completed = _runner.play_day()
		else:
			var result := _runner.play_next()
			if not result.is_empty():
				completed.append(result)
		_status.text = "%d game(s) completed" % completed.size() if _runner.last_error.is_empty() else _runner.last_error
	var advance_usec := Time.get_ticks_usec() - started
	var render_started := Time.get_ticks_usec()
	refresh()
	last_advance_metrics = {"games": completed.size(), "advance_usec": advance_usec,
		"save_usec": _session.last_save_usec if _session != null else 0,
		"peak_simulation_slice_usec": _session.last_slice_usec if _session != null else 0,
		"refresh_usec": Time.get_ticks_usec() - render_started}
	if not completed.is_empty():
		season_changed.emit()
	# Deliver buffered events while the controls are still disabled. No taps are queued as actions.
	await get_tree().create_timer(INPUT_SETTLE_SECONDS).timeout
	Input.flush_buffered_events()
	_busy = false
	_next.disabled = _season.is_complete()
	_day.disabled = _next.disabled
	_restart.disabled = false
