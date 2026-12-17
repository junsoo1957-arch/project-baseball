extends Node

const LOCALE := "res://data/ui/ko.json"
const SETTINGS := "user://presentation.cfg"
const Click = preload("res://assets/audio/bat_contact.wav")
const SoundEvents = preload("res://scripts/ui/sound_events.gd")
const TouchScroll = preload("res://scripts/ui/touch_scroll.gd")
const Haptics = preload("res://scripts/ui/haptic_feedback.gd")
const HAPTICS := "res://data/ui/haptic_feedback.json"
const BAT_IMPACTS := {"contact": .20, "good": .27, "hit": .35, "perfect": .51, "home_run": .61}
const SoundBank := {
	"swing": [150.0, 0.08, -45.0], "miss": [225.0, 0.11, -150.0],
	"hit": [545.0, 0.13, 125.0], "contact": [440.0, 0.09, -180.0],
	"good": [620.0, 0.14, 160.0], "perfect": [860.0, 0.24, 210.0],
	"home_run": [355.0, 0.70, 115.0], "pack": [310.0, 0.20, 580.0],
	"rare": [880.0, 0.42, 50.0], "level": [660.0, 0.25, 340.0],
	"reward": [510.0, 0.22, 290.0], "flip": [640.0, 0.06, 1400.0],
	"epic": [523.0, 0.6, 240.0], "signature": [392.0, 0.95, 300.0]
}
var options := {"sound": true, "vibration": true, "shake": true, "effects": true}
## PB-GAMEPLAY-002-R1: Vibration strength, 0 off, 1 weak, 2 normal, 3 strong. options["vibration"] stays the on/off
## of it (true when the level is above 0), so every older reader and the Build 26/27 settings file keep working.
## Stored as "vibration_level" next to the old "vibration" flag; a file without it (Build 27 and before) reads ON as
## normal and OFF as off.
var vibration_level := 2
const VIBRATION_LEVELS := ["off", "weak", "normal", "strong"]
const DEFAULT_VIBRATION_LEVEL := 2
var _audio: AudioStreamPlayer
## PB-ART-004-R1: players for sound files from data/audio/sound_events.json, by channel.
var _voices: Dictionary = {}
var _loops: Dictionary = {}
var _streams: Dictionary = {}
var _copy: Dictionary = {}
## PB-INTEGRATION-007: batting-result haptics (direct batting and practice; never auto matches).
var haptics: Haptics


func _ready() -> void:
	var phrase_file: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOCALE))
	if phrase_file is Dictionary:
		_copy = phrase_file
		var dictionary := Translation.new()
		dictionary.locale = "ko"
		for key in _copy:
			dictionary.add_message(key, _copy[key])
		TranslationServer.add_translation(dictionary)
	if DisplayServer.get_name() != "headless" or OS.has_feature("android"):
		TranslationServer.set_locale("ko")
	else:
		TranslationServer.set_locale("en")
	load_options()
	haptics = Haptics.new()
	haptics.name = "Haptics"
	haptics.configure(JSON.parse_string(FileAccess.get_file_as_string(HAPTICS)))
	add_child(haptics)
	_audio = AudioStreamPlayer.new()
	_audio.volume_db = -11.0
	add_child(_audio)
	get_tree().node_added.connect(_attach_click)


func load_options() -> void:
	var config := ConfigFile.new()
	config.load(SETTINGS)
	for key in options:
		var value: Variant = config.get_value("presentation", key, true)
		options[key] = value if value is bool else true
	var level: Variant = config.get_value("presentation", "vibration_level") \
		if config.has_section_key("presentation", "vibration_level") else null
	if not options["vibration"]:
		vibration_level = 0
	elif level is int and int(level) >= 1 and int(level) <= 3:
		vibration_level = int(level)
	else:
		vibration_level = DEFAULT_VIBRATION_LEVEL


func save_option(key: String, value: bool) -> bool:
	if not options.has(key):
		return false
	var level := vibration_level
	if key == "vibration":
		level = (vibration_level if vibration_level > 0 else DEFAULT_VIBRATION_LEVEL) if value else 0
	if not _write_options(key, value, level):
		return false
	options[key] = value
	if key == "vibration":
		vibration_level = level
	if key == "sound" and not value:
		_audio.stop()
		stop_loops()
	return true


static func phrase(key: String) -> String:
	return str(TranslationServer.translate(key))


static func status(message: String) -> String:
	var translated := phrase(message)
	if translated != message or not TranslationServer.get_locale().begins_with("ko") or message.is_empty():
		return translated
	return "작업을 완료하지 못했습니다. 저장 데이터 화면에서 상태를 확인해 주세요."


func _attach_click(node: Node) -> void:
	if node is BaseButton and not node.has_meta(&"manual_click_sound"):
		var click := play.bind("click")
		if not node.pressed.is_connected(click):
			node.pressed.connect(click)
	elif node is ScrollContainer:
		# PB-UI-007: every list scrolls by touch drag with inertia (scripts/ui/touch_scroll.gd).
		TouchScroll.attach.call_deferred(node)


func play(cue: String) -> void:
	if not options["sound"] or DisplayServer.get_name() == "headless":
		return
	# PB-ART-004-R1: a cue with sound files (or muted) in the event table no longer uses the synthesizer.
	var event := SoundEvents.resolve(cue, randi())
	if SoundEvents.entry(cue).get("mute", false):
		return
	if not event.is_empty() and not event["path"].is_empty():
		_play_file(event)
		return
	if cue == "click":
		if _audio.playing:
			return
		_audio.stream = Click
	else:
		if not _streams.has(cue):
			_streams[cue] = _synth(cue)
		_audio.stream = _streams[cue]
	_audio.play()


