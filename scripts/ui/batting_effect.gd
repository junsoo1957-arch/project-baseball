extends Control

const Presentation = preload("res://scripts/ui/presentation.gd")

const PRESETS := "res://data/ui/batting_effects.json"
const IDS := ["DEFAULT", "GOLDEN", "FIRE", "LIGHTNING", "ICE", "ENERGY"]
var preset_id := "DEFAULT"
var _presets: Dictionary
var _profile: Dictionary = {}
var _clock := 0.0
var _duration := 0.0
var _position := Vector2(0.52, 0.65)
var _grade := ""
var _home_run := false
var _result := ""
var world_to_screen: Callable
## PB-INTEGRATION-007: the screen the contact plays on, for the haptics (direct or practice).
var haptic_context := "practice"


func _ready() -> void:
	_presets = JSON.parse_string(FileAccess.get_file_as_string(PRESETS))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func show_contact(event: Dictionary, visual_position: Vector2) -> void:
	if event["kind"] not in ["foul", "ball_in_play"]:
		return
	_grade = event["timing"]
	_home_run = event["kind"] == "ball_in_play" and event["outcome"] == "home_run"
	_result = event["outcome"] if event["outcome"] in ["single", "double", "triple"] else ("foul" if event["kind"] == "foul" else "")
	_position = visual_position
	var selected := "GOLDEN" if preset_id == "DEFAULT" and (_grade == "perfect" or _home_run) else preset_id
	_profile = _presets[selected]
	_clock = 0.0
	_duration = 1.12 if _home_run else (0.69 if _grade == "perfect" else 0.37)
	Presentation.current().play(contact_cue(event))
	Presentation.current().haptic(haptic_result(event, preset_id), haptic_context, str(event.get("event_id", "")))
	set_process(true)
	queue_redraw()


static func contact_cue(event: Dictionary) -> String:
	if event["kind"] == "ball_in_play":
		if event["outcome"] == "home_run":
			return "home_run"
		if event["timing"] == "perfect":
			return "perfect"
		if event["outcome"] in ["single", "double", "triple"]:
			return "hit"
	return "good" if event["timing"] in ["early", "late", "perfect"] else "contact"


## PB-INTEGRATION-007: the haptic feedback of a decided contact: home run, perfect, foul or hit; a signature
## ability's themed contact (perfect or home run) plays the signature pulse train.
static func haptic_result(event: Dictionary, preset: String) -> String:
	var home_run: bool = event.get("outcome", "") == "home_run"
	var perfect: bool = event.get("timing", "") == "perfect"
	if preset != "DEFAULT" and (home_run or perfect):
		return "signature"
	if home_run:
		return "homerun"
	if perfect:
		return "perfect"
	return "foul" if event.get("kind", "") == "foul" else "hit"


func clear() -> void:
	set_process(false)
	_duration = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	_clock += delta
	if _clock >= _duration:
		clear()
	else:
		queue_redraw()


func shake() -> Vector2:
	if _duration <= 0.0 or not Presentation.current().options["shake"] or not Presentation.current().options["effects"] \
			or (_grade != "perfect" and not _home_run):
		return Vector2.ZERO
	var strength := (13.0 if _home_run else 8.0) * maxf(0.0, 1.0 - _clock / 0.22)
	var kick := _clock / .22
	return Vector2(sin(kick * TAU), -sin(kick * PI) * .42) * strength


func camera_scale() -> float:
	if _duration <= 0.0 or (_grade != "perfect" and not _home_run) or not Presentation.current().options["effects"]:
		return 1.0
	return 1.0 + (0.060 if _home_run else 0.025) * sin(clampf(_clock / 0.40, 0.0, 1.0) * PI)


