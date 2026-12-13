extends Control

signal back_requested

const Store = preload("res://scripts/infrastructure/career_store.gd")
const Draft = preload("res://scripts/domain/career_draft.gd")
const LeagueArt = preload("res://scripts/ui/league_art.gd")
const Season = preload("res://scripts/domain/career_season.gd")
const CareerCatalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Pro = preload("res://scripts/domain/career_pro.gd")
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
var _pro_story := ""
var _view_season := 0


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
		"draft_result": _draft_offer(profile)
		"draft_retry": _draft_retry(profile)
		"tryout_ready": _tryout_ready(profile)
		"contract_signed", "pro_welcome": _pro_entry(profile)
		"pro_home": _pro_home(profile)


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
	var figure := _uniform_preview("navy", 215)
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
	var away: bool = fixture.get("career_away", false)
	if direct and away:
		return
	var card_id: String = fixture["card_id"]
	_match_screen = MatchScreen.instantiate()
	add_child(_match_screen)
	_match_screen.setup(fixture["home"], fixture["away"], fixture["catalog"])
	_match_screen.career_fixture(_store.fixture_seed(), Setup.colors(profile["athlete"]["appearance"]),
		card_id if direct else "")
	_match_screen.match_completed.connect(_match_completed.bind(card_id, fixture_key, away))
	_match_screen.back_requested.connect(func():
		_match_screen = null
		_render()
		if not _pending_result.is_empty():
			_button(_body, "경기 결과 저장 다시 시도", _retry_result, "RetryCareerResult", "Primary"))
	_shell.hide()
	_match_screen.launch_mode("manual" if direct else "auto")


func _match_completed(result: Dictionary, _participants: PackedStringArray, card_id: String, fixture_key: String, away: bool) -> void:
	var record: Dictionary = _match_screen.career_record(card_id, away)
	var summary := {}
	for key in Store.RECORD_KEYS:
		summary[key] = int(record.get(key, 0))
	_pending_result = result.merged({"record": summary, "fixture": fixture_key})
	if fixture_key.contains(":pro:first_team:"):
		_pending_result["league_match"] = _match_screen.career_scorecard()
	if away:
		_pending_result["runs_for"] = result["runs_against"]
		_pending_result["runs_against"] = result["runs_for"]
		_pending_result["result"] = {"WIN": "LOSS", "LOSS": "WIN", "DRAW": "DRAW"}[result["result"]]
	if _store.complete_match(_pending_result):
		_pending_result.clear()
		var message := "입단 테스트 경기 기록 저장"
		if _store.state()["stage"] == "complete":
			message = "커리어 저장 · 경기 XP +%d" % _store.state()["result"]["award"]["xp"]
		elif fixture_key.contains(":renewal-trial:"):
			message = "재계약 입단 테스트 기록 저장"
		elif _store.state()["stage"] == "pro_home":
			var saved: Dictionary = _store.state()["pro"]["recent"].back()
			message = "프로 커리어 저장 · 경기 XP +%d" % saved["award"]["xp"]
		_match_screen.show_save_status(_store.status if not _store.status.is_empty() else message)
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
	_button(_body, "지명 결과 확인", func(): _changed(_store.resolve_draft()), "ResolveCareerDraft", "Primary")
	_evaluation(profile)
	var log := _card()
	_label(log, "스토리 진행 기록", 28, GOLD)
	var choices: Dictionary = profile["tournament"]["choices"]
	var scenes: Dictionary = Tournament.settings()["scenes"]
	for scene in Tournament.SCENES:
		if choices.has(scene):
			_label(log, "%s · %s" % [scenes[scene]["speaker"], scenes[scene]["choices"][choices[scene]][0]], 21)



