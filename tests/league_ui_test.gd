extends SceneTree
## PB-CLAUDE-004 league screen through the real main scene: Korean labels, standings and season figures that
## match the saved season, schedule and records, manual and automatic play (normal, fast, stop), the season
## end ceremony, the next season and phone/foldable layouts. Games are played by the real league session.

const SIZES := [Vector2i(720, 1280), Vector2i(720, 1600), Vector2i(720, 1840), Vector2i(1068, 1280)]
const League := preload("res://scripts/ui/league_art.gd")
const SeasonReward := preload("res://scripts/domain/season_reward.gd")

var _failures := 0
var _main: Control
var _events: Array = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	TranslationServer.set_locale("ko")
	_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	_main.save_directory = "user://test-league-ui-" + Crypto.new().generate_random_bytes(8).hex_encode()
	root.add_child(_main)
	await process_frame
	var screen := await _open()
	await _test_start(screen)
	await _test_manual(screen)
	await _test_automatic(screen)
	await _test_tabs(screen)
	await _test_layouts(screen)
	await _test_season_end(screen)
	screen = await _reopen(screen)
	_check(not screen.get_node("%Ceremony").visible, "Reopening a finished season replayed the ceremony")
	_check(screen.get_node("%NextSeason").visible and screen.get_node("%Body").get_node_or_null("SeasonResult") != null,
		"Finished season did not offer the next season")
	await _test_next_season(screen)
	await _test_series(screen)
	_main.queue_free()
	await process_frame
	if _failures == 0:
		print("League UI: Korean labels, standings, schedule, records, manual and automatic play, stop, ceremony, next season and layouts passed.")
	quit(1 if _failures else 0)


func _open() -> Control:
	_main.get_node("%Lobby").get_node("%LeagueTab").pressed.emit()
	await _frames(3)
	var screen: Control = _main.get_node("LeagueScreen")
	for name in ["automatic_started", "round_finished", "automatic_finished", "season_finished"]:
		screen.connect(name, func(value = null, extra = null) -> void: _events.append(name))
	return screen


func _reopen(screen: Control) -> Control:
	screen.back_requested.emit()
	await _frames(3)
	return await _open()


func _test_start(screen: Control) -> void:
	_check(screen.get_node("Margins/Layout/Header/Title").text == "리그", "Header title is not Korean")
	_check(screen.get_node("%Tier").text == "루키 리그", "Tier chip missing: " + screen.get_node("%Tier").text)
	_check(screen.get_node("%ClubName").text == tr(_main._store.club.club_name), "Club name missing")
	_check_korean(screen)
	var rows := _standing_rows(screen)
	_check(rows.size() == 6 and rows.filter(func(row) -> bool: return row.highlight).size() == 1,
		"Standings need six rows with one highlighted user club")
	_check(rows[0].emblem != null and rows[0].emblem.club_name.length() > 2, "Standings emblem lost the club name")
	_check(screen.get_node("%ProgressText").text.begins_with("라운드 0 / 30"), "Season progress missing")
	var next = screen.get_node("%Body").get_child(0)
	_check(next is League.FixtureRow and next.next, "Standings tab does not lead with the next game")


func _test_manual(screen: Control) -> void:
	var store = _main._store
	screen._next.pressed.emit()
	screen._next.pressed.emit()
	screen._day.pressed.emit()
	_check(screen._busy and screen._status.text.contains("진행 중"), "Manual game gave no immediate feedback")
	await _idle(screen)
	_check(store.league_snapshot()["results"].size() == 1, "Repeated taps saved more than one game")
	_check(screen._status.text.begins_with("1경기 저장 완료"), "Manual status: " + screen._status.text)
	_compare_table(screen, "after one game")
	screen._day.pressed.emit()
	await _idle(screen)
	_check(screen._season.remaining_rounds() == 29, "Next round did not finish the first round")


