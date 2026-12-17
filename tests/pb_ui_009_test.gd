extends SceneTree
## PB-UI-009: growth result screen and the screens moved onto the shared navy kit.
## - coach feedback: the JSON validates, broken files are refused, lines follow the real result and carry its numbers;
## - club growth: one training session opens the separate result screen whose numbers equal the saved card, the
##   growth formula and the saved training log; gold is charged once; the log survives a reload;
## - save compatibility: saves without the log load, malformed logs are refused and the backup is recovered;
## - career amateur and pro: the result screen shows the saved receipt, condition, history and position rival;
##   the pro log is optional, validated and recovered from the backup when broken;
## - layout: the result, settings, save data and batting practice screens stay inside phone, Fold and split windows
##   with touch-sized buttons, and their back buttons return to the lobby.

const Card = preload("res://scripts/domain/player_card.gd")
const Report = preload("res://scripts/ui/growth_report.gd")
const Codec = preload("res://scripts/infrastructure/profile_codec.gd")
const ProfileStore = preload("res://scripts/infrastructure/profile_store.gd")
const CareerStore = preload("res://scripts/infrastructure/career_store.gd")
const CareerScreen = preload("res://scenes/career/career_screen.tscn")
const Pro = preload("res://scripts/domain/career_pro.gd")
const Setup = preload("res://scripts/services/career_setup.gd")
const PRO_V4 := "res://tests/fixtures/pb_career_004/pro_home.json"
const PLAYER := {"name": "정하준", "number": 11, "position": "SS", "throws": "R", "bats": "R",
	"appearance": "navy", "talent": "balanced", "background": "unknown", "goal": "team"}
const WINDOWS := {
	"phone-360x800": Vector2i(360, 800),
	"phone-720x1280": Vector2i(720, 1280),
	"fold-cover-360x922": Vector2i(360, 922),
	"fold-open-600x720": Vector2i(600, 720),
	"split-412x450": Vector2i(412, 450),
	"tablet-540x720": Vector2i(540, 720),
}

var _main: Control
var _failures := 0
var _checks := 0
var _folders: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	TranslationServer.set_locale("ko")
	_coach_feedback()
	_training_log_codec()
	_main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	_main.save_directory = _folder("test-ui009-")
	root.add_child(_main)
	await process_frame
	_seed()
	await _club_growth()
	await _layouts()
	_profile_recovery()
	_main.queue_free()
	await process_frame
	await _career_amateur()
	await _career_pro()
	for folder in _folders:
		_clean(folder)
	print("PB-UI-009 growth result, training logs and unified screens: checks=%d failures=%d" % [_checks, _failures])
	quit(1 if _failures else 0)


# --- Coach feedback -------------------------------------------------------------------------------------------------

func _coach_feedback() -> void:
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string(Report.FEEDBACK))
	_expect(Report.valid_feedback(config), "coach_feedback.json is invalid")
	var broken: Dictionary = config.duplicate(true)
	broken["lines"][0]["when"] = "lucky_day"
	_expect(not Report.valid_feedback(broken), "unknown coach condition accepted")
	broken = config.duplicate(true)
	broken["lines"][0]["text"] = "보너스 {bonus}"
	_expect(not Report.valid_feedback(broken), "unknown placeholder accepted")
	broken = config.duplicate(true)
	broken["lines"] = broken["lines"].filter(func(entry: Dictionary) -> bool: return entry["when"] != "steady")
	_expect(not Report.valid_feedback(broken), "feedback without a fallback line accepted")
	_expect(Report.coach_line({"xp": 30}, {"version": 2}).is_empty(), "invalid feedback still produced a line")
	var level_up := Report.coach_line({"level": 3, "level_before": 2, "max_level": 10, "xp": 30, "remaining": 65,
		"gains": "컨택 +1", "skill_delta": 1})
	_expect(level_up.begins_with("레벨 2 → 3") and "컨택 +1" in level_up, "level-up line: " + level_up)
	var top := Report.coach_line({"level": 10, "level_before": 9, "max_level": 10, "xp": 30, "remaining": 0})
	_expect(top.begins_with("최고 레벨 10"), "max level line: " + top)
	var rest := Report.coach_line({"action": "rest", "xp": 0, "condition": 95, "condition_before": 80, "gains": "",
		"skill_delta": 0})
	_expect(rest.begins_with("컨디션 80 → 95"), "rest line: " + rest)
	var tired := Report.coach_line({"action": "contact", "xp": 28, "condition": 32, "condition_before": 40,
		"gains": "컨택 +2", "skill_delta": 2})
	_expect(tired.begins_with("컨디션이 32까지"), "low condition line comes first: " + tired)
	var near := Report.coach_line({"level": 2, "level_before": 2, "xp": 30, "remaining": 15, "skill_delta": 0})
	_expect(near == "경험치 +30. 다음 레벨까지 15 XP 남았다.", "near level line: " + near)
	var rival := Report.coach_line({"xp": 30, "level": 2, "level_before": 2, "remaining": 90, "rival": "팬텀 러너",
		"mine": 64, "theirs": 73})
	_expect("팬텀 러너 선수와 평균 9 차이" in rival, "rival line uses the real gap: " + rival)
	for line in [level_up, top, rest, tired, near, rival]:
		_expect(not "{" in line and not "}" in line, "placeholder left in: " + line)