func _draft_offer(profile: Dictionary) -> void:
	var draft: Dictionary = profile["draft"]
	var proposal: Dictionary = draft["offers"][str(int(draft["attempt"]))]
	var initial: bool = proposal["source"] == "draft"
	_label(_body, "EP.07 · " + ("운명의 드래프트" if initial else "입단 테스트 결과"), 42, GOLD)
	_summary(profile, "지명 확정" if initial else "실전 평가 통과")
	_draft_line(_body, "selected" if initial else "tryout_offer")
	if initial:
		_assessment(_body, draft["assessment"], profile["athlete"]["position"])
	else:
		_tryout_record(profile)
	_contract_terms(proposal)
	_label(_body, "D%d 전까지 응답 · 현재 D%d" % [proposal["expires_day"], draft["day"]], 22)
	var id: String = proposal["id"]
	_button(_body, "계약 수락", _confirm_offer.bind(id, true), "AcceptCareerOffer", "Primary")
	_button(_body, "계약 거절", _confirm_offer.bind(id, false), "RejectCareerOffer")
	_button(_body, "하루 더 검토", func(): _changed(_store.wait_on_offer(id)), "WaitCareerOffer")


func _draft_retry(profile: Dictionary) -> void:
	var draft: Dictionary = profile["draft"]
	var attempt := int(draft["attempt"])
	var offer: Dictionary = draft["offers"].get(str(attempt), {})
	var reason: String = offer.get("status", "undrafted" if attempt == 0 else "tryout_failed")
	var labels := {"undrafted": "미지명", "rejected": "제안 거절", "expired": "제안 만료", "tryout_failed": "입단 테스트 불합격"}
	_label(_body, "EP.07 · 다른 길", 42, GOLD)
	_summary(profile, labels[reason])
	_draft_line(_body, reason)
	if attempt > 0:
		_tryout_record(profile)
	else:
		_assessment(_body, draft["assessment"], profile["athlete"]["position"])
	var club := Draft.choose_club(draft["rules"], profile["athlete"]["position"], int(draft["seed"]), attempt + 1)
	var next_day := int(draft["day"]) + int(draft["rules"]["tryout_wait_days"])
	_label(_body, "다음 실전 평가 · D%d · %s" % [next_day, draft["rules"]["clubs"][club]["name"]], 21)
	_button(_body, "입단 테스트 일정 잡기", func(): _changed(_store.start_tryout()), "ScheduleCareerTryout", "Primary")


func _tryout_ready(profile: Dictionary) -> void:
	var draft: Dictionary = profile["draft"]
	var trial: Dictionary = draft["attempts"][str(int(draft["attempt"]))]
	_label(_body, "입단 테스트 · D%d" % trial["day"], 42, GOLD)
	_summary(profile, draft["rules"]["clubs"][trial["club_id"]]["name"])
	_picture(_body, STADIUM, 185)
	_label(_body, "이번 경기에서 남긴 개인 기록으로 계약 제안 여부를 평가합니다.", 23)
	if profile["athlete"]["position"] != "SP":
		_button(_body, "내 타석 직접 타격", _launch_match.bind(true), "LaunchCareerDirect", "Primary")
	_button(_body, "전체 자동 진행", _launch_match, "LaunchCareerMatch", "Primary")


func _tryout_record(profile: Dictionary) -> void:
	var draft: Dictionary = profile["draft"]
	var trial: Dictionary = draft["attempts"][str(int(draft["attempt"]))]
	var receipt: Dictionary = trial["receipt"]
	var panel := _card()
	_label(panel, "실전 기록 · 홈 %d : %d 원정" % [receipt["runs_for"], receipt["runs_against"]], 25, GOLD)
	_record(panel, profile["athlete"]["position"], receipt["record"], true)


func _assessment(parent: Control, report: Dictionary, position: String) -> void:
	var line := "최종 평가 · 상대 타자 %d / 탈삼진 %d" if position == "SP" else "최종 평가 · %d타수 %d안타"
	_label(parent, line % [report["denominator"], report["success"]], 22)


