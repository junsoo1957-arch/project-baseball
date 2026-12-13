extends Control

signal back_requested

const Store = preload("res://scripts/infrastructure/career_store.gd")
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
	match profile["stage"]:
		"opening": _opening(int(profile["opening_page"]))
		"creation": _creation()
		"training": _training(profile)
		"training_result": _training_result(profile, true)
		"match_ready": _match_ready(profile)
		"complete": _completed(profile)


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
	_label(_body, "EP.02  마지막 여름", 43, GOLD)
	_summary(profile, "D0 · 첫 훈련")
	_label(_body, "첫 경기를 앞두고 한 가지 훈련을 하거나 휴식하세요.", 25)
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


func _training_result(profile: Dictionary, with_next: bool) -> void:
	if with_next:
		_label(_body, "EP.02  준비 결과", 43, GOLD)
		_summary(profile, "D0 · 준비 완료")
	var receipt: Dictionary = profile["training"]
	_label(_body, "컨디션  %d → %d   ·   획득 XP +%d" % [
		receipt["condition_before"], receipt["condition_after"], receipt["xp"]], 25)
	if receipt["skill_delta"] > 0:
		_label(_body, "%s +%d" % [Setup.SKILLS[receipt["action"]], receipt["skill_delta"]], 29, GOLD)
	elif receipt["action"] == "rest":
		_label(_body, "휴식으로 컨디션이 회복됐습니다.", 25)
	else:
		_label(_body, "훈련 XP를 쌓았습니다.", 25)
	if with_next:
		_button(_body, "첫 경기 일정 확정", func(): _changed(_store.prepare_match()), "PrepareMatch", "Primary")


func _match_ready(profile: Dictionary) -> void:
	_label(_body, "첫 아마추어 경기", 43, GOLD)
	_summary(profile, "D1 · 경기 대기")
	_picture(_body, STADIUM, 315)
	_label(_body, "아마추어 홈팀  vs  아마추어 원정팀", 26)
	_label(_body, "선발로 출전합니다. 경기는 자동으로 진행되며 중단하면 경기 시작 전부터 이어집니다.", 24)
	_button(_body, "첫 경기 시작 · 자동 진행", _launch_match, "LaunchCareerMatch", "Primary")


func _launch_match() -> void:
	if is_instance_valid(_match_screen):
		return
	if not _pending_result.is_empty():
		_retry_result()
		return
	var profile := _store.state()
	var fixture := Setup.fixture(profile)
	if fixture.is_empty():
		_message("선발 명단을 준비하지 못했습니다.")
		return
	_match_screen = MatchScreen.instantiate()
	add_child(_match_screen)
	_match_screen.setup(fixture["home"], fixture["away"], fixture["catalog"])
	_match_screen.career_fixture(int(profile["seed"]), Setup.colors(profile["athlete"]["appearance"]))
	var card_id: String = fixture["card_id"]
	_match_screen.match_completed.connect(_match_completed.bind(card_id))
	_match_screen.back_requested.connect(func():
		_match_screen = null
		_render()
		if not _pending_result.is_empty():
			_button(_body, "경기 결과 저장 다시 시도", _retry_result, "RetryCareerResult", "Primary"))
	_shell.hide()
	_match_screen.launch_mode("auto")


func _match_completed(result: Dictionary, participants: PackedStringArray, card_id: String) -> void:
	if not card_id in participants:
		_match_screen.show_save_status("검수 경기에서 선수 출전 기록을 확인할 수 없습니다.")
		return
	var record: Dictionary = _match_screen.home_record(card_id)
	var summary := {}
	for key in Store.RECORD_KEYS:
		summary[key] = int(record.get(key, 0))
	_pending_result = result.merged({"record": summary})
	if _store.complete_match(_pending_result):
		_pending_result.clear()
		_match_screen.show_save_status("커리어 기록 저장 완료")
	else:
		_match_screen.show_save_status(_store.status)


func _retry_result() -> void:
	if _store.complete_match(_pending_result):
		_pending_result.clear()
		_render()
	else:
		_message(_store.status)


func _completed(profile: Dictionary) -> void:
	_label(_body, "첫 경기 기록", 43, GOLD)
	_summary(profile, "D1 · 저장 완료")
	var result: Dictionary = profile["result"]
	var label := {"WIN": "승리", "LOSS": "패배", "DRAW": "무승부"}
	_label(_body, "%s   ·   홈 %d : %d 원정" % [label[result["result"]], result["runs_for"], result["runs_against"]],
		35, GOLD)
	var box: Dictionary = result["record"]
	if profile["athlete"]["position"] == "SP":
		_label(_body, "상대 타자 %d   ·   아웃 %d   ·   탈삼진 %d   ·   실점 %d" %
			[box["batters_faced"], box["outs_recorded"], box["strikeouts"], box["runs_allowed"]], 27)
	else:
		_label(_body, "타석 %d   ·   안타 %d   ·   홈런 %d   ·   타점 %d" %
			[box["plate_appearances"], box["hits"], box["home_runs"], box["runs_batted_in"]], 27)
	_label(_body, "첫 경기까지 기록했습니다. 다시 들어오면 이 기록을 확인할 수 있습니다.", 23)


func _summary(profile: Dictionary, stage: String) -> void:
	var athlete: Dictionary = profile["athlete"]
	_label(_body, stage, 22)
	_label(_body, "#%02d   %s   ·   %s" % [athlete["number"], athlete["name"], Setup.POSITIONS[athlete["position"]]],
		34, GOLD)
	_label(_body, "컨디션 %d   ·   훈련 XP %d" % [profile["condition"], profile["xp"]], 24)
	var skills := PackedStringArray()
	for skill in profile["skills"]:
		skills.append("%s %d" % [Setup.SKILLS[skill], profile["skills"][skill]])
	_label(_body, "   ·   ".join(skills), 24)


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