func _training_log_codec() -> void:
	var entry := {"card": "card-a", "level_before": 1, "level": 2, "experience": 60, "xp": 30, "at": 1700000000}
	_expect(Codec.valid_training({}), "a save without a training log is refused")
	_expect(Codec.valid_training({"log": [entry]}), "a valid training log is refused")
	var many := []
	for index in Codec.TRAINING_LOG_LIMIT + 1:
		many.append(entry)
	_expect(not Codec.valid_training({"log": many}), "an oversized training log is accepted")
	for broken in [{"level": 0}, {"xp": 90}, {"card": ""}, {"level_before": 3}, {"at": -1}, {"extra": 1}]:
		var row := entry.duplicate()
		row.merge(broken, true)
		_expect(not Codec.valid_training({"log": [row]}), "malformed training entry accepted: %s" % broken)
	_expect(not Codec.valid_training({"log": "none"}) and not Codec.valid_training([]), "malformed training data")


# --- Club growth -------------------------------------------------------------------------------------------------------

func _club_growth() -> void:
	var store = _main._store
	_main.get_node("%Lobby").get_node("%PlayerGrowth").pressed.emit()
	await _settle()
	var screen := _child("growth_screen.gd")
	_expect(screen != null, "growth screen did not open")
	if screen == null:
		return
	var id: String = screen.first_card_id()
	screen.select_card(id)
	await _settle()
	for session in 3:
		var card = store.club.find_card(id)
		var player: Dictionary = _main._catalog.find_player(card.player_id)
		var before := {"level": card.level, "experience": card.experience,
			"skills": store.growth.effective_skills(player, card.level, id, store.club.club_id)}
		var gold: int = store.gold()
		var log_size: int = store.training_log(id).size()
		screen._train()
		# Repeating the input in the same frame must not charge or award a second session.
		screen._train()
		await _settle()
		var result: Control = screen.get_node_or_null("GrowthResult")
		_expect(result != null, "session %d: no separate growth result screen" % session)
		_expect(not screen.get_node("%Status").text.is_empty(), "session %d: dock lost its saved line" % session)
		if result == null:
			return
		var data: Dictionary = result.report
		var award: Dictionary = store.last_training
		var after: Dictionary = store.growth.effective_skills(player, card.level, id, store.club.club_id)
		_expect(store.gold() == gold - store.economy.training_cost, "session %d: gold charged %d" % [session, gold - store.gold()])
		_expect(int(data["xp"]["gain"]) == int(award["xp"]) and int(award["xp"]) == store.facility_training_xp(id),
			"session %d: XP gain differs from the saved award" % session)
		_expect(int(data["xp"]["level_before"]) == before["level"] and int(data["xp"]["level"]) == card.level,
			"session %d: level change differs" % session)
		var skills_ok := true
		for row in data["skills"]:
			var key := ""
			for skill in after:
				if Report.Kit.skill_name(skill) == row[0]:
					key = skill
			skills_ok = skills_ok and not key.is_empty() and int(row[1]) == int(before["skills"][key]) \
				and int(row[2]) == int(after[key])
		_expect(skills_ok and data["skills"].size() == 3, "session %d: ability rows differ from the formula" % session)
		var sessions: Array = store.training_log(id)
		_expect(sessions.size() == log_size + 1, "session %d: training log grew by %d" % [session, sessions.size() - log_size])
		var last: Dictionary = sessions.back()
		_expect(int(last["experience"]) == card.experience and int(last["xp"]) == int(award["xp"])
			and int(last["level"]) == card.level and int(last["level_before"]) == before["level"],
			"session %d: log entry differs from the saved card" % session)
		var values: Array = data["graph"]["series"][0]["values"]
		_expect(values.size() == mini(sessions.size(), screen.GRAPH_SESSIONS) + 1 and int(values.back()) == card.experience,
			"session %d: graph points %s" % [session, values])
		_expect(data.has("rival") and not str(result.coach_line(data["facts"])).is_empty(),
			"session %d: rival or coach line missing" % session)
		result.finish()
		await process_frame
		_expect(result.find_child("Level", true, false).text == "Lv %d" % card.level
			and result.find_child("Gain", true, false).text == "+%d XP" % int(award["xp"]),
			"session %d: count-up did not end on the saved values" % session)
		result.find_child("Confirm", true, false).pressed.emit()
		await _settle()
		_expect(not is_instance_valid(result) or not result.is_inside_tree(), "session %d: result did not close" % session)
	var reopened := ProfileStore.new(_main._catalog, _main.save_directory)
	_expect(reopened.open_profile() and reopened.training_log(id).size() == store.training_log(id).size(),
		"training log not kept after reload")
	screen.get_node("%Back").pressed.emit()
	await _settle()