func _contract_terms(agreement: Dictionary) -> void:
	var panel := _card()
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 12)
	panel.add_child(title)
	var emblem := LeagueArt.Emblem.new(agreement["club_id"], agreement["club_name"])
	emblem.custom_minimum_size = Vector2(56, 56)
	title.add_child(emblem)
	var club_name := _label(title, agreement["club_name"], 26, GOLD)
	club_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	club_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label(panel, "검수용 계약 조건 · 기간 %d년" % agreement["years"], 22)
	_label(panel, "연봉 %s점 / 계약금 %s점" % [str(int(agreement["annual"])), str(int(agreement["bonus"]))], 23)
	_label(panel, "검수 단위 · 지급 정책 검토 중", 20)


func _confirm_offer(offer_id: String, accept: bool) -> void:
	var popup := ConfirmationDialog.new()
	popup.title = "계약 수락" if accept else "계약 거절"
	popup.dialog_text = "이 조건으로 계약을 확정할까요?" if accept else "거절하면 이 제안은 종료됩니다. 입단 테스트에서 다시 도전할 수 있습니다."
	popup.ok_button_text = "수락" if accept else "거절"
	popup.cancel_button_text = "취소"
	_shell.add_child(popup)
	popup.confirmed.connect(func():
		popup.queue_free()
		_changed(_store.answer_offer(offer_id, accept)))
	popup.canceled.connect(popup.queue_free)
	popup.popup_centered(Vector2i(410, 190))


func _pro_entry(profile: Dictionary) -> void:
	var draft: Dictionary = profile["draft"]
	var agreement: Dictionary = draft["contract"]
	var stage: String = profile["stage"]
	_label(_body, {"contract_signed": "EP.07 · 첫 번째 계약", "pro_welcome": "EP.08 · 첫 번째 유니폼"}[stage], 42, GOLD)
	_summary(profile, "소속 · " + agreement["club_name"])
	if stage == "contract_signed":
		_draft_line(_body, "signed")
		_contract_terms(agreement)
		_button(_body, "첫 번째 유니폼", func(): _changed(_store.begin_pro_welcome()), "BeginCareerWelcome", "Primary")
		return
	var page := int(draft["welcome_page"])
	_draft_line(_body, ["welcome", "uniform", "coach"][page])
	if page == 1:
		_uniform_preview(profile["athlete"]["appearance"], 155)
		_label(_body, "희망 등번호 %02d · %s" % [draft["membership"]["jersey"],
			Setup.APPEARANCES[profile["athlete"]["appearance"]]], 24)
	_contract_terms(agreement)
	_button(_body, ["유니폼 확인", "감독 만나기", "입단 확인"][page],
		func(): _changed(_store.advance_pro_welcome()), "AdvanceCareerWelcome", "Primary")