## PB-ART-004-R1 named match sound (bat_contact, mitt_catch, crowd_roar, bgm_match...). Plays the event's file,
## else its synthesized fallback cue, else nothing. Loop channels (bgm, ambience) keep one stream running.
func play_event(name: String) -> void:
	if not options["sound"] or DisplayServer.get_name() == "headless":
		return
	var event := SoundEvents.resolve(name, randi())
	if event.is_empty():
		return
	if not event["path"].is_empty():
		_play_file(event)
	elif not event["loop"] and (SoundBank.has(event["fallback"]) or event["fallback"] == "click"):
		play(event["fallback"])


func stop_loop(channel: String) -> void:
	if _loops.has(channel):
		_loops[channel].stop()


func stop_loops() -> void:
	for channel in _loops:
		_loops[channel].stop()


func _play_file(event: Dictionary) -> void:
	var stream := SoundEvents.stream(event["path"])
	if stream == null:
		return
	var channel: String = event["channel"]
	var player: AudioStreamPlayer
	if event["loop"]:
		if not _loops.has(channel):
			_loops[channel] = AudioStreamPlayer.new()
			add_child(_loops[channel])
		player = _loops[channel]
		if player.playing and player.stream == stream:
			return
	else:
		var pool: Array = _voices.get(channel, [])
		if pool.is_empty():
			for index in maxi(1, int(SoundEvents.channel(channel).get("voices", 2))):
				var voice := AudioStreamPlayer.new()
				add_child(voice)
				pool.append(voice)
			_voices[channel] = pool
		player = pool[0]
		for voice in pool:
			if not voice.playing:
				player = voice
				break
	player.stream = stream
	player.bus = event["bus"]
	player.volume_db = event["volume_db"]
	player.pitch_scale = 1.0 + randf_range(-1.0, 1.0) * float(event["pitch_jitter"])
	player.play()


## PB-GAMEPLAY-002-R1: sets the Vibration level (0 off .. 3 strong) and saves it with the on/off flag.
func save_vibration_level(level: int) -> bool:
	level = clampi(level, 0, 3)
	if not _write_options("vibration", level > 0, level):
		return false
	options["vibration"] = level > 0
	vibration_level = level
	return true


func _write_options(key: String, value: bool, level: int) -> bool:
	var config := ConfigFile.new()
	for id in options:
		config.set_value("presentation", id, value if id == key else options[id])
	config.set_value("presentation", "vibration_level", level)
	return config.save(SETTINGS) == OK


func vibrate(duration: int = 25) -> void:
	if options["vibration"] and vibration_level > 0 and OS.has_feature("android"):
		Input.vibrate_handheld(roundi(duration * [0.0, 0.7, 1.0, 1.4][vibration_level]), 0.38)


## PB-INTEGRATION-007: the haptic feedback of a decided batting result (whiff, foul, hit, perfect, homerun,
## signature) on a screen (direct, practice or auto). Off when the player turned Vibration off or the screen's
## context is off (auto matches); one play per event id. Returns the pulses queued.
func haptic(result: String, context: String, event_id: String = "") -> int:
	if haptics == null:
		return 0
	haptics.enabled = bool(options["vibration"])
	# On with no level stored yet (an older caller set only the flag) plays at the default level.
	haptics.level = VIBRATION_LEVELS[(vibration_level if vibration_level > 0 else DEFAULT_VIBRATION_LEVEL)
		if options["vibration"] else 0]
	haptics.set_context(context)
	return haptics.play(result, event_id)


func _synth(cue: String) -> AudioStreamWAV:
	var profile: Array = SoundBank[cue]
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 16000
	var size := int(stream.mix_rate * float(profile[1]))
	var pcm := PackedByteArray()
	pcm.resize(size * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = cue.hash()
	var crack := float(BAT_IMPACTS.get(cue, 0.0))
	for sample in size:
		var t := float(sample) / stream.mix_rate
		var unit := float(sample) / size
		var wave := sin(TAU * (float(profile[0]) * t + float(profile[2]) * t * t))
		var noise := rng.randf_range(-1.0, 1.0)
		var tone := noise * 0.6 + wave * 0.22 if cue == "home_run" else wave * 0.53 + noise * 0.19
		var envelope := minf(unit * 70.0, 1.0) * pow(1.0 - unit, 2.5)
		# A short broadband attack over the existing result cue. Keep it
		# synchronous with the spark, and leave the haptic event untouched.
		var attack := crack * maxf(0.0, 1.0 - t / .030) * (noise * .76 + sin(TAU * 1510.0 * t) * .24)
		if cue == "home_run" or cue == "perfect":
			var ring := 0.16 if cue == "home_run" else 0.10
			attack += ring * sin(TAU * (180.0 * t - 290.0 * t * t)) * exp(-28.0 * t)
		pcm.encode_s16(sample * 2, clampi(int(22000.0 * (envelope * tone + attack)), -32768, 32767))
	stream.data = pcm
	return stream


static func current() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node("Presentation")


static func safe_insets(viewport: Viewport) -> Vector4:
	if not OS.has_feature("android"):
		return Vector4.ZERO
	var logical := viewport.get_visible_rect()
	var pixels := Rect2(DisplayServer.get_display_safe_area())
	return insets_for_rect(logical, viewport.get_screen_transform().affine_inverse() * pixels)


static func insets_for_rect(logical: Rect2, physical_in_canvas: Rect2) -> Vector4:
	var safe := logical.intersection(physical_in_canvas)
	if not safe.has_area():
		return Vector4.ZERO
	return Vector4(safe.position.x - logical.position.x, safe.position.y - logical.position.y,
		logical.end.x - safe.end.x, logical.end.y - safe.end.y)