## A broken training log makes the primary save invalid; the store falls back to the last valid backup.
func _profile_recovery() -> void:
	var catalog = _main._catalog
	var store := ProfileStore.new(catalog, _main.save_directory)
	_expect(store.open_profile(), "profile did not reopen")
	var path: String = store._path(false)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_expect(data["extensions"]["training"]["log"].size() >= 3, "saved log missing in the file")
	var legacy := data.duplicate(true)
	legacy["extensions"]["training"] = {}
	_expect(Codec.valid_profile(legacy), "a save without the log (earlier builds) is refused")
	data["extensions"]["training"]["log"][0]["xp"] = -5
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var recovered := ProfileStore.new(catalog, _main.save_directory)
	_expect(recovered.open_profile() and recovered.status == "Recovered from the last valid backup.",
		"broken log not recovered: " + recovered.status)


# --- Layout -------------------------------------------------------------------------------------------------------

func _layouts() -> void:
	for window in WINDOWS:
		root.size = WINDOWS[window]
		await _settle()
		# Growth result over the growth screen.
		_main.get_node("%Lobby").get_node("%PlayerGrowth").pressed.emit()
		await _settle()
		var growth := _child("growth_screen.gd")
		var id: String = growth.first_card_id()
		var report: Control = Report.open(growth, growth.result_report(id, growth._detail.snapshot(id), _main._store.last_training))
		await _settle()
		report.finish()
		_fits("growth result", report, window)
		var area := report.find_child("Scroll", true, false) as ScrollContainer
		area.scroll_vertical = int(area.get_v_scroll_bar().max_value)
		await _settle()
		_expect(area.get_v_scroll_bar().max_value <= area.size.y + 1.0 or area.scroll_vertical > 0,
			"growth result does not scroll at " + window)
		_expect(report.find_child("Coach", true, false).is_visible_in_tree(), "coach panel missing at " + window)
		_fits("growth result end", report, window)
		report.close()
		await _settle()
		growth.get_node("%Back").pressed.emit()
		await _settle()
		# Settings, then save data from it.
		_main._toggle_settings()
		await _settle()
		_fits("settings", _main.get_node("%SettingsView"), window)
		_main.get_node("%SaveData").pressed.emit()
		await _settle()
		var save := _child("save_screen.gd")
		_expect(save != null, "save data did not open at " + window)
		if save != null:
			_fits("save data", save, window)
			save.get_node("%Back").pressed.emit()
			await _settle()
		_main.get_node("%SettingsBack").pressed.emit()
		await _settle()
		_expect(_main.get_node("%Lobby").is_visible_in_tree(), "lobby not back after settings at " + window)
		# Batting practice setup and play.
		_main.get_node("%Lobby").get_node("%BattingPractice").pressed.emit()
		await _settle()
		var practice := _child("batting_screen.gd")
		_expect(practice != null, "batting practice did not open at " + window)
		if practice == null:
			continue
		_fits("practice setup", practice, window)
		practice.get_node("%Start").pressed.emit()
		await _settle()
		_expect(practice.get_node("%Play").is_visible_in_tree(), "practice did not start at " + window)
		_fits("practice play", practice, window)
		practice.get_node("%Back").pressed.emit()
		await _settle()
		_expect(_main.get_node("%Lobby").is_visible_in_tree(), "lobby not back after practice at " + window)


