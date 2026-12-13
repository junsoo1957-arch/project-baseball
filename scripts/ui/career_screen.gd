extends Control

signal back_requested

const Store = preload("res://scripts/infrastructure/career_store.gd")
const Tournament = preload("res://scripts/domain/career_tournament.gd")
const Growth = preload("res://scripts/domain/career_growth.gd")
const Setup = preload("res://scripts/services/career_setup.gd")
const Opening = preload("res://scripts/ui/career_opening.gd")
const Clubhouse = preload("res://scripts/ui/clubhouse_theme.gd")
const MatchScreen = preload("res://scenes/match/play_match_screen.tscn")
const Rig = preload("res://scripts/ui/characters/ball_player_rig.gd")
const STADIUM = preload("res://assets/stadiums/outdoor_sunset.webp")
const PORTRAIT = preload("res://assets/characters/fx/encore/cut_in_portrait.jpg")
const GOLD := Color("#ffcf73")

var save_directory := Store.DEFAULT_DIRECTORY
var _store: Store
var _shell: MarginContainer
var _body: VBoxContainer
var _status: Label
var _match_screen: Control
var _pending_result: Dictionary = {}


func _ready() -> void:
	_store = Store.new(save_directory)
	_store.open()
	_render()


func _render() -> void:
	if is_instance_valid(_shell):
		remove_child(_shell)
		_shell.queue_free()
	_shell = MarginContainer.new()
	_shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]:
		_shell.add_theme_constant_override("margin_" + edge, 20)
	add_child(_shell)
	var panel := PanelContainer.new()
	Clubhouse.panel(panel)
	_shell.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 13)
	panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var back := _button(header, "‹  감독 모드", back_requested.emit, "LeaveCareer")
	back.custom_minimum_size.x = 176
	var title := _label(header, "선수 커리어", 31, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	_body = VBoxContainer.new()
	_body.name = "CareerContent"
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 13)
	scroll.add_child(_body)
	_status = _label(column, _store.status, 21, Color("#ffc898"))
	_status.visible = not _store.status.is_empty()
	if _store.blocked:
		_label(_body, "커리어 저장본 확인", 44, GOLD)
		return
	var profile := _store.state()
	var pending := _store.pending_dialogue()
	if not pending.is_empty() and pending != "closing":
		_dialogue(pending)
		return
	match profile["stage"]:
		"opening": _opening(int(profile["opening_page"]))
		"creation": _creation()
		"training": _training(profile)
		"training_result": _training_result(profile)
		"match_ready": _match_ready(profile)
		"complete": _completed(profile)
		"draft_wait": _draft_wait(profile)


func _dialogue(scene: String) -> void:
	var spec: Dictionary = Tournament.settings()["scenes"][scene]
	_label(_body, spec["episode"], 36, GOLD)
	_label(_body, spec["setting"], 22)
	if scene == "encore":
		_picture(_body, PORTRAIT, 350)
	elif scene != "closing":
		_picture(_body, STADIUM, 220)
	var panel := _card()
	_label(panel, spec["speaker"], 29, GOLD)
	_label(panel, spec["line"], 25)
	var choices: Dictionary = spec["choices"]
	for id in choices:
		_button(_body, choices[id][0], func(): _changed(_store.choose_dialogue(scene, id)), "Story_" + id, "Primary")
	_label(_body, "검수용 대사", 19)


func _scene_response(scene: String, profile: Dictionary) -> void:
	var choices: Dictionary = profile["tournament"]["choices"]
	if not choices.has(scene):
		return
	var spec: Dictionary = Tournament.settings()["scenes"][scene]
	var panel := _card()
	_label(panel, spec["speaker"], 25, GOLD)
	_label(panel, spec["choices"][choices[scene]][1], 24)


