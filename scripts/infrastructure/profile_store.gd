extends RefCounted
## Owns the live profile and the only write path for a user's save files.

const Codec = preload("res://scripts/infrastructure/profile_codec.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Club = preload("res://scripts/domain/club.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")
const DEFAULT_DIRECTORY := "user://profile"

var club: Club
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
	if club == null:
		return false
	var candidate := _data.duplicate(true)
	candidate["club"] = Codec.encode_club(club)
	candidate["last_access_at"] = maxi(int(candidate["last_access_at"]), _last_access_pending)
	candidate["saved_at"] = maxi(_now(), maxi(int(candidate["last_access_at"]), int(candidate["saved_at"])))
	var stats: Dictionary = candidate["matches"]
	for id in _pending:
		if stats["applied_ids"].has(id):
			continue
		var result: Dictionary = _pending[id]
		stats["applied_ids"][id] = true
		stats["completed"] += 1
		stats[Codec.RESULT_KEYS[result["result"]]] += 1
		stats["runs_for"] += result["runs_for"]
		stats["runs_against"] += result["runs_against"]
		stats["recent"].push_front(result.duplicate(true))
		if stats["recent"].size() > Codec.HISTORY_LIMIT:
			stats["recent"].pop_back()
	if not _persist(candidate, false):
		return false
	_data = candidate
	_pending.clear()
	_dirty = false
	_last_access_pending = 0
	status = "Save successful."
	return true


func record_result(result: Dictionary) -> bool:
	if club == null or not Codec.valid_result(result):
		return _fail("Invalid completed match.")
	var id: String = result["match_id"]
	if _data["matches"]["applied_ids"].has(id):
		return true
	if _pending.has(id) and _pending[id] != result:
		return _fail("Conflicting result for the same match.")
	_pending[id] = result.duplicate(true)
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
