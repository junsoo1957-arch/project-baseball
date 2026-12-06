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
const AUTO_ROUNDS := [1, 5, 10, 0]
const AUTO_SEASONS := [5, 10, Session.UNLIMITED]
var _ranges: OptionButton
var _speed: OptionButton
var _auto: Button
var _stop: Button
var _stop_requested := false
var _back: Button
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
	_back = _button("‹  BACK", header)
	_back.pressed.connect(func():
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
	var labels := ["STANDINGS", "SCHEDULE", "BATTING", "PITCHING", "시즌 이력"]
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
	_add_automation()
	refresh()

func _add_automation() -> void:
	var controls := HBoxContainer.new()
	_root.add_child(controls)
	_ranges = OptionButton.new()
	for label in ["1라운드", "5라운드", "10라운드", "시즌 종료까지", "5시즌", "10시즌", "무한 시즌"]:
		_ranges.add_item(label)
	_speed = OptionButton.new()
	for label in ["일반", "고속"]:
		_speed.add_item(label)
	for option in [_ranges, _speed]:
		option.custom_minimum_size.y = 54
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		controls.add_child(option)
	_ranges.item_selected.connect(func(_index: int): _update_controls())
	_auto = _button("자동 진행", controls, true)
	_auto.custom_minimum_size.y = 54
	_auto.pressed.connect(_run_automatic)
	_stop = _button("중단", _root, true)
	_stop.custom_minimum_size.y = 54
	_stop.hide()
	_stop.pressed.connect(_request_stop)


func _request_stop() -> void:
	if not _stop.visible or _stop_requested:
		return
	_stop_requested = true
	_stop.disabled = true
	_status.text = "중단 요청 · 진행 중인 경기까지 저장합니다."


func _should_stop() -> bool:
	return _stop_requested


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and is_node_ready():
		_request_stop()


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

func refresh(rebuild_table := true) -> void:
	if not is_node_ready():
		return
	if rebuild_table:
		for child in _body.get_children():
			_body.remove_child(child)
			child.queue_free()
	_update_controls()
	if _season == null:
		_summary.text = "No season loaded"
		return
	var data := _season.export_data()
	var fixtures: Array = data["schedule"]
	var results: Dictionary = data["results"]
	var rows := _season.standings()
	var my_rank := "—"
	var record := "0승 0패 0무"
	for row in rows:
		if row["club_id"] == _user_id:
			my_rank = str(row["rank"])
			record = "%d승 %d패 %d무" % [row["wins"], row["losses"], row["draws"]]
	_summary.text = "%s · %s위 · %s\n리그 경기 %d / %d" % [SeasonReward.TIERS[SeasonReward.tier(data["season_id"])], my_rank, record, results.size(), fixtures.size()]
	_progress.max_value = max(1, fixtures.size())
	_progress.value = results.size()
	if not rebuild_table:
		return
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
		4:
			_show_history()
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

func _show_history() -> void:
	if _session == null:
		return
	var history := _session.history(20)
	var current := _session.reward_receipt()
	if not current.is_empty():
		current["stats"] = _session.season_summary()
		history.append(current)
	history.reverse()
	if history.is_empty():
		_label("완료된 시즌이 없습니다.", _body)
	for row in history:
		var stats: Dictionary = row.get("stats", {})
		var detail := "시즌 보상 %d GOLD" % row["gold"]
		if not stats.is_empty():
			detail = "%d승 %d패 %d무 · 승률 %.1f%%\n총 %d GOLD · %d XP · 레벨 +%d" % [
				stats["wins"], stats["losses"], stats["draws"], 100.0 * stats["win_pct"],
				row["gold"] + stats["match_gold"], stats["xp"], stats["level_ups"]]
		var number := str(row["season_id"]).get_slice(":season-", 1).get_slice(":", 0)
		_line("시즌 %s · %d위" % [number if not number.is_empty() else "—", row["rank"]], detail, row["rank"] == 1)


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

func _update_controls() -> void:
	var unavailable := _busy or _season == null or _season.is_complete()
	_back.disabled = _busy
	_next.disabled = unavailable or (_runner == null and _session == null)
	_day.disabled = _next.disabled
	_ranges.disabled = _busy or _session == null or _season == null
	_speed.disabled = _ranges.disabled
	_auto.disabled = _ranges.disabled or (_season.is_complete() and _ranges.selected < AUTO_ROUNDS.size())
	_restart.visible = _session != null and _season != null and _season.is_complete()
	_restart.disabled = _busy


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
		_status.text = "%d경기 저장 완료" % completed.size() if _session.last_error.is_empty() else _session.last_error
	else:
		if round_only:
			completed = _runner.play_day()
		else:
			var result := _runner.play_next()
			if not result.is_empty():
				completed.append(result)
		_status.text = "%d경기 완료" % completed.size() if _runner.last_error.is_empty() else _runner.last_error
	var committed := Time.get_ticks_usec()
	_unlock()
	last_advance_metrics = {"games": completed.size(), "advance_usec": committed - started,
		"save_usec": _session.last_save_usec if _session != null else 0,
		"peak_simulation_slice_usec": _session.last_slice_usec if _session != null else 0,
		"refresh_usec": Time.get_ticks_usec() - committed}
	if not completed.is_empty():
		season_changed.emit()


func _unlock() -> void:
	# Buffered taps are delivered while the guard and buttons are still locked.
	Input.flush_buffered_events()
	_busy = false
	refresh()


func _run_automatic() -> void:
	if _busy or _session == null or _season == null or (_season.is_complete() and _ranges.selected < AUTO_ROUNDS.size()):
		return
	_busy = true
	_stop_requested = false
	_stop.disabled = false
	_stop.show()
	_update_controls()
	Presentation.current().play("click")
	if _ranges.selected >= AUTO_ROUNDS.size():
		await _run_season_series()
		return
	var requested: int = AUTO_ROUNDS[_ranges.selected]
	var target := _season.remaining_rounds()
	if requested > 0:
		target = mini(target, requested)
	var fast := _speed.selected == 1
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
		if not fast and not _stop_requested and failure.is_empty():
			_status.text = "%d라운드 저장 완료 · %d/%d라운드 · %d경기 누적" % [day, rounds, target, games]
			await get_tree().process_frame
	_stop.hide()
	var ending := "시즌 종료" if _season.is_complete() else ("자동 진행 중단" if _stop_requested else "자동 진행 완료")
	if not failure.is_empty():
		ending = "저장 또는 진행 실패 · " + failure
	_status.text = "%s · %d/%d라운드 · %d경기 저장" % [ending, rounds, target, games]
	_unlock()


func _run_season_series() -> void:
	var limit: int = AUTO_SEASONS[_ranges.selected - AUTO_ROUNDS.size()]
	var fast := _speed.selected == 1
	var totals := await _session.run_seasons(limit, get_tree(), fast, _should_stop,
		_render_season_series.bind(limit, fast))
	_season = _session.season
	_stop.hide()
	var message := "연속 시즌 중단" if _stop_requested else "연속 시즌 완료"
	if not _session.last_error.is_empty():
		message = "저장 또는 진행 실패 · " + _session.last_error
	_status.text = "%s · %s" % [message, _series_totals(totals, limit)]
	_unlock()
	if totals.get("games", 0) > 0:
		season_changed.emit()


func _render_season_series(totals: Dictionary, limit: int, fast: bool) -> void:
	_season = _session.season
	var fixture := _season.next_fixture()
	var phase := "%d라운드 예정" % fixture["day"] if not fixture.is_empty() else "시즌 정산 완료"
	if not _stop_requested:
		_status.text = "%s · %s" % [_series_totals(totals, limit), phase]
	refresh(not fast)


func _series_totals(totals: Dictionary, limit: int) -> String:
	var completed := str(totals.get("seasons", 0))
	var target := "∞" if limit == Session.UNLIMITED else str(limit)
	return "%s/%s시즌 · %d경기 · 우승 %d회\n정산 %d GOLD · %d XP · 레벨 +%d" % [
		completed, target, totals.get("games", 0), totals.get("championships", 0),
		totals.get("gold", 0), totals.get("xp", 0), totals.get("level_ups", 0)]
