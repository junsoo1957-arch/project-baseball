extends RefCounted
## Owns the review-only checkpoint file. Director/manager profile calls never enter this store.

const Setup = preload("res://scripts/services/career_setup.gd")
const Tournament = preload("res://scripts/domain/career_tournament.gd")
const Growth = preload("res://scripts/domain/career_growth.gd")
const DEFAULT_DIRECTORY := "user://career-001-review"
const Draft = preload("res://scripts/domain/career_draft.gd")
const Pro = preload("res://scripts/domain/career_pro.gd")
const Season = preload("res://scripts/domain/career_season.gd")
const CareerLeague = preload("res://scripts/services/career_league.gd")
const VERSION := 6
const FILE := "career-review.json"
const RECORD_KEYS := Growth.RECORD_KEYS
const STORY_TRACKS := ["conversation", "postgame", "debut", "rivals", "season"]
var status := ""
var blocked := false
var _directory: String
var _data: Dictionary = {}
var _persisted: Dictionary = {}


func _init(directory := DEFAULT_DIRECTORY) -> void:
	_directory = directory


func state() -> Dictionary:
	return _data.duplicate(true)


## Optional presentation bookmarks in a v6 save. They never gate simulation, rewards or story choices.
func story_position(track: String, scene_id: String) -> Dictionary:
	var views: Variant = _data.get("story_presentation", {})
	var entry: Variant = views.get(track) if views is Dictionary else null
	if entry is Dictionary and entry.get("scene") == scene_id and _integer(entry.get("beat"), 0, 20) \
			and entry.get("seen") is bool:
		return entry.duplicate()
	return {}


func remember_story(track: String, scene_id: String, beat: int, seen: bool) -> bool:
	if track not in STORY_TRACKS or scene_id.is_empty() or scene_id.length() > 96 or not _integer(beat, 0, 20):
		return _fail("이 장면의 진행 위치를 저장할 수 없습니다.")
	var previous := story_position(track, scene_id)
	if previous.get("seen", false) or (not seen and beat <= int(previous.get("beat", -1))):
		return true
	var next := state()
	var views: Variant = next.get("story_presentation", {})
	if views is not Dictionary:
		views = {}
	views[track] = {"scene": scene_id, "beat": beat, "seen": seen}
	next["story_presentation"] = views
	return _save(next, _has_pro())


func open() -> void:
	_data.clear()
	_persisted.clear()
	status = ""
	blocked = false
	var primary := _path(FILE)
	var backup := _path(FILE + ".bak")
	var current := _read(primary)
	var previous := _read(backup)
	if _future_version(current) or _future_version(previous):
		blocked = true
		status = "더 새로운 커리어 저장본이 있습니다. 원본을 보관했습니다."
	elif _valid(current):
		_load(current)
	elif _valid(previous):
		_load(previous)
		status = "이전 정상 체크포인트를 불러왔습니다."
	elif FileAccess.file_exists(primary) or FileAccess.file_exists(backup):
		blocked = true
		status = "커리어 저장본을 읽을 수 없습니다. 원본을 보관했습니다."
	else:
		_data = {"version": VERSION, "stage": "opening", "opening_page": 0}


func _load(saved: Dictionary) -> void:
	_persisted = saved
	_data = saved.duplicate(true)
	if _data["version"] == VERSION:
		return
	if _data["version"] == 4 or _data["version"] == 5:
		if _data["stage"] == "pro_home":
			if _data["version"] == 4:
				_data["pro"] = Pro.new_state(_data)
			_start_league(_data)
		_data["version"] = VERSION
		return
	if _data["version"] == 3 or not _data.has("athlete"):
		_data["version"] = VERSION
		return
	if _data["version"] == 1:
		_data["progress"] = Growth.new_progress()
		if _data["stage"] == "complete":
			var legacy: Dictionary = _data["result"]
			legacy.merge({"fixture": _fixture_key(1), "legacy": true}, true)
			Growth.append_record(_data["progress"], legacy["record"], true)
	_data["version"] = VERSION
	var schedule := Tournament.new_schedule()
	_data["tournament"] = schedule
	var games := int(_data["progress"]["games"])
	var stage: String = _data["stage"]
	if games > 0:
		# Old builds kept only the latest receipt. Retain all career totals and hand off that
		# real result as the first tournament evaluation. Earlier history stays in career totals.
		schedule["previous_games"] = games - 1
		schedule["matches"]["1"] = _data["result"].merged({"imported": true}, true)
		schedule["day"] = {"complete": 1, "training": 2, "training_result": 2, "match_ready": 3}[stage]
	elif stage == "match_ready":
		schedule["day"] = 1
	if stage in ["training_result", "match_ready"]:
		schedule["training_days"]["2" if games > 0 else "0"] = _data["training"].duplicate(true)


func opening_step(skip := false) -> bool:
	if _data.get("stage") != "opening":
		return false
	var next := state()
	if skip or int(next["opening_page"]) == 3:
		next["stage"] = "creation"
		next["opening"] = "skipped" if skip else "viewed"
		next.erase("opening_page")
	else:
		next["opening_page"] = int(next["opening_page"]) + 1
	return _save(next)


func register_athlete(athlete: Dictionary) -> bool:
	if _data.get("stage") != "creation":
		return false
	var player := athlete.duplicate(true)
	player["name"] = str(player.get("name", "")).strip_edges()
	if not _valid_athlete(player):
		return _fail("이름(2~12자)과 지원되는 선수 설정을 확인해 주세요.")
	var uid := Crypto.new().generate_random_bytes(16)
	if uid.size() != 16:
		return _fail("선수 식별자를 만들 수 없습니다.")
	player["id"] = "career-" + uid.hex_encode()
	var config := Setup.review_config()
	var skills := {}
	for key in Setup.skill_keys(player["position"]):
		skills[key] = int(config["starter_skill"])
	var next := state()
	next.merge({"stage": "training", "athlete": player, "condition": int(config["starter_condition"]), "xp": 0,
		"skills": skills, "seed": uid.decode_u32(0), "progress": Growth.new_progress(), "tournament": Tournament.new_schedule()}, true)
	return _save(next)


func train(action: String) -> bool:
	if _data.get("stage") != "training" or not pending_dialogue().is_empty():
		return false
	var next := state()
	var config := Setup.review_config()
	var key := action if action in ["balanced_training", "rest"] else "focused_training"
	if key == "focused_training" and action not in Setup.skill_keys(next["athlete"]["position"]):
		return _fail("현재 포지션에서 할 수 없는 훈련입니다.")
	var rule: Dictionary = config[key]
	var receipt := {"action": action, "xp": int(rule["xp"]),
		"condition_before": int(next["condition"]),
		"condition_after": clampi(int(next["condition"]) + int(rule["condition_delta"]), 0, 100),
		"skill_delta": 0}
	if key == "focused_training":
		var before := int(next["skills"][action])
		next["skills"][action] = mini(100, before + int(rule["skill_gain"]))
		receipt["skill_delta"] = next["skills"][action] - before
	next.merge({"stage": "training_result", "training": receipt, "xp": mini(Growth.MAX_TOTAL, int(next["xp"]) + receipt["xp"]),
		"condition": receipt["condition_after"]}, true)
	next["tournament"]["training_days"][str(int(next["tournament"]["day"]))] = receipt.duplicate(true)
	return _save(next)