func _opening(page: int) -> void:
	_label(_body, "EP.00  꿈의 시작", 43, GOLD)
	_label(_body, "과거 챔피언십 결승전 · D-1", 23)
	var replay: Opening
	match page:
		0, 1:
			var score := _label(_body, "원정 4  :  2 홈   ·   9회 말   ·   2아웃 만루", 24, GOLD)
			replay = Opening.new()
			replay.playing = page == 1
			_body.add_child(replay)
			var copy := _label(_body, "문시아가 타석에 들어섭니다." if page == 0 else "투수가 공을 던집니다.", 27)
			replay.homer_shown.connect(func():
				score.text = "원정 4  :  6 홈   ·   끝내기 만루홈런"
				copy.text = "문시아의 한 번의 스윙으로 네 명이 홈을 밟았습니다.")
		2:
			_picture(_body, PORTRAIT, 350)
			_label(_body, "작은 방의 텔레비전에서 본 장면. 언젠가 저 무대에 서고 싶다는 꿈이 생겼습니다.", 27)
		3:
			_picture(_body, STADIUM, 330)
			_label(_body, "등록과 훈련에 쓸 하루가 남았습니다. 다음 날 아침, 아마추어 야구장으로 향합니다.", 27)
	var next := _button(_body, "나의 선수 만들기" if page == 3 else "계속 보기", func(): _changed(_store.opening_step()),
		"OpeningNext", "Primary")
	if page == 1:
		next.disabled = true
		replay.homer_shown.connect(func(): next.disabled = false)
	_button(_body, "오프닝 건너뛰기", func(): _changed(_store.opening_step(true)), "OpeningSkip")


func _creation() -> void:
	_label(_body, "EP.01  나의 이름", 43, GOLD)
	_label(_body, "D0 · 선수 등록", 23)
	var preview := PanelContainer.new()
	Clubhouse.panel(preview)
	_body.add_child(preview)
	var stage := Control.new()
	stage.clip_contents = true
	stage.custom_minimum_size.y = 215
	preview.add_child(stage)
	var figure := Rig.new()
	stage.add_child(figure)
	figure.setup("pitcher", "", Setup.colors("navy"), "close")
	var arrange := func(): figure.place(Vector2(stage.size.x * .5, stage.size.y - 8), stage.size.y * .90)
	stage.resized.connect(arrange)
	arrange.call()
	var name_field := LineEdit.new()
	name_field.name = "AthleteName"
	name_field.placeholder_text = "한글 또는 영문 2~12자"
	name_field.max_length = 12
	name_field.custom_minimum_size.y = 63
	_label(_body, "선수 이름", 23)
	_body.add_child(name_field)
	var number := SpinBox.new()
	number.name = "AthleteNumber"
	number.max_value = 99
	number.value = 17
	number.custom_minimum_size.y = 62
	_label(_body, "희망 등번호", 23)
	_body.add_child(number)
	var position := _choice("포지션", Setup.POSITIONS, Setup.POSITIONS.keys(), "AthletePosition")
	var hands := _choice("투타 방향", {"R": "우투 · 우타"}, ["R"], "AthleteHands")
	var appearance := _choice("유니폼 색상", Setup.APPEARANCES, Setup.APPEARANCES.keys(), "AthleteAppearance")
	appearance.item_selected.connect(func(index: int): figure.set_kit(Setup.colors(_value(appearance, index))))
	var talent := _choice("성장 방향", Setup.TALENTS, Setup.talents(_selected(position)), "AthleteTalent")
	position.item_selected.connect(func(index: int): _options(talent, Setup.TALENTS, Setup.talents(_value(position, index))))
	var background := _choice("선수 배경", Setup.BACKGROUNDS, Setup.BACKGROUNDS.keys(), "AthleteBackground")
	var goal := _choice("나의 목표", Setup.GOALS, Setup.GOALS.keys(), "AthleteGoal")
	_label(_body, "검수용 옵션입니다. 성장 방향·배경·목표·외형은 능력에 보정을 주지 않습니다.", 20)
	_button(_body, "선수 등록 확정", func():
		number.apply()
		_changed(_store.register_athlete({"name": name_field.text, "number": int(number.value),
			"position": _selected(position), "throws": _selected(hands), "bats": _selected(hands),
			"appearance": _selected(appearance), "talent": _selected(talent), "background": _selected(background),
			"goal": _selected(goal)})), "RegisterAthlete", "Primary")