func _pro_home(profile: Dictionary) -> void:
	var pro: Dictionary = profile.get("pro", {})
	if pro.is_empty():
		_label(_body, "프로 커리어 검수 설정을 확인해 주세요.", 30, GOLD)
		return
	var year: Dictionary = profile["season"]
	if year.is_empty():
		_label(_body, "시즌 검수 설정을 확인해 주세요.", 30, GOLD)
		return
	if _pro_story == "rivals":
		_rival_report(profile)
		return
	if not _pro_story.is_empty():
		_pro_story_page(profile)
		return
	if _view_season > 0 or year["archive"].size() == year["number"]:
		_season_report(profile)
		return
	var athlete: Dictionary = profile["athlete"]
	var signed: Dictionary = profile["draft"]["contract"]
	_label(_body, "프로 커리어 · 시즌 %d" % year["number"], 42, GOLD)
	var hero := _card()
	_label(hero, "%02d   %s" % [profile["draft"]["membership"]["jersey"], athlete["name"]], 34, GOLD)
	_label(hero, "%s   ·   %s" % [signed["club_name"], Setup.POSITIONS[athlete["position"]]], 23)
	var roster := {"development": "육성 선수", "reserve": "1군 등록 · 후보", "regular": "1군 선발"}
	_label(hero, "%s   ·   D%d   ·   컨디션 %d" % [roster[pro["roster"]], pro["day"], pro["condition"]], 22)
	var skills := PackedStringArray()
	for skill in Setup.skill_keys(athlete["position"]):
		skills.append("%s %d" % [Setup.SKILLS[skill], pro["skills"][skill]])
	_label(hero, "   ·   ".join(skills), 23)
	_label(hero, "프로 훈련 XP %d · 계약 연봉 %d점" % [pro["training_xp"], year["contract"]["annual"]], 21)
	if pro["plan"].is_empty():
		_label(_body, "EP.09 · 프로는 다르다", 30, GOLD)
		_pro_line(_body, "coach_intro")
		_pro_line(_body, "pitcher_intro" if athlete["position"] == "SP" else "batter_intro")
		for plan in Pro.PLANS:
			_button(_body, _pro_text("plan_" + plan), func(): _changed(_store.pro_plan(plan)), "ProPlan_" + plan)
		return
	_label(hero, "훈련 계획 · " + _pro_text("plan_" + pro["plan"]), 20)
	if not pro["debut"].is_empty() and not pro["debut"]["seen"]:
		_button(_body, "EP.11 · 첫 공식 기록 확인", _open_pro_story.bind("debut"), "ProDebut", "Primary")
	var calendar := _card()
	var game_day := int(pro["day"] + pro["rules"]["prep_days"] - pro["prep"])
	var competition := Pro.kind(pro)
	var fixture := Season.upcoming(year, signed["club_id"])
	var away: bool = fixture["away"] == signed["club_id"]
	var opponent: String = fixture["home"] if away else fixture["away"]
	_label(calendar, "D%d · %s" % [game_day, _competition_name(competition)], 28, GOLD)
	_label(calendar, "구단 일정 · %s · %s" % [Pro.LEAGUE_CLUBS[opponent], "원정" if away else "홈"], 22)
	if competition == "evaluation":
		_label(calendar, "구단 공식 경기와 별도로 본인 평가 경기를 진행합니다.", 20)
	if Pro.ready(pro):
		if competition == "first_team" and pro["debut"].is_empty():
			_label(calendar, "첫 1군 선발 출전 예정", 22)
		if athlete["position"] == "SP":
			_label(calendar, "선발 자동 등판", 22)
		elif away and competition == "first_team":
			_label(calendar, "원정 공식 경기 · 자동 진행", 21)
		else:
			_button(calendar, "내 타석 직접 타격", _launch_match.bind(true), "LaunchCareerDirect", "Primary")
		_button(calendar, "전체 자동 진행", _launch_match, "LaunchCareerMatch", "Primary")
	else:
		var day := int(pro["day"])
		_button(calendar, "휴식", _pro_train.bind("rest", day), "ProTrain_rest")
		_button(calendar, "균형 훈련", _pro_train.bind("balanced_training", day), "ProTrain_balanced_training")
		for skill in Setup.skill_keys(athlete["position"]):
			_button(calendar, Setup.SKILLS[skill] + " 집중 훈련", _pro_train.bind(skill, day), "ProTrain_" + skill)
	_pro_review_panel(profile)
	if year["number"] == 1 and not year["ledger"]["results"].is_empty():
		_button(_body, "EP.12 · 동기들의 전쟁", _open_pro_story.bind("rivals"), "SeasonRivals")
	if not year["archive"].is_empty():
		_button(_body, "이전 시즌 기록", _show_season.bind(int(year["number"]) - 1), "SeasonHistory")
	var this_year := Season.year_book(pro["book"], year["opening_book"])
	for kind in Pro.KINDS:
		var season_line: Dictionary = this_year[kind]
		var season_panel := _card()
		_label(season_panel, "시즌 %d · %s · %d출전" % [year["number"], _competition_name(kind), season_line["appearances"]], 24, GOLD)
		_record(season_panel, athlete["position"], season_line["totals"], true)
	if pro["cycle"] > 0:
		var latest: Dictionary = pro["recent"].back()
		_label(_body, "최근 경기 · %s · 홈 %d : %d 원정" % [_competition_name(latest["competition"]),
			latest["runs_for"], latest["runs_against"]], 21)
		if pro["teamwork"].is_empty():
			_button(_body, "EP.10 · 강태웅 공개 자료", _open_pro_story.bind("public"), "ProTeamwork")
		if pro["encounter"].is_empty() and not Pro.ready(pro):
			_button(_body, "D%d · 리그 신인 교육 참석" % pro["day"], _open_pro_story.bind("workshop"), "ProWorkshop")
		if not pro["encounter"].is_empty():
			_label(_body, "D%d · 신인 교육에서 강태웅과 대화" % pro["encounter"]["day"], 21)
		if not pro["debut"].is_empty() and pro["debut"]["seen"]:
			_button(_body, "첫 공식 기록 다시 보기", _open_pro_story.bind("debut"), "ProDebut")
	var amateur := _card()
	_label(amateur, "아마추어 누적 기록", 24, GOLD)
	var totals: Dictionary = profile["progress"]["totals"].duplicate()
	totals["average_hits"] = profile["progress"]["covered_hits"]
	_record(amateur, athlete["position"], totals, profile["progress"]["covered_games"] > 0)
	var trials: Dictionary = profile["draft"]["attempts"]
	if not trials.is_empty():
		_label(amateur, "입단 테스트 기록 %d경기 별도 보관" % trials.size(), 20)
	for kind in Pro.KINDS:
		var line: Dictionary = pro["book"][kind]
		var panel := _card()
		_label(panel, "%s · %d경기 / %d출전" % [_competition_name(kind), line["games"], line["appearances"]], 24, GOLD)
		_record(panel, athlete["position"], line["totals"], true)