func prepare_match() -> bool:
	if _data.get("stage") != "training_result":
		return false
	var next := state()
	var day := int(next["tournament"]["day"])
	next["tournament"]["day"] = Tournament.TRAINING_NEXT[day]
	next["stage"] = "training" if day == 4 else "match_ready"
	return _save(next)


func pending_dialogue() -> String:
	if not _data.has("tournament"):
		return ""
	return Tournament.pending(_data["tournament"], _data["stage"])


func choose_dialogue(scene: String, choice: String) -> bool:
	if scene.is_empty() or pending_dialogue() != scene:
		return false
	if not Tournament.settings()["scenes"][scene]["choices"].has(choice):
		return _fail("선택지를 확인해 주세요.")
	var next := state()
	next["tournament"]["choices"][scene] = choice
	return _save(next)


func fixture_key() -> String:
	if _has_pro():
		if _season_closed():
			var retry: Dictionary = _data["season"]["retry"]
			return "%s:renewal-trial:%d:%d" % [_data["athlete"]["id"], _data["season"]["number"], retry["attempt"]] \
				if retry.get("ready", false) else ""
		var pro: Dictionary = _data["pro"]
		return Pro.fixture_id(_data["athlete"]["id"], Pro.kind(pro), int(pro["cycle"])) if Pro.ready(pro) else ""
	if _data.get("stage") == "tryout_ready":
		return _tryout_key(_data, int(_data["draft"]["attempt"]))
	if _data.get("stage") != "match_ready" or not pending_dialogue().is_empty():
		return ""
	return _fixture_key(int(_data["progress"]["games"]) + 1)


func fixture_seed() -> int:
	if _has_pro():
		if _season_closed():
			return int(_data["seed"]) ^ hash(fixture_key())
		return int(_data["seed"]) ^ ((int(_data["pro"]["cycle"]) + 1) * 3266489917)
	if _data.get("stage") == "tryout_ready":
		return int(_data["seed"]) ^ (int(_data["draft"]["attempt"]) * 2246822519)
	# Preserve the first fixture's PB-CAREER-001 seed. The schedule is independent of wall time.
	return int(_data["seed"]) ^ (int(_data["progress"]["games"]) * 2654435761)


func _fixture_key(number: int) -> String:
	return "%s:amateur:%d" % [_data["athlete"]["id"], number]


func complete_match(receipt: Dictionary) -> bool:
	var expected := fixture_key()
	if expected.is_empty():
		return false
	if receipt.get("fixture") != expected or not _valid_result(receipt, _data["athlete"]["position"], false):
		return _fail("현재 일정의 확정 경기 결과를 확인할 수 없습니다.")
	if _data["stage"] == "tryout_ready":
		return _complete_tryout(receipt)
	if _has_pro():
		return _complete_pro(receipt)
	var next := state()
	var record: Dictionary = receipt["record"]
	var progress: Dictionary = next["progress"]
	var award := Growth.match_award(progress, next["skills"], record, next["athlete"]["position"] == "SP")
	Growth.append_record(progress, record, false)
	next["stage"] = "complete"
	next["result"] = receipt.merged({"award": award, "legacy": false}, true)
	var schedule: Dictionary = next["tournament"]
	var day := int(schedule["day"])
	schedule["matches"][str(day)] = next["result"].duplicate(true)
	if day == 6:
		schedule["evaluation"] = Tournament.assess(schedule["matches"], next["athlete"]["position"] == "SP", true)
	return _save(next)


func next_training() -> bool:
	if _data.get("stage") != "complete":
		return false
	var day := int(_data["tournament"]["day"])
	if not Tournament.NEXT_TRAINING.has(day):
		return false
	var next := state()
	next["stage"] = "training"
	next["tournament"]["day"] = Tournament.NEXT_TRAINING[day]
	return _save(next)


func enter_draft_wait() -> bool:
	if _data.get("stage") != "complete" or int(_data["tournament"]["day"]) != 6 \
			or not pending_dialogue().is_empty():
		return false
	var next := state()
	next["stage"] = "draft_wait"
	next["tournament"]["day"] = 7
	return _save(next)


func resolve_draft() -> bool:
	if _data.get("stage") != "draft_wait":
		return false
	var rule := Draft.rules()
	if rule.is_empty():
		return _fail("드래프트 검수 설정을 읽을 수 없습니다.")
	var next := state()
	var athlete: Dictionary = next["athlete"]
	var report := Draft.assessment(next["tournament"]["matches"], athlete["position"])
	var selected := Draft.qualifies(report, rule, athlete["position"], "draft")
	var club := Draft.choose_club(rule, athlete["position"], int(next["seed"]), 0) if selected else ""
	var offers := {}
	if selected:
		offers["0"] = Draft.offer(athlete["id"], club, "draft", 0, 7, rule)
	next["draft"] = {"event_id": athlete["id"] + ":draft:ep07", "rules": rule, "seed": next["seed"],
		"outcome": "selected" if selected else "undrafted", "assessment": report, "selected_club": club,
		"attempt": 0, "day": 7, "attempts": {}, "offers": offers}
	next["stage"] = "draft_result" if selected else "draft_retry"
	return _save(next, true)


func answer_offer(offer_id: String, accept: bool) -> bool:
	var offer := _current_offer(offer_id)
	if offer.is_empty():
		return false
	var next := state()
	var draft: Dictionary = next["draft"]
	var proposal: Dictionary = draft["offers"][str(int(draft["attempt"]))]
	proposal["status"] = "accepted" if accept else "rejected"
	proposal["resolved_day"] = draft["day"]
	next["stage"] = "contract_signed" if accept else "draft_retry"
	if accept:
		var agreement := Draft.contract(offer, int(draft["day"]))
		draft["contract"] = agreement
		draft["membership"] = {"contract_id": agreement["id"], "club_id": agreement["club_id"],
			"athlete_id": next["athlete"]["id"], "jersey": next["athlete"]["number"]}
		# Track one entitlement. Payment and currency rules still require approval.
		draft["signing_payment"] = Draft.payment_reservation(agreement)
	return _save(next, true)


func wait_on_offer(offer_id: String) -> bool:
	if _current_offer(offer_id).is_empty():
		return false
	var next := state()
	var draft: Dictionary = next["draft"]
	var proposal: Dictionary = draft["offers"][str(int(draft["attempt"]))]
	draft["day"] += 1
	if draft["day"] >= proposal["expires_day"]:
		proposal["status"] = "expired"
		proposal["resolved_day"] = draft["day"]
		next["stage"] = "draft_retry"
	return _save(next, true)