## Everything visible lies inside the window, nothing needs sideways scrolling and live buttons are touch sized.
func _fits(id: String, screen: Control, window: String) -> void:
	var view := root.get_visible_rect()
	for node in screen.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree() or _clipped(control):
			continue
		var rect := control.get_global_rect()
		if rect.size.x < 1.0 or rect.size.y < 1.0:
			continue
		_expect(view.grow(1.0).encloses(rect), "%s: %s lies outside %s %s" % [id, control.name, window, rect])
		if control is ScrollContainer:
			_expect((control as ScrollContainer).get_h_scroll_bar().max_value <= control.size.x + 1.0,
				"%s: %s scrolls sideways at %s" % [id, control.name, window])
		if control is BaseButton and not (control as BaseButton).disabled and control.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			_expect(rect.size.y >= 56.0, "%s: button %s is %.0f px tall at %s" % [id, control.name, rect.size.y, window])


func _clipped(control: Control) -> bool:
	var parent := control.get_parent()
	while parent != null and parent is Control:
		if parent is ScrollContainer or (parent as Control).clip_contents:
			if not (parent as Control).get_global_rect().grow(1.0).encloses(control.get_global_rect()):
				return true
		parent = parent.get_parent()
	return false


# --- Career ----------------------------------------------------------------------------------------------------------

func _career_amateur() -> void:
	var folder := _folder("test-ui009-career-")
	var store := CareerStore.new(folder)
	store.open()
	_expect(store.opening_step(true) and store.register_athlete(PLAYER), "career did not start")
	var career: Control = CareerScreen.instantiate()
	career.save_directory = folder
	root.add_child(career)
	await _settle()
	var skill_before := int(career._store.state()["skills"]["power"])
	var tile := career.find_child("Training_power", true, false) as Button
	_expect(tile != null and "%d →" % skill_before in _texts(tile), "training tile does not show the saved value")
	career._train_amateur("power")
	await _settle()
	var result: Control = career.get_node_or_null("GrowthResult")
	_expect(result != null, "amateur training has no result screen")
	if result != null:
		var state: Dictionary = career._store.state()
		var receipt: Dictionary = state["training"]
		var data: Dictionary = result.report
		var power: Array = data["skills"].filter(func(row: Array) -> bool: return row[0] == Setup.SKILLS["power"])[0]
		_expect(int(power[0 + 1]) == skill_before and int(power[2]) == int(state["skills"]["power"])
			and int(power[2]) - int(power[1]) == int(receipt["skill_delta"]), "amateur ability row differs from the receipt")
		_expect(data["condition"]["before"] == receipt["condition_before"] and data["condition"]["after"] == state["condition"],
			"amateur condition differs")
		_expect(int(data["xp"]["total"]) == int(state["xp"]) and int(data["xp"]["gain"]) == int(receipt["xp"]),
			"amateur XP differs")
		_expect(data["graph"]["labels"] == ["D0"] and data["graph"]["series"][0]["values"] == [int(receipt["xp"])],
			"amateur graph is not the saved training days")
		result.close()
		await _settle()
	_expect(career.find_child("TrainingReport", true, false) != null, "training result page has no reopen button")
	_expect(career.open_training_report(), "result could not be reopened from the saved receipt")
	career.queue_free()
	await _settle()