func _show_season(number: int) -> void:
	_view_season = number
	_render()


func _season_report(profile: Dictionary) -> void:
	var year: Dictionary = profile["season"]
	var number := _view_season if _view_season > 0 else int(year["number"])
	var saved: Dictionary = year["archive"][number - 1]
	var first: Dictionary = saved["book"]["first_team"]
	_label(_body, "EP.13 · 나의 가치" if number == 1 else "시즌 %d 결산" % number, 40, GOLD)
	if number == 1:
		_season_line(_body, "season_unplayed" if first["appearances"] == 0 else "season_first")
	if number == year["number"]:
		if not profile["pro"]["debut"].is_empty() and not profile["pro"]["debut"]["seen"]:
			_button(_body, "EP.11 · 첫 공식 기록 확인", _open_pro_story.bind("debut"), "ProDebut")
		_renewal_panel(year)
	else:
		_button(_body, "현재 일정", _show_season.bind(0), "SeasonCurrent", "Primary")
		var trials: Dictionary = saved.get("renewal_trials", {})
		if not trials.is_empty():
			_label(_body, "오프시즌 재평가 %d경기 · 공식 성적과 별도 보관" % trials.size(), 21)
		if number > 1:
			_button(_body, "시즌 %d 기록" % (number - 1), _show_season.bind(number - 1), "SeasonPrevious")
		if number + 1 <= year["archive"].size():
			_button(_body, "시즌 %d 기록" % (number + 1), _show_season.bind(number + 1), "SeasonNextRecord")
	for kind in Pro.KINDS:
		var line: Dictionary = saved["book"][kind]
		var panel := _card()
		_label(panel, "%s · %d출전" % [_competition_name(kind), line["appearances"]], 24, GOLD)
		_record(panel, profile["athlete"]["position"], line["totals"], true)
	var growth := _card()
	_label(growth, "시즌 능력 변화", 24, GOLD)
	for key in saved["opening_skills"]:
		_label(growth, "%s %d → %d" % [Setup.SKILLS[key], saved["opening_skills"][key], saved["closing_skills"][key]], 21)
	var table := _card()
	_label(table, "최종 구단 순위", 24, GOLD)
	for row in saved["standings"]:
		_label(table, "%d위 %s · %d승 %d패 %d무 · %d득점 %d실점" %
			[row["rank"], row["name"], row["wins"], row["losses"], row["draws"], row["runs_for"], row["runs_against"]], 20)
	var awards := _card()
	_label(awards, "시즌 시상 · 적격 신인 %d명" % saved["awards"]["rookies"].size(), 24, GOLD)
	var titles := {"rookie": "신인상", "hitter": "타자상", "pitcher": "투수상"}
	for key in titles:
		_label(awards, titles[key] + " · " + _award_name(saved, key, profile), 21)
	for rival in saved["rivals"]:
		_rival_card(rival)
	var career := _card()
	_label(career, "1군 통산 · %d출전" % profile["pro"]["book"]["first_team"]["appearances"], 24, GOLD)
	_record(career, profile["athlete"]["position"], profile["pro"]["book"]["first_team"]["totals"], true)


