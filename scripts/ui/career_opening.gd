extends Control
## Plays the fixed past event using only the live field's renderer. There is no
## call to swing, advance, or any league, growth, reward or save operation.

signal homer_shown

const Field = preload("res://scripts/ui/batting_field.gd")
const Practice = preload("res://scripts/domain/batting_practice.gd")
const Effect = preload("res://scripts/ui/batting_effect.gd")
const HOME := {"main": Color("#254b8f"), "accent": Color("#ffca66")}
const AWAY := {"main": Color("#8b253b"), "accent": Color.WHITE}
var playing := false
var _field: Field
var _effect: Effect
var _timeline := Practice.new()
var _clock := 0.0
var _impact := 0.0
var _event := {}


func _ready() -> void:
	clip_contents = true
	custom_minimum_size.y = 460
	_field = Field.new()
	_field.live_framing = true
	_field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_field)
	_field.dress(HOME, AWAY)
	_field.set_batter("signature-crimson-blade", HOME)
	_field.set_pitcher("test-rook", AWAY)
	_effect = Effect.new()
	_effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_effect.z_index = Field.LIFT
	add_child(_effect)
	_effect.world_to_screen = _field.screen_contact
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
	_timeline.begin(settings, {"batter_skills": {"contact": 65, "power": 85, "discipline": 62},
		"pitcher_skills": {"velocity": 60, "control": 60, "stamina": 60}, "pitch_type": "fastball", "seed": 7})
	_timeline.next_pitch()
	var flight := float(_timeline.pitch["flight"])
	_impact = _timeline.preparation() + flight
	_event = {"kind": "ball_in_play", "timing": "perfect", "outcome": "home_run",
		"flight_time": flight, "contact_at": _timeline.pitch["target"]}
	_field.begin_pitch(false)
	_field.render(_timeline, 0, 0, -1)
	_timeline.paused = true
	set_process(playing)


func _process(delta: float) -> void:
	_clock += delta
	var feedback := maxf(0.0, _clock - _impact)
	var has_contact := _clock >= _impact
	var first_contact := has_contact and _timeline.last.is_empty()
	if has_contact:
		_timeline.phase = Practice.Phase.COMPLETE
		_timeline.last = _event
	elif _clock >= _timeline.preparation():
		_timeline.phase = Practice.Phase.FLIGHT
	_field.render(_timeline, _clock, feedback, feedback if has_contact else -1.0)
	if first_contact:
		_effect.show_contact(_event, _field.contact_position(_event))
		homer_shown.emit()
	if feedback >= 1.8:
		set_process(false)
