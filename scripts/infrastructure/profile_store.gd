extends RefCounted
## Owns the live profile and the only write path for a user's save files.

const Codec = preload("res://scripts/infrastructure/profile_codec.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Growth = preload("res://scripts/domain/player_growth.gd")
const Club = preload("res://scripts/domain/club.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")
const DEFAULT_DIRECTORY := "user://profile"

var club: Club
var growth: Growth
var last_training: Dictionary = {}
var _committed_awards: Dictionary = {}
var status := "Save data not loaded."
var _catalog: Catalog
var _directory: String
var _data: Dictionary = {}
var _pending: Dictionary = {}
var _dirty := false
var _last_access_pending := 0
var _backup_refresh_failed := false


func _init(catalog: Catalog, directory: String = DEFAULT_DIRECTORY) -> void:
	_catalog = catalog
	_directory = directory
	var model := Growth.new()
	if model.configure(JSON.parse_string(FileAccess.get_file_as_string(Growth.CONFIG)),
			JSON.parse_string(FileAccess.get_file_as_string(Catalog.TEST_SCHEMA))):
		growth = model


func snapshot() -> Dictionary:
	return _data.duplicate(true)


func open_profile() -> bool:
	var primary := _read(_path(false))
	var backup := _read(_path(true))
	if primary["state"] == "future" or backup["state"] == "future":
		return _fail("A newer save version exists. Files were preserved.")
	if primary["state"] == "valid":
		_adopt(primary)
		status = "Save loaded."
		return true
	if backup["state"] == "valid":
		_adopt(backup)
		if not _replace(_path(false), backup["data"]):
			status = "Backup loaded. Could not restore the main save."
		else:
			status = "Recovered from the last valid backup."
		return true
	if primary["state"] == "missing" and backup["state"] == "missing" \
			and not _exists(_path(false) + ".tmp") and not _exists(_path(true) + ".tmp"):
		return reset_profile()
	return _fail("No valid save or backup. Files were preserved.")


func reload() -> bool:
	if (_dirty or not _pending.is_empty()) and not save_now():
		return false
	return open_profile()


func visit() -> bool:
	if club == null:
		return false
	var now := _now()
	if int(_data["last_access_at"]) >= now:
		return true
	_last_access_pending = maxi(_last_access_pending, now)
	_dirty = true
	var previous_status := status
	if not save_now():
		return false
	if previous_status.begins_with("Recovered"):
		status = previous_status
	return true


func club_changed() -> bool:
	_dirty = true
	return save_now()


func flush_if_needed() -> bool:
	return save_now() if _dirty or not _pending.is_empty() else true


func save_now() -> bool:
	return _save_transaction("")


func train_card(card_id: String) -> bool:
	last_training = {}
	if club == null or growth == null or card_id.is_empty():
		return _fail("Training is unavailable.")
	return _save_transaction(card_id)


func match_awards(id: String) -> Array:
	var awards: Array = _committed_awards.get(id, [])
	return awards.duplicate(true)


func _save_transaction(training_id: String) -> bool:
	if club == null:
		return false
	var candidate := _data.duplicate(true)
	candidate["club"] = Codec.encode_club(club)
	candidate["last_access_at"] = maxi(int(candidate["last_access_at"]), _last_access_pending)
	candidate["saved_at"] = maxi(_now(), maxi(int(candidate["last_access_at"]), int(candidate["saved_at"])))
	var stats: Dictionary = candidate["matches"]
	var cards: Dictionary = {}
	for row in candidate["club"]["cards"]:
		cards[row["card_instance_id"]] = row
	var awards: Dictionary = {}
	var training: Dictionary = {}
	for id in _pending:
		if stats["applied_ids"].has(id):
			continue
		var packet: Dictionary = _pending[id]
		var result: Dictionary = packet["result"]
		var match_rewards: Array = []
		for card_id in packet["participants"]:
			if not cards.has(card_id) or growth == null:
				return _fail("Could not resolve the match experience recipients.")
			match_rewards.append(_grant_card(cards[card_id], growth.match_xp))
		awards[id] = match_rewards
		stats["applied_ids"][id] = true
		stats["completed"] += 1
		stats[Codec.RESULT_KEYS[result["result"]]] += 1
		stats["runs_for"] += result["runs_for"]
		stats["runs_against"] += result["runs_against"]
		stats["recent"].push_front(result.duplicate(true))
		if stats["recent"].size() > Codec.HISTORY_LIMIT:
			stats["recent"].pop_back()
	if not training_id.is_empty():
		if not cards.has(training_id):
			return _fail("Training requires an owned card.")
		if cards[training_id]["level"] >= growth.max_level:
			return _fail("This card is already at maximum level.")
		training = _grant_card(cards[training_id], growth.training_xp)
	if not _persist(candidate, false):
		return false
	_data = candidate
	for id in cards:
		var live := club.find_card(id)
		live.level = int(cards[id]["level"])
		live.experience = int(cards[id]["experience"])
	if not awards.is_empty():
		_committed_awards = awards
	if not training.is_empty():
		last_training = training
	_pending.clear()
	_dirty = false
	_last_access_pending = 0
	status = "Save successful."
	return true


func _grant_card(row: Dictionary, amount: int) -> Dictionary:
	var award := growth.grant(int(row["level"]), int(row["experience"]), amount)
	row["level"] = award["level"]
	row["experience"] = award["experience"]
	award["card_instance_id"] = row["card_instance_id"]
	award["name"] = _catalog.find_player(row["player_id"])["name"]
	return award


func record_result(result: Dictionary, participants: PackedStringArray = []) -> bool:
	if club == null or not Codec.valid_result(result):
		return _fail("Invalid completed match.")
	var id: String = result["match_id"]
	if _data["matches"]["applied_ids"].has(id):
		return true
	if participants.size() > 10 or (not participants.is_empty() and growth == null):
		return _fail("Invalid match experience recipients or growth settings.")
	var seen: Dictionary = {}
	for card_id in participants:
		if seen.has(card_id) or club.find_card(card_id) == null:
			return _fail("Invalid match experience recipient.")
		seen[card_id] = true
	var packet := {"result": result.duplicate(true), "participants": participants.duplicate()}
	if _pending.has(id) and _pending[id] != packet:
		return _fail("Conflicting result for the same match.")
	_pending[id] = packet
	return save_now()


func reset_profile() -> bool:
	var starter := Loader.load_club(_catalog)
	var user_id := Crypto.new().generate_random_bytes(16).hex_encode()
	if starter == null or user_id.is_empty():
		return _fail("Could not create a new profile.")
	starter.club_id = user_id + "-club"
	var now := _now()
	var data := {"schema_version": Codec.VERSION, "user_id": user_id, "created_at": now,
		"last_access_at": now, "saved_at": now, "club": Codec.encode_club(starter),
		"matches": {"completed": 0, "wins": 0, "losses": 0, "draws": 0, "runs_for": 0,
			"runs_against": 0, "recent": [], "applied_ids": {}},
		"extensions": {"currency": {}, "training": {}, "recruitment": {}, "tactics": {}, "offline": {}}}
	if not _persist(data, true):
		return false
	club = starter
	_data = data
	_pending.clear()
	_committed_awards.clear()
	last_training = {}
	_dirty = false
	_last_access_pending = 0
	status = "New save created."
	if _backup_refresh_failed:
		status = "New save created. Backup refresh failed. Use SAVE NOW to retry."
	return true


func _persist(data: Dictionary, reset: bool) -> bool:
	_backup_refresh_failed = false
	if not Codec.valid_profile(data) or Codec.decode_club(data["club"], _catalog) == null:
		return _fail("Save validation failed. Existing files were preserved.")
	var primary_path := _path(false)
	var backup_path := _path(true)
	var primary := _read(primary_path)
	var backup := _read(backup_path)
	if primary["state"] == "future" or backup["state"] == "future":
		return _fail("A newer save version exists. Files were preserved.")
	var directory := ProjectSettings.globalize_path(_directory)
	if not DirAccess.dir_exists_absolute(directory) and DirAccess.make_dir_recursive_absolute(directory) != OK:
		return _fail("Could not create the save folder.")

	var temporary := primary_path + ".tmp"
	if not _write_verified(temporary, data):
		return _fail("Could not write and verify the temporary save.")
	if reset:
		var backup_temporary := backup_path + ".tmp"
		if not _write_verified(backup_temporary, data):
			return _fail("Could not stage the reset backup. Existing files were preserved.")
		if _rename(temporary, primary_path) != OK:
			return _fail("Could not install the reset. Existing files were preserved.")
		_backup_refresh_failed = _rename(backup_temporary, backup_path) != OK
		return true

	if primary["state"] != "valid" and backup["state"] != "valid":
		if not _replace(backup_path, data):
			return _fail("Could not write the backup. Main save was preserved.")
	elif primary["state"] == "valid" and not _replace(backup_path, primary["data"]):
		return _fail("Could not refresh the backup. Main save was preserved.")
	if _rename(temporary, primary_path) != OK:
		return _fail("Could not replace the main save. Last valid data was preserved.")
	return true


func _replace(path: String, data: Dictionary) -> bool:
	var temporary := path + ".tmp"
	return _write_verified(temporary, data) and _rename(temporary, path) == OK


func _write_verified(path: String, data: Dictionary) -> bool:
	var encoded := JSON.stringify(data)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var written := file.store_string(encoded)
	file.flush()
	var write_error := file.get_error()
	file.close()
	return written and write_error == OK and FileAccess.get_file_as_string(path) == encoded \
		and _read(path)["state"] == "valid"


func _rename(from: String, to: String) -> Error:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))


func _read(path: String) -> Dictionary:
	if not _exists(path):
		return {"state": "missing"}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"state": "invalid"}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK or parser.data is not Dictionary:
		return {"state": "invalid"}
	var data: Dictionary = parser.data
	var version: Variant = data.get("schema_version")
	if (version is int or version is float) and version > Codec.VERSION and version == floor(version):
		return {"state": "future"}
	if not Codec.valid_profile(data):
		return {"state": "invalid"}
	var loaded_club := Codec.decode_club(data.get("club"), _catalog)
	return {"state": "invalid"} if loaded_club == null else {
		"state": "valid", "data": data, "club": loaded_club,
	}


func _adopt(entry: Dictionary) -> void:
	club = entry["club"]
	_data = entry["data"]
	_dirty = false
	_last_access_pending = 0


func _path(backup: bool) -> String:
	return _directory.path_join("profile.backup.json" if backup else "profile.json")


func _exists(path: String) -> bool:
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path))


func _now() -> int:
	return int(Time.get_unix_time_from_system())


func _fail(message: String) -> bool:
	status = message
	return false