func _test_automatic(screen: Control) -> void:
	var store = _main._store
	# Normal speed: the run panel replaces the controls and the table follows every round.
	_events.clear()
	screen._ranges.select(1)
	screen._speed.select(0)
	screen._auto.pressed.emit()
	_check(screen.get_node("%AutoPanel").visible and not screen.get_node("%AutoBox").visible and screen._stop.visible,
		"Automatic run did not show its progress panel")
	_check(screen.get_node("%AutoMode").text == "▶ 일반" and screen.get_node("%AutoCount").text == "0 / 5 라운드",
		"Normal run header: " + screen.get_node("%AutoCount").text)
	var waited := 0
	while not _events.has("round_finished") and waited < 4000:
		await process_frame
		waited += 1
	_check(screen.get_node("%AutoCount").text == "1 / 5 라운드" and not screen.get_node("%AutoLive").text.is_empty(),
		"Normal run did not report the first round")
	_compare_table(screen, "during a normal run")
	await _idle(screen)
	_check(not screen.get_node("%AutoPanel").visible and screen.get_node("%AutoBox").visible, "Run panel stayed open")
	_check(screen._season.remaining_rounds() == 24 and screen._status.text.begins_with("자동 진행 완료 · 5/5라운드"),
		"Five rounds were not played: " + screen._status.text)
	_check(_events.slice(0, 1) == ["automatic_started"] and _events.count("round_finished") == 5
		and _events.back() == "automatic_finished", "Automatic signals: %s" % [_events])
	# High speed with a stop: the in-flight game is kept and nothing else starts.
	_events.clear()
	screen._ranges.select(2)
	screen._speed.select(1)
	screen._auto.pressed.emit()
	_check(screen.get_node("%AutoMode").text == "▶▶ 고속" and screen.get_node("%AutoMeter").stripes == screen.Presentation.current().options["effects"],
		"Fast run is not marked")
	var session = screen._session
	waited = 0
	while session.active_fixture.is_empty() and screen._busy and waited < 4000:
		await process_frame
		waited += 1
	var before: int = store.league_snapshot()["results"].size()
	var active: String = session.active_fixture.get("id", "")
	screen._stop.pressed.emit()
	_check(screen._stop.disabled and screen._stop.text.begins_with("중단 요청됨"), "Stop button did not acknowledge")
	await _idle(screen)
	var results: Dictionary = store.league_snapshot()["results"]
	_check(results.size() == before + 1 and results.has(active), "Stop did not keep only the in-flight game")
	_check(screen._status.text.begins_with("자동 진행 중단"), "Stop status: " + screen._status.text)
	_check(not screen.get_node("%AutoPanel").visible and not screen._stop.visible, "Stopped run left the panel open")
	_compare_table(screen, "after a fast stop")


func _test_tabs(screen: Control) -> void:
	var data: Dictionary = screen._season.export_data()
	var played := 0
	var upcoming := 0
	for fixture in data["schedule"]:
		if screen._user_id in [fixture["home"], fixture["away"]]:
			if data["results"].has(fixture["id"]):
				played += 1
			else:
				upcoming += 1
	screen._select_tab(1)
	var rows: Array = []
	for child in screen.get_node("%Body").get_children():
		if child is League.FixtureRow:
			rows.append(child)
	_check(screen.get_node("%Body").get_node_or_null("NextMatch") != null, "Schedule lost the next match card")
	# The next game is the match card above the list; every other game of the season is a row.
	_check(rows.size() == played + upcoming - 1, "Schedule rows %d, expected %d" % [rows.size(), played + upcoming - 1])
	var latest = rows[0]
	_check(not latest.kind.is_empty() and latest.round_number >= rows[1].round_number, "Results are not newest first")
	for row in rows:
		if row.kind.is_empty():
			continue
		var fixture := _fixture(data, screen._user_id, row.round_number)
		var result: Dictionary = data["results"][fixture["id"]]
		var home: bool = fixture["home"] == screen._user_id
		var mine: int = result["home_score"] if home else result["away_score"]
		var theirs: int = result["away_score"] if home else result["home_score"]
		_check(row.score == "%d : %d" % [mine, theirs] and row.kind == ("W" if mine > theirs else ("L" if mine < theirs else "D")),
			"Schedule row R%d disagrees with the saved result" % row.round_number)
	for tab in [2, 3]:
		screen._select_tab(tab)
		var expected := 0
		for record in screen._season.player_records():
			if record["club_id"] == screen._user_id and record["stats"].has("at_bats") == (tab == 2):
				expected += 1
		var lines := screen.get_node("%Body").get_children().filter(func(child) -> bool: return child is League.StatRow)
		_check(lines.size() == expected and expected > 0, "Record tab %d shows %d of %d players" % [tab, lines.size(), expected])
		_check_korean(screen)
	screen._select_tab(0)