func _training(profile: Dictionary) -> void:
	var day := int(profile["tournament"]["day"])
	var titles := {0: "EP.02 · 마지막 여름", 2: "EP.03 · 다음 기회를 준비하며",
		4: "EP.05 · 프로의 무대", 5: "EP.05 · 마지막 경기 준비"}
	_label(_body, titles[day], 37, GOLD)
	_summary(profile, "D%d · 훈련 또는 휴식" % day)
	if day == 4:
		_scene_response("encore", profile)
	_label(_body, "오늘의 훈련이나 휴식을 한 가지 선택하세요.", 24)
	for skill in profile["skills"]:
		_training_button(skill, Setup.SKILLS[skill] + " 집중 훈련", "focused_training")
	_training_button("balanced_training", "균형 훈련", "balanced_training")
	_training_button("rest", "휴식", "rest")
	_label(_body, "표시된 성장 수치는 검수용입니다.", 20)


func _training_button(action: String, text: String, rule: String) -> void:
	var values: Dictionary = Setup.review_config()[rule]
	var amount := "   ·   XP +%d   /   컨디션 %+d" % [values["xp"], values["condition_delta"]]
	_button(_body, text + amount, func(): _changed(_store.train(action)), "Training_" + action,
		"Neutral" if action == "rest" else "Primary")


func _training_result(profile: Dictionary) -> void:
	var day := int(profile["tournament"]["day"])
	_label(_body, "훈련 · 휴식 기록", 42, GOLD)
	_summary(profile, "D%d · 준비 완료" % day)
	var receipt: Dictionary = profile["training"]
	_label(_body, "컨디션  %d → %d   ·   획득 XP +%d" % [
		receipt["condition_before"], receipt["condition_after"], receipt["xp"]], 25)
	if receipt["skill_delta"] > 0:
		_label(_body, "%s +%d" % [Setup.SKILLS[receipt["action"]], receipt["skill_delta"]], 29, GOLD)
	var label := "D5 준비로 이동" if day == 4 else "D%d 경기 준비" % Tournament.TRAINING_NEXT[day]
	_button(_body, label, func(): _changed(_store.prepare_match()), "PrepareMatch", "Primary")


func _match_ready(profile: Dictionary) -> void:
	var day := int(profile["tournament"]["day"])
	_label(_body, "%d번째 아마추어 경기" % (Tournament.MATCH_DAYS.find(day) + 1), 42, GOLD)
	_summary(profile, "D%d · 경기 대기" % day)
	if day == 1:
		_scene_response("joker", profile)
	elif day == 3:
		_scene_response("phantom", profile)
	else:
		_label(_body, "감독 · " + Tournament.settings()["match_dialogue"]["last_intro"], 24)
	_picture(_body, STADIUM, 220)
	if profile["athlete"]["position"] == "SP":
		_label(_body, "선발 자동 등판 · 경기 후 투구 기록을 확인합니다.", 23)
	else:
		_button(_body, "내 타석 직접 타격", _launch_match.bind(true), "LaunchCareerDirect", "Primary")
	_button(_body, "전체 자동 진행", _launch_match, "LaunchCareerMatch", "Primary")
	_label(_body, "경기 도중 나가면 이번 경기 시작 전부터 이어집니다.", 20)