func _draw() -> void:
	if _duration <= 0.0:
		return
	var unit := clampf(_clock / _duration, 0.0, 1.0)
	var mix := 1.0 - unit
	var center: Vector2 = world_to_screen.call(_position) if world_to_screen.is_valid() else _position * size
	var vivid: bool = Presentation.current().options["effects"]
	var ink := Color.html(_profile["color"])
	var color := Color(ink, mix)
	var impact := _home_run or _grade == "perfect"
	var reach := size.x * (0.35 if _home_run else (0.24 if impact else 0.12))
	if vivid:
		if impact or _grade in ["early", "late"]:
			draw_rect(Rect2(Vector2.ZERO, size), Color(ink, pow(mix, 14.0) * (0.065 if impact else 0.025)))
		var spark := 1.0 - smoothstep(0.01, .14 if _home_run else .095, _clock)
		if spark > 0.0:
			_draw_impact(center, ink, spark, impact)
		var ring := smoothstep(0.0, .30, _clock)
		if ring < 1.0:
			draw_arc(center, lerpf(8.0, reach, ring), 0.0, TAU, 48,
				Color(ink, (1.0 - ring) * .72), 4.0 * (1.0 - ring) + 1.0, true)
		if _home_run and ring < .75:
			draw_arc(center, lerpf(10.0, reach * .68, ring), 0.0, TAU, 32,
				Color(1.0, .88, .50, (1.0 - ring) * .52), 1.5, true)
		var count := int(_profile["particles"]) if impact or preset_id != "DEFAULT" else 5
		for index in count:
			var ray := Vector2.from_angle(TAU * float(index) / count + 0.21)
			var point := center + ray * size.x * float(_profile["spread"]) * unit * (0.5 + 0.12 * (index % 5))
			_draw_particle(point, ray, color, mix)
	# PB-GAMEPLAY-002-R1: one word at the impact (the hit, or a perfectly timed foul or out); the badge carries the
	# rest, so the screen never stacks "PERFECT · DOUBLE · ..." like a judgement log.
	if (impact or not _result.is_empty()) and _result != "foul":
		var text := tr("Home run!") if _home_run else (tr(_HIT_WORDS[_result]) if _HIT_WORDS.has(_result) else tr("Solid contact"))
		var font := get_theme_default_font()
		var font_size := 39 if _home_run else 34
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var text_position := Vector2((size.x - width) * 0.5, size.y * 0.24 - unit * 13.0)
		draw_string_outline(font, text_position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 8, Color("#112135"))
		draw_string(font, text_position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(ink, maxf(0.55, mix)))


func _draw_impact(center: Vector2, tint: Color, spark: float, strong: bool) -> void:
	var scale := size.y / 720.0
	var glow := Color(tint, .65 * spark)
	var core := Color(1.0, .97, .78, .82 * spark)
	var reach := (49.0 if _home_run else (35.0 if strong else 17.0)) * scale
	draw_circle(center, 7.0 * scale * spark, core, true, -1, true)
	for index in 8:
		var ray := Vector2.from_angle(float(index) * TAU / 8.0 + .18)
		var length := reach * (1.0 if index % 2 == 0 else .60)
		draw_line(center + ray * 4.0 * scale, center + ray * length * (1.1 - .27 * spark),
			glow, maxf(1.0, 3.0 * scale * spark), true)


const _HIT_WORDS := {"single": "Base hit", "double": "Two-base hit", "triple": "Three-base hit"}


func _draw_particle(point: Vector2, ray: Vector2, color: Color, mix: float) -> void:
	var length := 7.0 + 12.0 * mix
	match _profile["shape"]:
		"flame":
			draw_circle(point, 5.0 * mix, color)
			draw_line(point, point - Vector2(2, -length), color, 3.0, true)
		"bolt":
			var elbow := point + ray * length * 0.5 + ray.orthogonal() * 5.0
			draw_polyline(PackedVector2Array([point, elbow, point + ray * length]), color, 2.5, true)
		"shard":
			draw_colored_polygon(PackedVector2Array([point, point + ray * length, point + ray.orthogonal() * 6.0]), color)
		"orb":
			draw_arc(point, 6.0 + 4.0 * mix, 0.0, TAU, 12, color, 2.0, true)
		_:
			draw_line(point, point + ray * length, color, 2.0 + 2.0 * mix, true)