func _test_layouts(screen: Control) -> void:
	var previous := root.size
	for resolution in SIZES:
		root.size = resolution
		await _frames(4)
		var visible := root.get_visible_rect()
		for target in [screen._back, screen._next, screen._day, screen._auto, screen._ranges.item(3), screen._speed.item(1)]:
			_check(visible.encloses(target.get_global_rect()) and target.size.y >= 56.0,
				"%s clipped or small at %s" % [target.name, resolution])
		screen._scope.item(1).pressed.emit()
		await _frames(2)
		var series_button: Button = screen._series_ranges.item(2)
		_check(series_button.is_visible_in_tree() and visible.encloses(series_button.get_global_rect())
			and series_button.size.y >= 56.0, "Unlimited range clipped or small at %s" % resolution)
		screen._scope.item(0).pressed.emit()
		await _frames(2)
		var scroll: Rect2 = screen.get_node("%BodyScroll").get_global_rect()
		var rows := _standing_rows(screen)
		_check(rows.size() == 6 and scroll.encloses(rows[5].get_global_rect().grow(-1)),
			"Whole standings table not visible without scrolling at %s" % resolution)
		_check(screen.get_node("%Margins").get_global_rect().size.x <= resolution.x + 0.5, "Content wider than %s" % resolution)
	root.size = previous
	await _frames(3)


func _test_season_end(screen: Control) -> void:
	var store = _main._store
	_events.clear()
	screen._ranges.select(3)
	screen._speed.select(1)
	screen._auto.pressed.emit()
	await _idle(screen)
	_check(screen._season.is_complete() and screen._auto.disabled, "Season did not finish")
	_check(_events.count("season_finished") == 1, "season_finished signals: %s" % [_events])
	var receipt: Dictionary = store.league_reward()
	var rank: int = receipt["rank"]
	_check(screen.get_node("%Ceremony").visible, "Season end ceremony missing")
	_check(screen.get_node("%CeremonyTitle").text == ("우승!" if rank == 1 else "시즌 종료")
		and screen.get_node("%Trophy").visible == (rank == 1) and screen.get_node("%Medal").rank == rank,
		"Ceremony does not match rank %d" % rank)
	_check(screen.get_node("%CeremonyReward").text == "시즌 보상 +%s 골드" % screen.Tokens.grouped(receipt["gold"]),
		"Ceremony reward differs from the saved receipt")
	var next_tier := SeasonReward.next_tier(0, rank)
	_check(screen.get_node("%CeremonyTier").text.contains(screen.TIER_NAMES[next_tier]), "Ceremony tier change missing")
	_check(screen.get_node("%NextTier").text.contains(screen.TIER_NAMES[next_tier])
		and screen.get_node("%NextReward").text.contains(screen.Tokens.grouped(receipt["gold"])), "Next season panel is empty")
	var gold: int = store.gold()
	screen.close_ceremony()
	_check(not screen.get_node("%Ceremony").visible and screen._restart.visible, "Ceremony did not close")
	screen._check_season_end()
	_check(not screen.get_node("%Ceremony").visible and store.gold() == gold, "Season end repeated")
	_check_korean(screen)


func _test_next_season(screen: Control) -> void:
	var store = _main._store
	var receipt: Dictionary = store.league_reward()
	screen._was_complete = false
	screen._check_season_end()
	screen.get_node("%CeremonyNext").pressed.emit()
	await _frames(2)
	var tier := SeasonReward.next_tier(0, int(receipt["rank"]))
	_check(not screen.get_node("%Ceremony").visible and not screen._season.is_complete(), "Next season did not start")
	_check(screen._status.text == "시즌 2 시작 · " + screen.TIER_NAMES[tier], "Next season status: " + screen._status.text)
	_check(screen.get_node("%Tier").text == screen.TIER_NAMES[tier] and screen.get_node("%SeasonLine").text.begins_with("시즌 2"),
		"Season card did not move to season 2")
	_check(store.league_history().size() == 1 and screen.get_node("%ManualRow").visible and not screen.get_node("%NextSeason").visible,
		"Next season controls")