func _launch_match(direct := false) -> void:
	if is_instance_valid(_match_screen):
		return
	if not _pending_result.is_empty():
		_retry_result()
		return
	var profile := _store.state()
	var fixture_key := _store.fixture_key()
	if fixture_key.is_empty() or (direct and profile["athlete"]["position"] == "SP"):
		return
	var fixture := Setup.fixture(profile)
	if fixture.is_empty():
		_message("선발 명단을 준비하지 못했습니다.")
		return
	var card_id: String = fixture["card_id"]
	_match_screen = MatchScreen.instantiate()
	add_child(_match_screen)
	_match_screen.setup(fixture["home"], fixture["away"], fixture["catalog"])
	_match_screen.career_fixture(_store.fixture_seed(), Setup.colors(profile["athlete"]["appearance"]),
		card_id if direct else "")
	_match_screen.match_completed.connect(_match_completed.bind(card_id, fixture_key))
	_match_screen.back_requested.connect(func():
		_match_screen = null
		_render()
		if not _pending_result.is_empty():
			_button(_body, "경기 결과 저장 다시 시도", _retry_result, "RetryCareerResult", "Primary"))
	_shell.hide()
	_match_screen.launch_mode("manual" if direct else "auto")


func _match_completed(result: Dictionary, _participants: PackedStringArray, card_id: String, fixture_key: String) -> void:
	var record: Dictionary = _match_screen.home_record(card_id)
	var summary := {}
	for key in Store.RECORD_KEYS:
		summary[key] = int(record.get(key, 0))
	_pending_result = result.merged({"record": summary, "fixture": fixture_key})
	if _store.complete_match(_pending_result):
		_pending_result.clear()
		_match_screen.show_save_status("커리어 저장 · 경기 XP +%d" % _store.state()["result"]["award"]["xp"])
	else:
		_match_screen.show_save_status(_store.status)


func _retry_result() -> void:
	if _store.complete_match(_pending_result):
		_pending_result.clear()
		_render()
	else:
		_message(_store.status)


func _completed(profile: Dictionary) -> void:
	var progress: Dictionary = profile["progress"]
	var games := int(progress["games"])
	var schedule: Dictionary = profile["tournament"]
	var day := int(schedule["day"])
	_label(_body, {1: "EP.03 · 첫 평가", 3: "EP.04 · 서로의 기록", 6: "EP.06 · 마지막 기회"}[day], 39, GOLD)
	_summary(profile, "D%d · %d경기 완료" % [day, games])
	var result: Dictionary = profile["result"]
	var label := {"WIN": "승리", "LOSS": "패배", "DRAW": "무승부"}
	var latest := _card()
	_label(latest, "최근 경기 · 홈 %d : %d 원정 · %s" % [
		result["runs_for"], result["runs_against"], label[result["result"]]], 27, GOLD)
	_record(latest, profile["athlete"]["position"], result["record"], not result["legacy"])
	if result.has("award"):
		var award: Dictionary = result["award"]
		var growth := "경기 XP +%d" % award["xp"]
		if award["skill_delta"] > 0:
			growth += "   ·   %s +%d" % [Setup.SKILLS[award["skill"]], award["skill_delta"]]
		_label(latest, growth, 22)
	var total := _card()
	_label(total, "누적 경기 기록", 28, GOLD)
	var totals: Dictionary = progress["totals"].duplicate()
	totals["average_hits"] = progress["covered_hits"]
	_record(total, profile["athlete"]["position"], totals, progress["covered_games"] > 0)
	if progress["covered_games"] < games:
		var fields := "피안타·피홈런" if profile["athlete"]["position"] == "SP" else "타율·타수·볼넷"
		var coverage := "%s 상세 기록이 아직 없습니다." % fields if progress["covered_games"] == 0 else (
			"%s은 상세 기록이 있는 %d경기 기준입니다." % [fields, progress["covered_games"]])
		_label(total, coverage, 19)
	var training := _card()
	var receipt: Dictionary = profile["training"]
	var action: String = receipt["action"]
	var action_label: String = "휴식" if action == "rest" else (
		"균형 훈련" if action == "balanced_training" else Setup.SKILLS[action] + " 집중 훈련")
	_label(training, "최근 훈련 · " + action_label, 27, GOLD)
	var change := "XP +%d   ·   컨디션 %d → %d" % [
		receipt["xp"], receipt["condition_before"], receipt["condition_after"]]
	if receipt["skill_delta"] > 0:
		change += "   ·   능력 +%d" % receipt["skill_delta"]
	_label(training, change, 22)
	if day == 6:
		_evaluation(profile)
		if _store.pending_dialogue() == "closing":
			_dialogue("closing")
		else:
			_scene_response("closing", profile)
			_button(_body, "드래프트 대기 화면", func(): _changed(_store.enter_draft_wait()), "EnterDraftWait", "Primary")
	else:
		_postgame_dialogue(profile, day)
		_button(_body, "다음 훈련 또는 휴식", func(): _changed(_store.next_training()), "NextCareerTraining", "Primary")