func _career_pro() -> void:
	var folder := _folder("test-ui009-pro-")
	var file := FileAccess.open(folder.path_join(CareerStore.FILE), FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(PRO_V4))
	file.close()
	var store := CareerStore.new(folder)
	store.open()
	_expect(not store.blocked and not store.state()["pro"].has("log"), "earlier pro save (no log) did not load")
	_expect(store.pro_plan("balance"), "pro plan not saved")
	var career: Control = CareerScreen.instantiate()
	career.save_directory = folder
	root.add_child(career)
	await _settle()
	var day := int(career._store.state()["pro"]["day"])
	career._pro_train("contact", day)
	_expect(not career._store.pro_train("contact", day), "the same pro training day cannot be rewarded twice")
	await _settle()
	var pro: Dictionary = career._store.state()["pro"]
	_expect(pro["log"].size() == 1 and int(pro["log"][0]["mean"]) == Pro.skill_mean(pro["skills"])
		and int(pro["log"][0]["condition"]) == int(pro["condition"]) and int(pro["log"][0]["day"]) == day,
		"pro log entry differs from the saved state")
	var result: Control = career.get_node_or_null("GrowthResult")
	_expect(result != null, "pro training has no result screen")
	if result != null:
		var data: Dictionary = result.report
		var contender := Setup.league_slot_contender(career._store.state())
		_expect(data["rival"].get("name") == tr(str(contender["name"])) and int(data["rival"]["rows"][0][2]) == int(contender["level"])
			and int(data["rival"]["rows"][0][1]) == Pro.skill_mean(pro["skills"]), "pro rival differs from the league slot")
		_expect(data["condition"]["after"] == pro["condition"] and int(data["xp"]["total"]) == int(pro["training_xp"]),
			"pro condition or XP differs")
		result.close()
		await _settle()
	career.queue_free()
	await _settle()
	var reopened := CareerStore.new(folder)
	reopened.open()
	_expect(not reopened.blocked and reopened.state()["pro"]["log"].size() == 1, "pro log not kept after reload")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(CareerStore.FILE)))
	saved["pro"]["log"][0]["mean"] = 500
	file = FileAccess.open(folder.path_join(CareerStore.FILE), FileAccess.WRITE)
	file.store_string(JSON.stringify(saved))
	file.close()
	var recovered := CareerStore.new(folder)
	recovered.open()
	var kept: Array = recovered.state().get("pro", {}).get("log", [])
	_expect(not recovered.blocked and recovered.status == "이전 정상 체크포인트를 불러왔습니다."
		and kept.all(func(entry: Dictionary) -> bool: return int(entry["mean"]) <= 100),
		"broken pro log not recovered: " + recovered.status)


# --- Helpers -------------------------------------------------------------------------------------------------------

func _seed() -> void:
	var store = _main._store
	var catalog = _main._catalog
	var owned: PackedStringArray = store.club.card_ids()
	for index in 2:
		var player_id: String = store.club.find_card(owned[index]).player_id
		store.club.register_card(Card.new("ui009-seed-%02d" % index, player_id), catalog.find_player(player_id))


func _child(script_name: String) -> Control:
	for child in _main.get_children():
		var script: Script = child.get_script()
		if child is Control and child.visible and script != null and script.resource_path.ends_with(script_name):
			return child
	return null


func _texts(node: Node) -> String:
	var parts := PackedStringArray()
	for label in node.find_children("*", "Label", true, false):
		parts.append((label as Label).text)
	return " ".join(parts)


func _folder(prefix: String) -> String:
	var folder := "user://" + prefix + Crypto.new().generate_random_bytes(8).hex_encode()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	_folders.append(folder)
	return folder


func _clean(folder: String) -> void:
	var absolute := ProjectSettings.globalize_path(folder)
	if DirAccess.dir_exists_absolute(absolute):
		for name in DirAccess.get_files_at(absolute):
			DirAccess.remove_absolute(absolute.path_join(name))
		DirAccess.remove_absolute(absolute)


func _settle() -> void:
	for frame in 6:
		await process_frame


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		if _failures <= 60:
			printerr("FAIL " + message)