func _renewal_panel(year: Dictionary) -> void:
	var panel := _card()
	var contract: Dictionary = year["contract"]
	var offer: Dictionary = year["offer"]
	_label(panel, "계약 연봉 %d점 · 시즌 %d~%d" % [contract["annual"], contract["from"], contract["through"]], 24, GOLD)
	_label(panel, "검수용 계약 수치", 19)
	if contract["through"] > year["number"]:
		_season_line(panel, "contract_fixed")
	elif offer["status"] == "open":
		_season_line(panel, "contract_offer")
		_label(panel, "재계약 제안 · 연봉 %d점 · 시즌 %d~%d" % [offer["annual"], offer["from"], offer["through"]], 23)
		_button(panel, "재계약 수락", func(): _changed(_store.answer_renewal(offer["id"], true)), "AcceptRenewal", "Primary")
		_button(panel, "제안 거절", func(): _changed(_store.answer_renewal(offer["id"], false)), "DeclineRenewal")
	elif offer["status"] == "accepted":
		_season_line(panel, "contract_accepted")
		_label(panel, "다음 시즌 계약 연봉 %d점" % offer["annual"], 22)
	else:
		_season_line(panel, "contract_declined")
		var retry: Dictionary = year["retry"]
		if retry.get("ready", false):
			_label(panel, "오프시즌 실전 재평가 · %d차" % retry["attempt"], 22)
			_button(panel, "재계약 입단 테스트 시작", _launch_match, "LaunchRenewalTrial", "Primary")
		else:
			if not retry.get("results", {}).is_empty():
				_label(panel, "직전 테스트에서 재평가 기준을 충족하지 못했습니다.", 20)
			_button(panel, "새 입단 테스트 일정", func(): _changed(_store.schedule_renewal_trial()), "ScheduleRenewalTrial")
	if contract["through"] > year["number"] or offer.get("status") == "accepted":
		_button(panel, "다음 시즌 준비", func():
			_view_season = 0
			_changed(_store.next_pro_season(int(year["number"]))), "NextProSeason", "Primary")
	if year["number"] == 1:
		_button(_body, "EP.12 · 동기 기록 보기", _open_pro_story.bind("rivals"), "SeasonRivals")
	var goals := {"debut": "1군 출전 도전", "starter": "주전 자리 도전", "record": "개인 기록 개선"}
	if year["goal"].is_empty():
		_label(_body, "다음 시즌 목표", 23)
		for goal in Season.GOALS:
			_button(_body, goals[goal], func(): _changed(_store.season_goal(goal)), "SeasonGoal_" + goal)
	else:
		_label(_body, "다음 시즌 목표 · " + goals[year["goal"]], 22)