func _postgame_dialogue(profile: Dictionary, day: int) -> void:
	var schedule: Dictionary = profile["tournament"]
	var result: Dictionary = schedule["matches"][str(day)]
	var tag: String = Tournament.assess({"game": result}, profile["athlete"]["position"] == "SP", false)["tag"]
	var review: Dictionary = Tournament.settings()["match_dialogue"]
	var panel := _card()
	if day == 1 and schedule["choices"].has("joker") and not result.get("imported", false):
		_label(panel, "카일 베넷 · 대회 공용 평가표", 25, GOLD)
		_label(panel, review["first_review"][tag], 24)
	else:
		_label(panel, "감독 · 경기 기록 검토", 25, GOLD)
		_label(panel, review["coach_review"][tag], 24)
	_label(panel, "감독 · " + review["team_review"][result["result"]], 22)
	if day == 3:
		_label(panel, "차도현 · " + review["phantom_neutral"], 23)
		_label(panel, "라이벌 성적 비교 대기", 19)


func _evaluation(profile: Dictionary) -> void:
	var schedule: Dictionary = profile["tournament"]
	var report: Dictionary = schedule["evaluation"]
	var lines := {"strong": "강점 확인", "competitive": "경쟁력 확인", "uncertain": "추가 검토",
		"insufficient": "표본 부족", "no_appearance": "출전 기록 없음"}
	var panel := _card()
	_label(panel, "최종 평가 · " + lines[report["tag"]], 29, GOLD)
	_label(panel, Tournament.settings()["match_dialogue"]["evaluation"][report["tag"]], 24)
	var pitching: bool = profile["athlete"]["position"] == "SP"
	var detail := "상대 타자 %d · 탈삼진 %d" % [report["denominator"], report["success"]] if pitching else (
		"평가 가능 타수 %d · 안타 %d" % [report["denominator"], report["success"]])
	_label(panel, "경기 기록 %d건   ·   %s" % [report["recorded_games"], detail], 21)
	_label(panel, "검수용 평가 · 예상 지명 순위 미산정", 19)
	var matches: Dictionary = schedule["matches"]
	var aggregate := Growth.new_progress()
	for day in Tournament.MATCH_DAYS:
		var game: Dictionary = matches[str(day)]
		var label := "이전 경기 인계" if game.get("imported", false) else "D%d" % day
		_label(panel, "%s   ·   홈 %d : %d 원정" % [label, game["runs_for"], game["runs_against"]], 21)
		Growth.append_record(aggregate, game["record"], game["legacy"])
	_label(panel, "대회 합산 개인 기록", 23, GOLD)
	var totals: Dictionary = aggregate["totals"]
	totals["average_hits"] = aggregate["covered_hits"]
	_record(panel, profile["athlete"]["position"], totals, aggregate["covered_games"] > 0)
	if aggregate["covered_games"] < aggregate["games"]:
		_label(panel, "일부 상세 지표는 %d경기 기록 기준입니다." % aggregate["covered_games"], 19)


func _draft_wait(profile: Dictionary) -> void:
	_label(_body, "D7 · 드래프트 대기", 42, GOLD)
	_label(_body, "아마추어 마지막 평가를 저장했습니다. 아직 지명 결과는 없습니다.", 24)
	_summary(profile, "아마추어 대회 종료")
	_evaluation(profile)
	var log := _card()
	_label(log, "스토리 진행 기록", 28, GOLD)
	var choices: Dictionary = profile["tournament"]["choices"]
	var scenes: Dictionary = Tournament.settings()["scenes"]
	for scene in Tournament.SCENES:
		if choices.has(scene):
			_label(log, "%s · %s" % [scenes[scene]["speaker"], scenes[scene]["choices"][choices[scene]][0]], 21)