func start_tryout() -> bool:
	if _data.get("stage") != "draft_retry":
		return false
	var next := state()
	var draft: Dictionary = next["draft"]
	var attempt := int(draft["attempt"]) + 1
	var day := int(draft["day"]) + int(draft["rules"]["tryout_wait_days"])
	var club := Draft.choose_club(draft["rules"], next["athlete"]["position"], int(draft["seed"]), attempt)
	draft["attempt"] = attempt
	draft["day"] = day
	draft["attempts"][str(attempt)] = {"day": day, "club_id": club}
	next["stage"] = "tryout_ready"
	return _save(next, true)


func _complete_tryout(receipt: Dictionary) -> bool:
	var next := state()
	var draft: Dictionary = next["draft"]
	var attempt := int(draft["attempt"])
	var trial: Dictionary = draft["attempts"][str(attempt)]
	for previous in draft["attempts"].values():
		if previous.get("receipt", {}).get("match_id") == receipt["match_id"]:
			return _fail("이미 기록한 입단 테스트 경기입니다.")
	var result := receipt.merged({"legacy": false}, true)
	var report := Draft.assessment({"trial": result}, next["athlete"]["position"])
	trial["receipt"] = result
	trial["assessment"] = report
	var passed := Draft.qualifies(report, draft["rules"], next["athlete"]["position"], "tryout")
	if passed:
		draft["offers"][str(attempt)] = Draft.offer(next["athlete"]["id"], trial["club_id"],
			"tryout", attempt, int(draft["day"]), draft["rules"])
	next["stage"] = "draft_result" if passed else "draft_retry"
	return _save(next, true)


func begin_pro_welcome() -> bool:
	if _data.get("stage") != "contract_signed":
		return false
	var next := state()
	next["stage"] = "pro_welcome"
	next["draft"]["welcome_page"] = 0
	return _save(next, true)


func advance_pro_welcome() -> bool:
	if _data.get("stage") != "pro_welcome":
		return false
	var next := state()
	next["draft"]["welcome_page"] += 1
	if next["draft"]["welcome_page"] == 3:
		next["stage"] = "pro_home"
		next["pro"] = Pro.new_state(next)
		if next["pro"].is_empty():
			return _fail("프로 커리어 검수 설정을 확인해 주세요.")
		_start_league(next)
		if next["season"].is_empty():
			return _fail("시즌 검수 설정을 확인해 주세요.")
	return _save(next, true)


func pro_plan(plan: String) -> bool:
	if not _has_pro() or not _data["pro"]["plan"].is_empty() or plan not in Pro.PLANS:
		return false
	var next := state()
	next["pro"]["plan"] = plan
	return _save(next, true)


func pro_train(action: String, expected_day: int) -> bool:
	if not _has_pro() or _season_closed() or _data["pro"]["day"] != expected_day:
		return false
	var next := state()
	if not Pro.prepare(next["pro"], action):
		return _fail("이 일정에서 선택할 수 없는 활동입니다.")
	return _save(next, true)


func pro_teamwork(choice: String, workshop := false) -> bool:
	if not _has_pro() or choice not in Pro.RESPONSES:
		return false
	var next := state()
	var pro: Dictionary = next["pro"]
	var key := "encounter" if workshop else "teamwork"
	if pro["cycle"] < 1 or not pro[key].is_empty() or (workshop and Pro.ready(pro)):
		return false
	var event := {"choice": choice, "day": pro["day"]}
	if workshop:
		event.merge({"id": next["athlete"]["id"] + ":rookie-workshop", "speaker": Pro.MENTOR, "attended": true})
	pro[key] = event
	return _save(next, true)


func pro_ack_debut() -> bool:
	if not _has_pro() or _data["pro"]["debut"].is_empty() or _data["pro"]["debut"]["seen"]:
		return false
	var next := state()
	next["pro"]["debut"]["seen"] = true
	return _save(next, true)


func _has_pro() -> bool:
	return _data.get("stage") == "pro_home" and not _data.get("pro", {}).is_empty()


func _complete_pro(receipt: Dictionary) -> bool:
	if _season_closed():
		return _complete_renewal_trial(receipt)
	var next := state()
	var pro: Dictionary = next["pro"]
	for row in pro["recent"]:
		if row["match_id"] == receipt["match_id"]:
			return _fail("이미 저장된 프로 경기 결과입니다.")
	if not pro["debut"].is_empty() and pro["debut"]["game"]["match_id"] == receipt["match_id"]:
		return _fail("이미 저장된 데뷔 경기입니다.")
	var contender := Setup.league_slot_contender(next)
	if contender.is_empty():
		return _fail("구단의 포지션 평가 정보를 불러오지 못했습니다.")
	var ledger := CareerLeague.advance(next, receipt, Pro.kind(pro) == "first_team")
	if ledger == null:
		return _fail("시즌 공식 경기 기록을 확정할 수 없습니다.")
	var personal := receipt.duplicate()
	personal.erase("league_match")
	Pro.settle(pro, personal, next["athlete"]["position"], contender)
	if ledger.is_complete():
		_close_season(next, ledger)
	return _save(next, true)


func season_choice(choice: String) -> bool:
	if not _has_pro() or choice not in Season.RIVAL_CHOICES or _data["season"]["number"] != 1 \
			or not _data["season"]["rival_choice"].is_empty() or _data["season"]["ledger"]["results"].is_empty():
		return false
	var next := state()
	next["season"]["rival_choice"] = choice
	if _season_closed():
		next["season"]["archive"].back()["rival_choice"] = choice
	return _save(next, true)


func season_goal(goal: String) -> bool:
	if not _season_closed() or goal not in Season.GOALS:
		return false
	var next := state()
	next["season"]["goal"] = goal
	next["season"]["archive"].back()["goal"] = goal
	return _save(next, true)


func answer_renewal(offer_id: String, accepted: bool) -> bool:
	if not _season_closed():
		return false
	var current: Dictionary = _data["season"]
	var offer: Dictionary = current["offer"]
	if offer.get("id") != offer_id or offer.get("status") != "open" or current["contract"]["through"] > current["number"]:
		return false
	var next := state()
	next["season"]["offer"]["status"] = "accepted" if accepted else "declined"
	return _save(next, true)


func schedule_renewal_trial() -> bool:
	if not _season_closed():
		return false
	var next := state()
	var league: Dictionary = next["season"]
	var old: Dictionary = league["retry"]
	if league["contract"]["through"] > league["number"] or league["offer"].get("status") not in ["declined", "failed"] \
			or old.get("ready", false):
		return false
	var attempt := int(old.get("attempt", 0)) + 1
	league["retry"] = {"attempt": attempt, "ready": true, "results": old.get("results", {})}
	return _save(next, true)