func _test_series(screen: Control) -> void:
	var store = _main._store
	screen._scope.item(1).pressed.emit()
	screen._series_ranges.item(0).pressed.emit()
	screen._speed.select(1)
	screen._auto.pressed.emit()
	_check(screen.get_node("%AutoCount").text == "0 / 5 시즌" and not screen._ranges.visible,
		"Series selection did not start in the original progress panel")
	var rollover_frames := 0
	while store.league_history().size() == 1 and screen._busy and rollover_frames < 60000:
		await process_frame
		rollover_frames += 1
	_check(screen.get_node("%SeasonLine").text.begins_with("시즌 3 ·"),
		"Fast rollover did not update the season card")
	await _idle(screen)
	_check(screen._season.is_complete() and screen.get_node("%Ceremony").visible and store.league_history().size() == 5,
		"Series did not settle seasons 2 through 6 and show the final ceremony")
	screen.close_ceremony()
	screen._tabs.item(4).pressed.emit()
	var history := screen.get_node("%Body")
	_check(history.get_child_count() == 7 and history.get_child(1).get_child(0).get_child(0).text.begins_with("시즌 6"),
		"History should show the current receipt and five archived seasons with the newest first")
	var gold_before: int = store.gold()
	screen._series_ranges.item(2).pressed.emit()
	screen._auto.pressed.emit()
	_check(screen.get_node("%AutoCount").text == "0 / ∞ 시즌", "Unlimited count not shown")
	var waited := 0
	while screen._session.active_fixture.is_empty() and screen._busy and waited < 4000:
		await process_frame
		waited += 1
	var active: String = screen._session.active_fixture.get("id", "")
	screen._stop.pressed.emit()
	await _idle(screen)
	var saved: Dictionary = store.league_snapshot()
	_check(saved["season_id"].contains(":season-7") and saved["results"].size() == 1
		and saved["results"].has(active) and store.league_history().size() == 6 and store.gold() >= gold_before,
		"Unlimited play did not roll forward and stop at the active fixture")
	var directory: String = _main.save_directory
	var gold: int = store.gold()
	_main.queue_free()
	await process_frame
	_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	_main.save_directory = directory
	root.add_child(_main)
	await process_frame
	screen = await _open()
	_check(_main._store.gold() == gold and screen._season.progress()["completed"] == 1
		and not screen.get_node("%Ceremony").visible, "Reload did not restore the saved series checkpoint")
	screen._next.pressed.emit()
	await _idle(screen)
	_check(screen._season.progress()["completed"] == 2 and _main._store.league_history().size() == 6,
		"Reopened game could not continue without duplicating the archive")


## Rows, season card and stat tiles show the saved season's standings.
func _compare_table(screen: Control, moment: String) -> void:
	var expected: Array = screen._season.standings()
	var rows := _standing_rows(screen)
	if rows.is_empty():
		return
	for index in rows.size():
		var shown: Dictionary = rows[index].data
		var real: Dictionary = expected[index]
		_check(shown["club_id"] == real["club_id"] and shown["wins"] == real["wins"] and shown["losses"] == real["losses"]
			and shown["draws"] == real["draws"] and is_equal_approx(shown["win_pct"], real["win_pct"])
			and is_equal_approx(shown["games_back"], real["games_back"]), "Standings row %d differs %s" % [index, moment])
	for real in expected:
		if real["club_id"] == screen._user_id:
			_check(screen._summary.text == "%d위 · %d승 %d패 %d무" % [real["rank"], real["wins"], real["losses"], real["draws"]]
				and screen.get_node("%PctValue").text == "%.3f" % real["win_pct"], "Season card differs %s" % moment)


func _standing_rows(screen: Control) -> Array:
	return screen.get_node("%Body").get_children().filter(func(child) -> bool: return child is League.StandingRow)


func _fixture(data: Dictionary, user: String, day: int) -> Dictionary:
	for fixture in data["schedule"]:
		if fixture["day"] == day and user in [fixture["home"], fixture["away"]]:
			return fixture
	return {}


## Visible labels and buttons carry Korean text; only the VS mark, RA9 and digits may be Latin.
func _check_korean(screen: Control) -> void:
	var latin := RegEx.create_from_string("[A-Za-z]{2,}")
	for node in screen.find_children("*", "", true, false):
		if not (node is Label or node is Button) or not node.is_visible_in_tree():
			continue
		var text: String = node.text
		for found in latin.search_all(text):
			if found.get_string() not in ["VS", "RA"]:
				_check(false, "English text left in the league screen: " + text)


func _idle(screen: Control) -> void:
	var guard := 0
	while screen._busy and guard < 60000:
		await process_frame
		guard += 1


func _frames(count: int) -> void:
	for index in count:
		await process_frame


func _check(valid: bool, message: String) -> void:
	if not valid:
		printerr(message)
		_failures += 1