func _rival_report(profile: Dictionary) -> void:
	var year: Dictionary = profile["season"]
	var ledger := Season.Ledger.new()
	ledger.restore(year["ledger"])
	var rivals := Season.rival_rows(ledger.player_records(), year["rules"])
	var personal: Dictionary = Season.year_book(profile["pro"]["book"], year["opening_book"])["first_team"]
	_label(_body, "EP.12 · 동기들의 전쟁", 40, GOLD)
	_season_line(_body, "rival_intro")
	_season_line(_body, "rival_ready" if personal["appearances"] > 0 else "rival_unplayed")
	var panel := _card()
	_label(panel, profile["athlete"]["name"] + " · 내 공식 기록", 24, GOLD)
	if personal["appearances"] == 0:
		_label(panel, "1군 출전 기록 없음", 22)
	else:
		_record(panel, profile["athlete"]["position"], personal["totals"], true)
	for rival in rivals:
		_rival_card(rival)
		_season_line(_body, Season.rival_comparison(personal["totals"], rival,
			profile["athlete"]["position"] == "SP", year["rules"]))
	if year["rival_choice"].is_empty():
		for choice in Season.RIVAL_CHOICES:
			_button(_body, _season_text("rival_goal_" + choice), func(): _changed(_store.season_choice(choice)), "RivalChoice_" + choice)
	else:
		_label(_body, "나의 목표 · " + _season_text("rival_goal_" + year["rival_choice"]), 22)
	_button(_body, "시즌 화면으로", _open_pro_story.bind(""), "BackToSeason")


func _rival_card(rival: Dictionary) -> void:
	var panel := _card()
	_label(panel, rival["name"], 24, GOLD)
	_label(panel, Pro.LEAGUE_CLUBS[rival["club"]] + " · " + Setup.POSITIONS[rival["position"]], 21)
	if rival["record"].is_empty():
		_label(panel, "공식 출전 기록 없음", 21)
	else:
		_record(panel, rival["position"], rival["record"], true)


func _award_name(saved: Dictionary, kind: String, profile: Dictionary) -> String:
	var match_key: String = saved["awards"][kind]
	for candidate in saved["awards"]["ranked"]:
		if candidate["key"] != match_key:
			continue
		if candidate["player_id"] == profile["athlete"]["id"]:
			return profile["athlete"]["name"]
		for rival in saved["rivals"]:
			if candidate["player_id"] == rival["id"]:
				return rival["name"]
		var catalog := CareerCatalog.new()
		if catalog.load_files():
			return catalog.find_player(candidate["player_id"]).get("name", candidate["player_id"])
	return "적격자 없음"


func _season_text(key: String) -> String:
	return Season.settings().get("dialogue", {}).get(key, "")


func _season_line(parent: Control, key: String) -> void:
	_label(parent, _season_text(key), 23)


func _pro_review_panel(profile: Dictionary) -> void:
	var pro: Dictionary = profile["pro"]
	var contender := Setup.league_slot_contender(profile)
	var panel := _card()
	_label(panel, "포지션 경쟁 · " + Setup.POSITIONS[profile["athlete"]["position"]], 25, GOLD)
	if not contender.is_empty():
		_label(panel, "기존 선발 %s · 평균 능력 %d / 내 평균 %d" % [contender["name"],
			contender["level"], Pro.skill_mean(pro["skills"])], 21)
	var report: Dictionary = pro["review"]
	if report.is_empty():
		_label(panel, "첫 실전 기록을 바탕으로 출전 자격을 평가합니다.", 21)
		return
	var reasons := {"sample": "실전 기회 부족", "results": "등록 기준 미충족", "condition": "컨디션 회복 필요",
		"competition": "포지션 경쟁 기준 미충족", "registered": "1군 후보 등록", "starter": "1군 선발 결정",
		"retained": "1군 선발 유지", "warning": "최근 공식 기록 재검토", "reassigned": "육성 재배치"}
	var detail := "상대 타자 %d · 탈삼진 %d" if profile["athlete"]["position"] == "SP" else "타석 %d · 안타+볼넷 %d"
	_label(panel, "D%d 평가 · %s" % [report["day"], reasons[report["reason"]]], 22, GOLD)
	_label(panel, detail % [report["sample"], report["success"]], 21)


