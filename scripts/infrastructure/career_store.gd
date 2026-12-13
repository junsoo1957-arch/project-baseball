extends RefCounted
## Owns the review-only checkpoint file. Director/manager profile calls never enter this store.

const Setup = preload("res://scripts/services/career_setup.gd")
const Tournament = preload("res://scripts/domain/career_tournament.gd")
const Growth = preload("res://scripts/domain/career_growth.gd")
const DEFAULT_DIRECTORY := "user://career-001-review"
const VERSION := 3
const FILE := "career-review.json"
const RECORD_KEYS := Growth.RECORD_KEYS
var status := ""
var blocked := false
var _directory: String
var _data: Dictionary = {}
var _persisted: Dictionary = {}


func _init(directory := DEFAULT_DIRECTORY) -> void:
	_directory = directory


func state() -> Dictionary:
	return _data.duplicate(true)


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
	if not _data.has("athlete"):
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
	if _data.get("stage") != "match_ready" or not pending_dialogue().is_empty():
		return ""
	return _fixture_key(int(_data["progress"]["games"]) + 1)


func fixture_seed() -> int:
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


func _path(name: String) -> String:
	return _directory.path_join(name)


func _save(next: Dictionary) -> bool:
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
	if version != 1 and version != 2 and version != VERSION:
		return false
	var stage: Variant = data.get("stage")
	if stage == "opening":
		return _integer(data.get("opening_page"), 0, 3) and not data.has("athlete")
	if data.get("opening") not in ["skipped", "viewed"]:
		return false
	if stage == "creation":
		return not data.has("athlete")
	if stage not in ["training", "training_result", "match_ready", "complete", "draft_wait"] or (stage == "draft_wait" and version != VERSION):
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
	return _valid_progress(data) and (version == 2 or _valid_tournament(data))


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
	elif stage == "draft_wait":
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