func _complete_renewal_trial(receipt: Dictionary) -> bool:
	var next := state()
	var league: Dictionary = next["season"]
	var retry: Dictionary = league["retry"]
	if not retry.get("ready", false):
		return false
	for result in retry["results"].values():
		if result["match_id"] == receipt["match_id"]:
			return false
	var box: Dictionary = receipt["record"]
	var pitching: bool = next["athlete"]["position"] == "SP"
	var sample: int = int(box["batters_faced" if pitching else "plate_appearances"])
	var gains: int = int(box["strikeouts"]) if pitching else int(box["hits"] + box["walks"])
	var rule: Dictionary = league["rules"]
	var qualified: bool = sample >= rule["retry_min_bf" if pitching else "retry_min_pa"] \
		and gains >= float(sample) * rule["retry_pitcher_rate" if pitching else "retry_batter_rate"]
	retry["ready"] = false
	retry["results"][str(int(retry["attempt"]))] = receipt.duplicate(true)
	if qualified:
		league["offer"] = Season.salary_offer(league, league["archive"].back(), next["athlete"]["id"], not pitching, int(retry["attempt"]))
	else:
		league["offer"]["status"] = "failed"
	return _save(next, true)


func next_pro_season(number: int) -> bool:
	if not _season_closed() or _data["season"]["number"] != number:
		return false
	var next := state()
	var league: Dictionary = next["season"]
	var offer: Dictionary = league["offer"]
	if int(league["contract"]["through"]) < number + 1:
		if offer.get("status") != "accepted" or offer.get("from") != number + 1:
			return _fail("다음 시즌 출전을 위해 유효한 계약이 필요합니다.")
		var contract := offer.duplicate()
		contract.erase("status")
		contract.erase("attempt")
		league["contract"] = contract
	league["archive"].back()["renewal"] = offer.duplicate()
	league["archive"].back()["renewal_trials"] = league["retry"].get("results", {}).duplicate(true)
	league["previous_appearances"] = CareerLeague.appearances(league["ledger"], league["previous_appearances"])
	league["opening_book"] = next["pro"]["book"].duplicate(true)
	league["opening_skills"] = next["pro"]["skills"].duplicate()
	league["number"] = number + 1
	league["ledger"] = Season.new_ledger(next["athlete"]["id"], number + 1, league["rules"])
	league["offer"] = {}
	league["retry"] = {}
	league["rival_choice"] = ""
	league["goal"] = ""
	return _save(next, true)


func _season_closed() -> bool:
	return _has_pro() and _data["season"]["archive"].size() == int(_data["season"]["number"])


func _close_season(next: Dictionary, ledger: Season.Ledger) -> void:
	var current: Dictionary = next["season"]
	var summary := Season.summarize(next, current, ledger)
	current["archive"].append(summary)
	if current["contract"]["through"] == current["number"]:
		current["offer"] = Season.salary_offer(current, summary, next["athlete"]["id"], next["athlete"]["position"] != "SP")


func _start_league(profile: Dictionary) -> void:
	profile["season"] = Season.start(profile)
	var prior: int = int(profile["pro"]["book"]["first_team"]["appearances"])
	if prior > 0 and not profile["season"].is_empty():
		var key := Season.prospect_key(profile["season"]["contract"]["club"], profile["athlete"]["id"])
		profile["season"]["previous_appearances"][key] = prior


func _current_offer(offer_id: String) -> Dictionary:
	if _data.get("stage") != "draft_result":
		return {}
	var draft: Dictionary = _data["draft"]
	var proposal: Dictionary = draft["offers"][str(int(draft["attempt"]))]
	return proposal if proposal["id"] == offer_id and draft["day"] < proposal["expires_day"] else {}


func _tryout_key(data: Dictionary, attempt: int) -> String:
	return "%s:tryout:%d" % [data["athlete"]["id"], attempt]


func _path(name: String) -> String:
	return _directory.path_join(name)


func _save(next: Dictionary, mirror_draft := false) -> bool:
	if blocked or not _valid(next):
		return _fail("커리어 저장을 진행할 수 없습니다.")
	var primary := _path(FILE)
	var backup := _path(FILE + ".bak")
	var on_disk := _read(primary)
	var old_backup := _read(backup)
	if _future_version(on_disk) or _future_version(old_backup):
		blocked = true
		return _fail("더 새로운 커리어 저장본이 있습니다. 원본을 보관했습니다.")
	if (_valid(on_disk) and on_disk != _persisted) or (
			not _valid(on_disk) and _valid(old_backup) and old_backup != _persisted):
		return _fail("다른 곳에서 변경한 저장본입니다. 커리어를 다시 열어 주세요.")
	var dir := ProjectSettings.globalize_path(_directory)
	if DirAccess.make_dir_recursive_absolute(dir) != OK or not _write(_path(FILE + ".tmp"), next):
		return _fail("커리어를 저장할 수 없습니다. 같은 단계에서 다시 시도해 주세요.")
	if _valid(on_disk) and (not _write(_path(FILE + ".bak.tmp"), on_disk)
			or _rename(_path(FILE + ".bak.tmp"), backup) != OK):
		return _fail("백업을 갱신할 수 없습니다. 기존 저장본을 보관했습니다.")
	if _rename(_path(FILE + ".tmp"), primary) != OK:
		return _fail("커리어 저장에 실패했습니다. 기존 진행을 보관했습니다.")
	_load(_read(primary))
	status = ""
	if mirror_draft and (not _write(_path(FILE + ".bak.tmp"), _persisted)
			or _rename(_path(FILE + ".bak.tmp"), backup) != OK):
		status = "현재 진행은 저장했습니다. 복구용 사본은 갱신하지 못했습니다."
	return true