func _pro_train(action: String, day: int) -> void:
	if not _store.pro_train(action, day):
		_message(_store.status)
		return
	var training: Dictionary = _store.state()["pro"]["training"]
	var gains := PackedStringArray()
	for key in training["skills"]:
		if training["skills"][key] > 0:
			gains.append("%s +%d" % [Setup.SKILLS[key], training["skills"][key]])
	_render()
	_message("훈련 XP +%d · 컨디션 %d → %d%s" % [training["xp"], training["condition_before"],
		training["condition_after"], " · " + " / ".join(gains) if not gains.is_empty() else ""])


func _open_pro_story(event: String) -> void:
	_pro_story = event
	_render()


func _pro_story_page(profile: Dictionary) -> void:
	var pro: Dictionary = profile["pro"]
	var position: String = profile["athlete"]["position"]
	if _pro_story == "debut":
		var game: Dictionary = pro["debut"]["game"]
		_label(_body, "EP.11 · " + ("나의 첫 등판" if position == "SP" else "나의 첫 타석"), 42, GOLD)
		_label(_body, "D%d · 홈 %d : %d 원정" % [game["day"], game["runs_for"], game["runs_against"]], 24)
		var box: Dictionary = game["record"]
		var line := "debut_batter"
		if position == "SP":
			line = "debut_pitcher_no_out" if box["outs_recorded"] == 0 else (
				"debut_pitcher_strikeout" if box["strikeouts"] > 0 else "debut_pitcher")
		elif box["hits"] > 0:
			line = "debut_batter_hit"
		elif box["walks"] > 0:
			line = "debut_batter_walk"
		_pro_line(_body, line)
		_record(_card(), position, box, true)
		if not pro["debut"]["seen"]:
			_button(_body, "첫 기록 확인", func():
				if _store.pro_ack_debut(): _open_pro_story("")
				else: _message(_store.status), "ConfirmProDebut", "Primary")
	else:
		var workshop := _pro_story == "workshop"
		_label(_body, "EP.10 · 믿음이라는 것", 42, GOLD)
		if workshop:
			_label(_body, "리그 신인 교육 · D%d · 강태웅(빅베어)" % pro["day"], 26, GOLD)
			_pro_line(_body, "mentor_quote")
			_pro_line(_body, "mentor_pitcher" if position == "SP" else "mentor_batter")
		else:
			_pro_line(_body, "mentor_public")
			_pro_line(_body, "mentor_quote")
		for choice in Pro.RESPONSES:
			_button(_body, _pro_text("choose_" + choice), func():
				if _store.pro_teamwork(choice, workshop):
					_open_pro_story("")
					if workshop: _message("강태웅 · " + _pro_text("mentor_" + choice))
				else:
					_message(_store.status), "ProMentor_" + choice)
	_button(_body, "프로 홈으로", _open_pro_story.bind(""), "BackToProHome")


func _competition_name(kind: String) -> String:
	return "1군 공식 경기" if kind == "first_team" else "구단 평가 경기"


func _pro_text(key: String) -> String:
	return Pro.settings().get("dialogue", {}).get(key, "")


func _pro_line(parent: Control, key: String) -> void:
	_label(parent, _pro_text(key), 24)


func _draft_line(parent: Control, key: String) -> void:
	_label(parent, Draft.settings().get("dialogue", {}).get(key, ""), 24)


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


func _uniform_preview(appearance: String, height: int) -> Rig:
	var preview := PanelContainer.new()
	Clubhouse.panel(preview)
	_body.add_child(preview)
	var stage := Control.new()
	stage.clip_contents = true
	stage.custom_minimum_size.y = height
	preview.add_child(stage)
	var figure := Rig.new()
	stage.add_child(figure)
	figure.setup("pitcher", "", Setup.colors(appearance), "close")
	var arrange := func(): figure.place(Vector2(stage.size.x * .5, stage.size.y - 8), stage.size.y * .90)
	stage.resized.connect(arrange)
	arrange.call()
	return figure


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
