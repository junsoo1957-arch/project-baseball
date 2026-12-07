extends RefCounted
## PB-ART-004-R1 sound event table from data/audio/sound_events.json. It maps event names (bat_contact,
## mitt_catch, crowd_roar, bgm_match, and the existing synthesized cues) to audio files, so sound assets are
## added by editing data only. Presentation plays what resolve() returns.

const PATH := "res://data/audio/sound_events.json"

static var _data: Dictionary = {}
static var _streams: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data


static func entry(name: String) -> Dictionary:
	return data().get("events", {}).get(name, {})


static func channel(name: String) -> Dictionary:
	return data().get("channels", {}).get(name, {})


## What to play for an event: {"path": file or "", "fallback": synthesized cue or "", "channel", "loop",
## "volume_db", "pitch_jitter", "bus"}. pick chooses among several files (callers pass a random index).
## An unknown or muted event resolves to nothing.
static func resolve(name: String, pick := 0) -> Dictionary:
	var info := entry(name)
	if info.is_empty() or info.get("mute", false):
		return {}
	var files: Array = info.get("files", []).filter(func(path: Variant) -> bool: return ResourceLoader.exists(str(path)))
	var lane := channel(info.get("channel", "sfx"))
	var bus: String = lane.get("bus", "Master")
	if AudioServer.get_bus_index(bus) < 0:
		bus = "Master"
	return {"path": "" if files.is_empty() else str(files[posmod(pick, files.size())]),
		"fallback": info.get("fallback", ""), "channel": info.get("channel", "sfx"), "loop": lane.get("loop", false),
		"volume_db": float(info.get("volume_db", 0.0)), "pitch_jitter": float(info.get("pitch_jitter", 0.0)), "bus": bus}


static func stream(path: String) -> AudioStream:
	if path.is_empty():
		return null
	if not _streams.has(path):
		_streams[path] = load(path) as AudioStream
	return _streams[path]


static func validate(source: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	if int(source.get("schema_version", 0)) != 1:
		errors.append("schema_version must be 1")
	var channels: Dictionary = source.get("channels", {})
	for name in source.get("events", {}):
		var info: Dictionary = source["events"][name]
		if not channels.has(info.get("channel", "")):
			errors.append("event %s has an unknown channel" % name)
		if not info.get("files", []) is Array:
			errors.append("event %s files must be a list" % name)
		for path in info.get("files", []):
			if not str(path).begins_with("res://"):
				errors.append("event %s file %s must be a res:// path" % [name, path])
	return errors