func _write(path: String, value: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var content := JSON.stringify(value)
	file.store_string(content)
	file.flush()
	var okay := file.get_error() == OK
	file.close()
	return okay and FileAccess.get_file_as_string(path) == content and _valid(_read(path))


func _rename(from: String, to: String) -> Error:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed := JSON.new()
	if parsed.parse(FileAccess.get_file_as_string(path)) == OK and parsed.data is Dictionary:
		return parsed.data
	return {}


func _valid(data: Dictionary) -> bool:
	var version: Variant = data.get("version")
	if version != 1 and version != 2 and version != 3 and version != 4 and version != 5 and version != VERSION:
		return false
	var stage: Variant = data.get("stage")
	var started_draft: bool = stage in Draft.STAGES
	if started_draft != data.has("draft") or (started_draft and version < 4):
		return false
	if (version >= 5 and stage == "pro_home") != data.has("pro") \
			or (version == VERSION and stage == "pro_home") != data.has("season"):
		return false
	if stage == "opening":
		return _integer(data.get("opening_page"), 0, 3) and not data.has("athlete")
	if data.get("opening") not in ["skipped", "viewed"]:
		return false
	if stage == "creation":
		return not data.has("athlete")
	if (not started_draft and stage not in ["training", "training_result", "match_ready", "complete", "draft_wait"]) \
			or (stage == "draft_wait" and version < 3):
		return false
	var athlete: Variant = data.get("athlete")
	if athlete is not Dictionary or not _valid_athlete(athlete) or athlete.get("id") is not String or (
			not str(athlete["id"]).begins_with("career-") or str(athlete["id"]).length() != 39):
		return false
	var skills: Variant = data.get("skills")
	if not _integer(data.get("seed"), 0, 4294967295) or not _integer(data.get("xp"), 0, Growth.MAX_TOTAL) or (
			not _integer(data.get("condition"), 0, 100) or skills is not Dictionary or skills.size() != 3):
		return false
	for key in Setup.skill_keys(athlete["position"]):
		if not _integer(skills.get(key), 1, 100):
			return false
	if stage != "training" or data.has("training"):
		var receipt: Variant = data.get("training")
		if not _valid_training(receipt, data, athlete["position"], version == 1):
			return false
	if version == 1:
		if stage == "complete":
			return _valid_result(data.get("result"), athlete["position"], true)
		return not data.has("result") and (stage != "training" or data["xp"] == 0 and not data.has("training"))
	return _valid_progress(data) and (version == 2 or _valid_tournament(data)) \
		and (not started_draft or _valid_draft(data)) \
		and (not data.has("pro") or _valid_pro(data)) \
		and (not data.has("season") or _valid_season(data))


func _valid_training(receipt: Variant, data: Dictionary, position: String, legacy: bool) -> bool:
	return receipt is Dictionary and receipt.get("action") in Setup.skill_keys(position) + ["balanced_training", "rest"] \
		and _integer(receipt.get("xp"), 0, int(data["xp"])) and (not legacy or receipt["xp"] == data["xp"]) \
		and receipt.get("condition_after") == data["condition"] and _integer(receipt.get("condition_before"), 0, 100) \
		and _integer(receipt.get("skill_delta"), 0, 100)


func _valid_progress(data: Dictionary) -> bool:
	var progress: Variant = data.get("progress")
	if progress is not Dictionary or not _integer(progress.get("games"), 0, Growth.MAX_TOTAL):
		return false
	var games := int(progress["games"])
	var totals: Variant = progress.get("totals")
	if totals is not Dictionary or not _integer(progress.get("match_xp"), 0, Growth.MAX_TOTAL) \
			or not _integer(progress.get("covered_games"), maxi(0, games - 1), games):
		return false
	for key in RECORD_KEYS:
		if not _integer(totals.get(key), 0, Growth.MAX_TOTAL):
			return false
	if not _integer(progress.get("covered_hits"), 0, mini(int(totals["hits"]), int(totals["at_bats"]))):
		return false
	if games == 0:
		return not data.has("result") and data["stage"] != "complete"
	var result: Variant = data.get("result")
	if result is not Dictionary or result.get("fixture") != "%s:amateur:%d" % [data["athlete"]["id"], games] \
			or result.get("legacy") is not bool:
		return false
	var legacy: bool = result["legacy"]
	if legacy:
		if games != 1 or progress["covered_games"] != 0:
			return false
	else:
		var award: Variant = result.get("award")
		if award is not Dictionary or not _integer(award.get("xp"), 0, int(progress["match_xp"])) 				or not _integer(award.get("skill_delta"), 0, 100) 				or award.get("skill") not in Setup.skill_keys(data["athlete"]["position"]):
			return false
	return _valid_result(result, data["athlete"]["position"], legacy)


func _valid_tournament(data: Dictionary) -> bool:
	var schedule: Variant = data.get("tournament")
	if schedule is not Dictionary or not _integer(schedule.get("day"), 0, 7) \
			or not _integer(schedule.get("previous_games"), 0, int(data["progress"]["games"])):
		return false
	var day := int(schedule["day"])
	var stage: String = data["stage"]
	var matches: Variant = schedule.get("matches")
	var training: Variant = schedule.get("training_days")
	var choices: Variant = schedule.get("choices")
	if matches is not Dictionary or training is not Dictionary or choices is not Dictionary:
		return false
	if stage in ["training", "training_result"]:
		if not Tournament.TRAINING_NEXT.has(day) or (stage == "training_result") != training.has(str(day)):
			return false
	elif stage == "draft_wait" or stage in Draft.STAGES:
		if day != 7 or not choices.has("closing"):
			return false
	elif day not in Tournament.MATCH_DAYS:
		return false
	var recorded := 0
	var last := {}
	for match_day in Tournament.MATCH_DAYS:
		var key := str(match_day)
		if match_day < day or (match_day == day and stage == "complete"):
			var result: Variant = matches.get(key)
			if result is not Dictionary or result.get("legacy") is not bool \
					or not _valid_result(result, data["athlete"]["position"], result["legacy"]):
				return false
			last = result
			recorded += 1
		elif matches.has(key):
			return false
	if recorded != matches.size() or recorded + int(schedule["previous_games"]) != int(data["progress"]["games"]):
		return false
	if recorded > 0 and last.get("fixture") != data["result"]["fixture"]:
		return false
	for key in training:
		if key not in ["0", "2", "4", "5"] or int(key) > day or training[key] is not Dictionary:
			return false
	if day >= 5 and not training.has("4") or day >= 6 and not training.has("5"):
		return false
	var availability := {"joker": 1, "phantom": 3, "encore": 4, "closing": 6}
	for scene in choices:
		if not availability.has(scene) or availability[scene] > day \
				or not Tournament.settings()["scenes"][scene]["choices"].has(choices[scene]):
			return false
	if day >= 5 and not choices.has("encore"):
		return false
	if recorded == 3:
		var report: Variant = schedule.get("evaluation")
		return report is Dictionary and report.get("recorded_games") == 3 and report.get("tag") in Tournament.TAGS \
			and _integer(report.get("chances"), 0, 30000) and _integer(report.get("denominator"), 0, int(report["chances"])) \
			and _integer(report.get("success"), 0, int(report["denominator"]))
	return not schedule.has("evaluation")


func _valid_draft(data: Dictionary) -> bool:
	var draft: Variant = data.get("draft")
	if draft is not Dictionary or not Draft.valid_rules(draft.get("rules")) or draft.get("seed") != data["seed"] \
			or not _integer(draft.get("day"), 7, Growth.MAX_TOTAL) or not _integer(draft.get("attempt"), 0, Growth.MAX_TOTAL):
		return false
	var trials: Variant = draft.get("attempts")
	var offers: Variant = draft.get("offers")
	var attempt := int(draft["attempt"])
	if trials is not Dictionary or trials.size() != attempt or offers is not Dictionary:
		return false
	var position: String = data["athlete"]["position"]
	var rule: Dictionary = draft["rules"]
	var report := Draft.assessment(data["tournament"]["matches"], position)
	var selected := Draft.qualifies(report, rule, position, "draft")
	var club := Draft.choose_club(rule, position, int(draft["seed"]), 0) if selected else ""
	if draft.get("event_id") != data["athlete"]["id"] + ":draft:ep07" \
			or draft.get("outcome") != ("selected" if selected else "undrafted") \
			or draft.get("selected_club") != club or not _same_fields(draft.get("assessment"), report):
		return false

	var day := 7
	var stage: String = data["stage"]
	var handled_offers := 0
	var match_ids := {}
	for match_result in data["tournament"]["matches"].values():
		match_ids[match_result["match_id"]] = true
	for index in range(attempt + 1):
		var key := str(index)
		var has_offer := selected
		if index > 0:
			day += int(rule["tryout_wait_days"])
			club = Draft.choose_club(rule, position, int(draft["seed"]), index)
			var trial: Variant = trials.get(key)
			if trial is not Dictionary or trial.get("day") != day or trial.get("club_id") != club:
				return false
			if index == attempt and stage == "tryout_ready":
				return draft["day"] == day and not trial.has("receipt") and not trial.has("assessment") \
					and offers.size() == handled_offers and _no_contract(draft)
			var receipt: Variant = trial.get("receipt")
			if not _valid_result(receipt, position, false) or receipt.get("fixture") != _tryout_key(data, index) \
					or receipt.get("legacy") != false or match_ids.has(receipt["match_id"]):
				return false
			match_ids[receipt["match_id"]] = true
			report = Draft.assessment({"trial": receipt}, position)
			if not _same_fields(trial.get("assessment"), report):
				return false
			has_offer = Draft.qualifies(report, rule, position, "tryout")
		if has_offer:
			handled_offers += 1
			var expected := Draft.offer(data["athlete"]["id"], club, "draft" if index == 0 else "tryout", index, day, rule)
			var proposal: Variant = offers.get(key)
			if proposal is not Dictionary:
				return false
			for field in expected:
				if field != "status" and proposal.get(field) != expected[field]:
					return false
			var decision: Variant = proposal.get("resolved_day")
			match proposal.get("status"):
				"open":
					return index == attempt and stage == "draft_result" and not proposal.has("resolved_day") \
						and draft["day"] >= day and draft["day"] < expected["expires_day"] \
						and offers.size() == handled_offers and _no_contract(draft)
				"accepted":
					return index == attempt and _integer(decision, day, int(expected["expires_day"]) - 1) \
						and draft["day"] == decision and offers.size() == handled_offers \
						and _valid_contract(data, expected, int(decision))
				"rejected":
					if not _integer(decision, day, int(expected["expires_day"]) - 1):
						return false
				"expired":
					if decision != expected["expires_day"]:
						return false
				_:
					return false
			day = int(decision)
	return stage == "draft_retry" and draft["day"] == day and offers.size() == handled_offers and _no_contract(draft)


func _same_fields(value: Variant, expected: Dictionary) -> bool:
	if value is not Dictionary or value.size() != expected.size():
		return false
	for key in expected:
		if value.get(key) != expected[key]:
			return false
	return true


func _no_contract(draft: Dictionary) -> bool:
	return not draft.has("contract") and not draft.has("membership") and not draft.has("signing_payment") \
		and not draft.has("welcome_page")


func _valid_contract(data: Dictionary, proposal: Dictionary, day: int) -> bool:
	var draft: Dictionary = data["draft"]
	var athlete: Dictionary = data["athlete"]
	var agreement := Draft.contract(proposal, day)
	if not _same_fields(draft.get("contract"), agreement) \
			or not _same_fields(draft.get("signing_payment"), Draft.payment_reservation(agreement)) \
			or not _same_fields(draft.get("membership"), {"contract_id": agreement["id"], "club_id": agreement["club_id"],
				"athlete_id": athlete["id"], "jersey": athlete["number"]}):
		return false
	match data["stage"]:
		"contract_signed": return not draft.has("welcome_page")
		"pro_welcome": return _integer(draft.get("welcome_page"), 0, 2)
		"pro_home": return draft.get("welcome_page") == 3
	return false


func _valid_pro(data: Dictionary) -> bool:
	var pro: Variant = data["pro"]
	if pro is not Dictionary or not Pro.valid_rules(pro.get("rules")) \
			or not _integer(pro.get("cycle"), 0, Growth.MAX_TOTAL) \
			or not _integer(pro.get("prep"), 0, int(pro["rules"]["prep_days"])) \
			or pro.get("start_day") != data["draft"]["day"] or pro.get("roster") not in Pro.ROSTERS \
			or not _integer(pro.get("condition"), 0, 100) or not _integer(pro.get("training_xp"), 0, Growth.MAX_TOTAL) \
			or not _integer(pro.get("poor_reviews"), 0, int(pro["rules"]["demotion_reviews"]) - 1):
		return false
	var cycle := int(pro["cycle"])
	var span := int(pro["rules"]["prep_days"]) + 1
	var start := int(pro["start_day"])
	var day := start + cycle * span + int(pro["prep"])
	var position: String = data["athlete"]["position"]
	if pro.get("day") != day or (pro.get("plan") != "" and pro.get("plan") not in Pro.PLANS) \
			or (pro.get("plan") == "" and day != start):
		return false
	var skills: Variant = pro.get("skills")
	if skills is not Dictionary or skills.size() != 3:
		return false
	for key in Setup.skill_keys(position):
		if not _integer(skills.get(key), int(data["skills"][key]), 100):
			return false
	if not _valid_pro_training(pro, position, day, start) or not _valid_pro_book(pro, cycle, position):
		return false
	if not _valid_pro_events(data, day, start + span):
		return false
	var recent: Variant = pro.get("recent")
	if recent is not Array or recent.size() != mini(cycle, Pro.RECENT_LIMIT):
		return false
	var athlete_id: String = data["athlete"]["id"]
	var ids := {}
	for index in recent.size():
		var row: Variant = recent[index]
		var round_index: int = cycle - recent.size() + index
		if not _valid_pro_game(row, position, athlete_id, round_index, start, span) or ids.has(row["match_id"]):
			return false
		ids[row["match_id"]] = true
	var review: Variant = pro.get("review")
	if review is not Dictionary:
		return false
	if cycle == 0:
		return review.is_empty() and pro["roster"] == Pro.initial_roster(data, pro["rules"]) and pro["debut"].is_empty()
	var last: Dictionary = recent.back()
	if review.get("fixture") != last["fixture"] or review.get("day") != last["day"] \
			or review.get("before") != last["roster"] or review.get("after") != pro["roster"] \
			or review.get("reason") not in Pro.REASONS or not _integer(review.get("sample"), 0, 120000) \
			or not _integer(review.get("success"), 0, int(review["sample"])) \
			or review.get("competitor") is not String or review["competitor"].is_empty() \
			or not _integer(review.get("skill"), 1, 100) or not _integer(review.get("competitor_skill"), 1, 100) \
			or not _integer(review.get("condition"), 0, 100):
		return false
	var debut: Dictionary = pro["debut"]
	if debut.is_empty():
		return pro["book"]["first_team"]["appearances"] == 0
	var first: Variant = debut.get("game")
	if first is not Dictionary or not _integer(first.get("day"), start, day - 1):
		return false
	var first_cycle := floori(float(first["day"] - start) / span)
	return _valid_pro_game(first, position, athlete_id, first_cycle, start, span) \
		and first["competition"] == "first_team" and first["appeared"] and debut.get("seen") is bool \
		and debut.get("id") == first["fixture"] + ":debut" and pro["book"]["first_team"]["appearances"] > 0


func _valid_pro_training(pro: Dictionary, position: String, day: int, start: int) -> bool:
	var summary: Variant = pro.get("training")
	if summary is not Dictionary:
		return false
	if day == start:
		return summary.is_empty() and pro["training_xp"] == 0
	var action: Variant = summary.get("action")
	var deltas: Variant = summary.get("skills")
	if action not in Setup.skill_keys(position) + ["rest", "balanced_training"] \
			or deltas is not Dictionary or not _integer(summary.get("day"), start, day - 1) \
			or not _integer(summary.get("condition_before"), 0, 100) or summary.get("condition_after") != pro["condition"] \
			or not _integer(summary.get("xp"), 0, int(pro["training_xp"])):
		return false
	for key in deltas:
		if not pro["skills"].has(key) or not _integer(deltas[key], 0, int(pro["skills"][key])):
			return false
	return _valid_pro_log(pro, position, day, start)


## PB-UI-009: the optional training log; saves made before it have no "log" key.
func _valid_pro_log(pro: Dictionary, position: String, day: int, start: int) -> bool:
	if not pro.has("log"):
		return true
	var log: Variant = pro["log"]
	if log is not Array or log.size() > Pro.LOG_LIMIT:
		return false
	var previous := start - 1
	for entry in log:
		if entry is not Dictionary or entry.size() != 5 or not _integer(entry.get("day"), previous + 1, day - 1) \
				or entry.get("action") not in Setup.skill_keys(position) + ["rest", "balanced_training"] \
				or not _integer(entry.get("mean"), 0, 100) or not _integer(entry.get("condition"), 0, 100) \
				or not _integer(entry.get("xp"), 0, int(pro["training_xp"])):
			return false
		previous = int(entry["day"])
	return true


func _valid_pro_book(pro: Dictionary, cycle: int, position: String) -> bool:
	var book: Variant = pro.get("book")
	if book is not Dictionary:
		return false
	var games := 0
	for competition in Pro.KINDS:
		var entry: Variant = book.get(competition)
		if entry is not Dictionary or not _integer(entry.get("games"), 0, cycle) \
				or not _integer(entry.get("appearances"), 0, int(entry["games"])) \
				or entry.get("covered_games") != entry["games"] or not _integer(entry.get("match_xp"), 0, Growth.MAX_TOTAL):
			return false
		var totals: Variant = entry.get("totals")
		if totals is not Dictionary:
			return false
		for key in RECORD_KEYS:
			if not _integer(totals.get(key), 0, Growth.MAX_TOTAL):
				return false
		var chances: Variant = totals["batters_faced" if position == "SP" else "at_bats"]
		if entry.get("covered_hits") != totals["hits"] or totals["hits"] > totals["at_bats"] or totals["strikeouts"] > chances:
			return false
		games += int(entry["games"])
	return games == cycle


func _valid_pro_events(data: Dictionary, day: int, first_evaluation: int) -> bool:
	var pro: Dictionary = data["pro"]
	if pro.get("debut") is not Dictionary:
		return false
	for key in ["teamwork", "encounter"]:
		var event: Variant = pro.get(key)
		if event is not Dictionary:
			return false
		if event.is_empty():
			continue
		if event.get("choice") not in Pro.RESPONSES or not _integer(event.get("day"), first_evaluation, day):
			return false
		if key == "encounter":
			var span := int(pro["rules"]["prep_days"]) + 1
			if event.get("id") != data["athlete"]["id"] + ":rookie-workshop" or event.get("speaker") != Pro.MENTOR \
					or event.get("attended") != true or (int(event["day"] - pro["start_day"]) % span) == span - 1:
				return false
	return true


func _valid_pro_game(row: Variant, position: String, id: String, cycle: int, start: int, span: int) -> bool:
	if not _valid_result(row, position, false) or row.get("roster") not in Pro.ROSTERS:
		return false
	var competition := "first_team" if row["roster"] == "regular" else "evaluation"
	var key := "batters_faced" if position == "SP" else "plate_appearances"
	var award: Variant = row.get("award")
	return row.get("competition") == competition and row.get("day") == start + cycle * span + span - 1 \
		and row.get("fixture") == Pro.fixture_id(id, competition, cycle) \
		and row.get("appeared") == (row["record"][key] > 0) and award is Dictionary \
		and _integer(award.get("xp"), 0, Growth.MAX_TOTAL) and _integer(award.get("skill_delta"), 0, 100) \
		and award.get("skill") in Setup.skill_keys(position)


func _valid_season(data: Dictionary) -> bool:
	var current: Variant = data["season"]
	if current is not Dictionary or not Season.valid_rules(current.get("rules")) \
			or not _integer(current.get("number"), 1, Growth.MAX_TOTAL) or current.get("ledger") is not Dictionary:
		return false
	var number := int(current["number"])
	var athlete: Dictionary = data["athlete"]
	var draft: Dictionary = data["draft"]["contract"]
	var ledger := Season.Ledger.new()
	if not ledger.restore(current["ledger"]) or current["ledger"]["season_id"] != "%s:season:%d" % [athlete["id"], number] \
			or current["ledger"]["clubs"] != Pro.LEAGUE_CLUBS \
			or ledger.progress()["scheduled"] != 20 * int(current["rules"]["round_robin_cycles"]):
		return false
	var archive: Variant = current.get("archive")
	if archive is not Array or archive.size() != number - int(not ledger.is_complete()):
		return false
	for index in archive.size():
		var snapshot: Variant = archive[index]
		var event_id := "%s:season:%d" % [athlete["id"], index + 1]
		if snapshot is not Dictionary or snapshot.get("id") != event_id or snapshot.get("number") != index + 1 \
				or snapshot.get("team") != draft["club_id"] or snapshot.get("awards") is not Dictionary \
				or snapshot["awards"].get("id") != event_id + ":awards" or snapshot.get("book") is not Dictionary \
				or snapshot.get("standings") is not Array or snapshot.get("rivals") is not Array:
			return false
	var contract: Variant = current.get("contract")
	if contract is not Dictionary or not _integer(contract.get("from"), 1, number) \
			or not _integer(contract.get("through"), number, Growth.MAX_TOTAL) or contract.get("club") != draft["club_id"] \
			or not _integer(contract.get("annual"), 0, 1000000):
		return false
	if contract["from"] == 1:
		if contract.get("id") != draft["id"] or contract["annual"] != draft["annual"] or contract["through"] != draft["years"]:
			return false
	else:
		var agreement: Variant = archive[int(contract["from"]) - 2].get("renewal")
		if agreement is not Dictionary or agreement.get("status") != "accepted":
			return false
		for key in ["id", "from", "through", "annual", "club"]:
			if contract.get(key) != agreement.get(key):
				return false
	var opening: Variant = current.get("opening_book")
	var skills: Variant = current.get("opening_skills")
	if opening is not Dictionary or skills is not Dictionary or current.get("previous_appearances") is not Dictionary:
		return false
	for key in data["pro"]["skills"]:
		if not _integer(skills.get(key), 1, int(data["pro"]["skills"][key])):
			return false
	for mode in Pro.KINDS:
		var start: Variant = opening.get(mode)
		var total: Dictionary = data["pro"]["book"][mode]
		if start is not Dictionary or start.get("totals") is not Dictionary:
			return false
		for key in ["games", "appearances", "match_xp"]:
			if not _integer(start.get(key), 0, int(total[key])):
				return false
		for key in total["totals"]:
			if not _integer(start["totals"].get(key), 0, int(total["totals"][key])):
				return false
	if not _valid_season_records(current, data, ledger):
		return false
	if current.get("rival_choice") not in [""] + Season.RIVAL_CHOICES or current.get("goal") not in [""] + Season.GOALS:
		return false
	var offer: Variant = current.get("offer")
	var retry: Variant = current.get("retry")
	if offer is not Dictionary or retry is not Dictionary:
		return false
	if not ledger.is_complete():
		return offer.is_empty() and retry.is_empty()
	var expected := Season.summarize(data, current, ledger)
	var saved: Dictionary = archive.back()
	# Compare recomputed snapshots with the same JSON numeric types used on disk.
	for key in ["book", "standings", "rivals", "awards", "contract"]:
		if JSON.stringify(JSON.parse_string(JSON.stringify(saved.get(key)))) != \
				JSON.stringify(JSON.parse_string(JSON.stringify(expected[key]))):
			return false
	if contract["through"] > number:
		return offer.is_empty() and retry.is_empty()
	if offer.get("status") not in ["open", "accepted", "declined", "failed"] or not _integer(offer.get("attempt"), 0, Growth.MAX_TOTAL):
		return false
	var candidate := Season.salary_offer(current, expected, athlete["id"], athlete["position"] != "SP", int(offer["attempt"]))
	for key in ["id", "from", "through", "club", "annual"]:
		if offer.get(key) != candidate[key]:
			return false
	if retry.is_empty():
		return offer["attempt"] == 0
	var results: Variant = retry.get("results")
	if not _integer(retry.get("attempt"), 1, Growth.MAX_TOTAL) or retry.get("ready") is not bool \
			or results is not Dictionary or results.size() != int(retry["attempt"]) - int(retry["ready"]):
		return false
	var used := {}
	for index in results.size():
		var row: Variant = results.get(str(index + 1))
		var fixture := "%s:renewal-trial:%d:%d" % [athlete["id"], number, index + 1]
		if not _valid_result(row, athlete["position"], false) or row.get("fixture") != fixture or used.has(row["match_id"]):
			return false
		used[row["match_id"]] = true
	return true


func _valid_season_records(current: Dictionary, data: Dictionary, ledger: Season.Ledger) -> bool:
	var pro: Dictionary = data["pro"]
	var year := Season.year_book(pro["book"], current["opening_book"])
	var signed: String = current["contract"]["club"]
	var club_games := 0
	for row in ledger.standings():
		if row["club_id"] == signed:
			club_games = int(row["games"])
			break
	if club_games != int(year["evaluation"]["games"] + year["first_team"]["games"]):
		return false
	var athlete: String = data["athlete"]["id"]
	var official: Dictionary = {}
	var official_games := 0
	for row in ledger.player_records():
		if row["club_id"] == signed and row["player_id"] == athlete:
			official = row["stats"]
			official_games = int(row["games"])
			break
	if official_games != year["first_team"]["games"]:
		return false
	for key in RECORD_KEYS:
		if official.get(key, 0) != year["first_team"]["totals"][key]:
			return false
	return true


func _valid_athlete(player: Dictionary) -> bool:
	var name_value: Variant = player.get("name")
	if name_value is not String or name_value != name_value.strip_edges() or name_value.length() < 2 \
			or name_value.length() > 12:
		return false
	for glyph in name_value:
		var code: int = glyph.unicode_at(0)
		if not (code == 32 or (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
				or (code >= 0xac00 and code <= 0xd7a3)):
			return false
	return Setup.POSITIONS.has(player.get("position")) and Setup.APPEARANCES.has(player.get("appearance")) \
		and Setup.BACKGROUNDS.has(player.get("background")) and Setup.GOALS.has(player.get("goal")) \
		and player.get("talent") in Setup.talents(player["position"]) and player.get("throws") == "R" \
		and player.get("bats") == "R" and _integer(player.get("number"), 0, 99)


func _valid_result(receipt: Variant, position: String, legacy: bool) -> bool:
	if receipt is not Dictionary or receipt.get("match_id") is not String or str(receipt["match_id"]).length() != 32 \
			or not _integer(receipt.get("runs_for"), 0, 10000) or not _integer(receipt.get("runs_against"), 0, 10000):
		return false
	var outcome := "DRAW" if receipt["runs_for"] == receipt["runs_against"] else (
		"WIN" if receipt["runs_for"] > receipt["runs_against"] else "LOSS")
	var record: Variant = receipt.get("record")
	if receipt.get("result") != outcome or record is not Dictionary:
		return false
	for key in Growth.LEGACY_KEYS if legacy else RECORD_KEYS:
		if not _integer(record.get(key), 0, 10000):
			return false
	if position == "SP":
		return record["outs_recorded"] <= record["batters_faced"] and (
			legacy or record["home_runs_allowed"] <= record["hits_allowed"]
			and record["hits_allowed"] + record["outs_recorded"] <= record["batters_faced"])
	return record["home_runs"] <= record["hits"] and (
		record["hits"] <= record["plate_appearances"] if legacy else (
			record["hits"] <= record["at_bats"] and record["at_bats"] + record["walks"] == record["plate_appearances"]))


func _integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and value >= minimum and value <= maximum and value == floor(value)


func _future_version(data: Dictionary) -> bool:
	var version: Variant = data.get("version")
	return (version is int or version is float) and version > VERSION


func _fail(message: String) -> bool:
	status = message
	return false
