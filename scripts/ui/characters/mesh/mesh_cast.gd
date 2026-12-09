extends RefCounted
## PB-INTEGRATION-007: who the 2.5D mesh rig draws in direct batting and practice, from
## data/characters/mesh_characters.json (display only; nothing here touches the judge or the records).
##   batter: the player's stage skin (character_skins.json, original player id) mapped to a mesh skin, else default.
##   pitcher: a look picked from the original player id (stable for that pitcher) and an optional signature motion.
## Rig and motion files are read once and shared (the drivers copy what they change).

const DATA := "res://data/characters/mesh_characters.json"
const Skins := preload("res://scripts/ui/characters/character_skins.gd")

static var _data: Dictionary = {}
static var _files: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	return _data


static func json(path: String) -> Dictionary:
	if not _files.has(path):
		_files[path] = JSON.parse_string(FileAccess.get_file_as_string(path))
	return _files[path]


## Mesh skin of the batter for an original player id ("" or an unknown id gives the default).
static func batter_skin(player_id: String) -> String:
	var info: Dictionary = data()["batter"]
	for skin in Skins.chain(Skins.stage_skin(player_id, "batter")):
		if info["skins"].has(skin):
			return info["skins"][skin]
	return info["default"]


## Pitcher look for an original player id: the same id always gets the same look.
static func pitcher_look(player_id: String) -> String:
	var looks: Array = data()["pitcher"]["looks"]
	return looks[0] if player_id.is_empty() else looks[absi(player_id.hash()) % looks.size()]


## Motion file of a pitcher: its signature motion, else the common pitch.
static func pitcher_motion(player_id: String) -> String:
	var info: Dictionary = data()["pitcher"]
	return info["motions"].get(player_id, info["motion"])


## Errors in a mesh characters file (empty when usable).
static func validate(source: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	if int(source.get("schema_version", 0)) != 1:
		errors.append("schema_version must be 1")
		return errors
	for role in ["batter", "pitcher"]:
		var info: Dictionary = source.get(role, {})
		for key in ["rig", "motion"]:
			if not FileAccess.file_exists(str(info.get(key, ""))):
				errors.append("%s %s %s is missing" % [role, key, info.get(key)])
		var skins: Array = info.get("looks", [])
		if role == "batter":
			skins = [info.get("default", "")] + info.get("skins", {}).values()
		if skins.is_empty():
			errors.append("%s needs at least one skin" % role)
		for skin in skins:
			if not FileAccess.file_exists(str(info.get("skins_dir", "")) + str(skin) + "/skin.json"):
				errors.append("%s skin %s is missing" % [role, skin])
		if float(info.get("units", 0.0)) <= 0.0:
			errors.append("%s units must be positive" % role)
	for player in source.get("pitcher", {}).get("motions", {}):
		if not FileAccess.file_exists(str(source["pitcher"]["motions"][player])):
			errors.append("pitcher motion of %s is missing" % player)
	return errors