func _record(parent: Control, position: String, box: Dictionary, full: bool) -> void:
	if position == "SP":
		_label(parent, "%s이닝   ·   상대 타자 %d   ·   탈삼진 %d   ·   실점 %d" %
			[Growth.innings(int(box["outs_recorded"])), box["batters_faced"], box["strikeouts"], box["runs_allowed"]], 23)
		if full:
			_label(parent, "피안타 %d   ·   피홈런 %d" % [box["hits_allowed"], box["home_runs_allowed"]], 22)
		return
	var avg := Growth.average(int(box.get("average_hits", box["hits"])), int(box.get("at_bats", 0))) if full else "—"
	_label(parent, "타율 %s   ·   타석 %d   ·   안타 %d" % [avg, box["plate_appearances"], box["hits"]], 23)
	var detail := "홈런 %d   ·   타점 %d" % [box["home_runs"], box["runs_batted_in"]]
	if full:
		detail += "   ·   타수 %d   ·   볼넷 %d" % [box["at_bats"], box["walks"]]
	_label(parent, detail, 22)


func _summary(profile: Dictionary, stage: String) -> void:
	var athlete: Dictionary = profile["athlete"]
	var identity := _card()
	_label(identity, stage, 21, Color("#a9ceff"))
	_label(identity, "#%02d   %s" % [athlete["number"], athlete["name"]], 35, GOLD)
	_label(identity, "%s  ·  우투 우타  ·  %s" % [Setup.POSITIONS[athlete["position"]],
		Setup.APPEARANCES[athlete["appearance"]]], 22)
	_label(identity, "컨디션 %d   ·   훈련 XP %d   ·   경기 XP %d" % [
		profile["condition"], profile["xp"], profile["progress"]["match_xp"]], 23)
	var skills := PackedStringArray()
	for skill in Setup.skill_keys(athlete["position"]):
		skills.append("%s %d" % [Setup.SKILLS[skill], profile["skills"][skill]])
	_label(identity, "   ·   ".join(skills), 24)


func _card() -> VBoxContainer:
	var panel := PanelContainer.new()
	Clubhouse.panel(panel)
	_body.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	panel.add_child(content)
	return content


func _changed(ok: bool) -> void:
	if ok:
		_render()
	else:
		_message(_store.status)


func _message(text: String) -> void:
	_status.text = text
	_status.visible = not text.is_empty()


func _label(parent: Control, text: String, size_value: int, color := Color("#eef4ff")) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size_value)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _picture(parent: Control, image: Texture2D, height: int) -> void:
	var picture := TextureRect.new()
	picture.texture = image
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.custom_minimum_size.y = height
	parent.add_child(picture)


func _button(parent: Control, caption: String, action: Callable, id: String, tone := "Neutral") -> Button:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.custom_minimum_size.y = 68
	button.add_theme_font_size_override("font_size", 23)
	Clubhouse.button(button, tone)
	parent.add_child(button)
	button.pressed.connect(action)
	return button


func _choice(caption: String, labels: Dictionary, keys: Array, id: String) -> OptionButton:
	_label(_body, caption, 23)
	var choice := OptionButton.new()
	choice.name = id
	choice.custom_minimum_size.y = 60
	_options(choice, labels, keys)
	_body.add_child(choice)
	return choice


func _options(choice: OptionButton, labels: Dictionary, keys: Array) -> void:
	choice.clear()
	for key in keys:
		choice.add_item(labels[key])
		choice.set_item_metadata(choice.item_count - 1, key)
	choice.select(0)


func _value(choice: OptionButton, index: int) -> String:
	return str(choice.get_item_metadata(index))


func _selected(choice: OptionButton) -> String:
	return _value(choice, choice.selected)
