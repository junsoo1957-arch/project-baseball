extends Node

const LOCALE := "res://data/ui/ko.json"
const SETTINGS := "user://presentation.cfg"
const Click = preload("res://assets/audio/bat_contact.wav")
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
var _audio: AudioStreamPlayer
var _streams: Dictionary = {}
var _copy: Dictionary = {}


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


func save_option(key: String, value: bool) -> bool:
	if not options.has(key):
		return false
	var config := ConfigFile.new()
	for id in options:
		config.set_value("presentation", id, value if id == key else options[id])
	if config.save(SETTINGS) != OK:
		return false
	options[key] = value
	if key == "sound" and not value:
		_audio.stop()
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
		node.pressed.connect(play.bind("click"))


func play(cue: String) -> void:
	if not options["sound"] or DisplayServer.get_name() == "headless":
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


func vibrate(duration: int = 25) -> void:
	if options["vibration"] and OS.has_feature("android"):
		Input.vibrate_handheld(duration, 0.38)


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
	for sample in size:
		var t := float(sample) / stream.mix_rate
		var unit := float(sample) / size
		var wave := sin(TAU * (float(profile[0]) * t + float(profile[2]) * t * t))
		var noise := rng.randf_range(-1.0, 1.0)
		var tone := noise * 0.6 + wave * 0.22 if cue == "home_run" else wave * 0.53 + noise * 0.19
		var envelope := minf(unit * 70.0, 1.0) * pow(1.0 - unit, 2.5)
		pcm.encode_s16(sample * 2, int(22000.0 * envelope * tone))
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
