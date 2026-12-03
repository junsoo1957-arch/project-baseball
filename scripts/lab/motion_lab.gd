extends VBoxContainer
## A standalone choreography preview. All timestamps are seconds on one presentation clock.

const Rig := preload("res://scripts/lab/character_rig.gd")
const Timeline := preload("res://scripts/lab/motion_timeline.gd")
const Stadium := preload("res://scripts/ui/stadium_art.gd")
const Clubhouse := preload("res://scripts/ui/clubhouse_theme.gd")
var playhead := 0.0
var speed := 1.0
var paused := false
var ball: MeshInstance3D
@onready var actors = %Render


func _ready() -> void:
	ball = actors.make_ball()
	%Normal.pressed.connect(_set_speed.bind(1.0))
	%Slow.pressed.connect(_set_speed.bind(.25))
	%Pause.pressed.connect(_pause)
	%Replay.pressed.connect(seek.bind(0.0))
	for button in [%Normal, %Slow, %Pause, %Replay]:
		Clubhouse.button(button, "Primary" if button == %Replay else "Neutral")
	%Field.resized.connect(_layout)
	_layout.call_deferred()


func _process(delta: float) -> void:
	if not paused:
		seek(fmod(playhead + delta * speed, Timeline.DURATION + .3))


func _layout() -> void:
	var area: Vector2 = %Field.size
	if area.x < 2 or area.y < 2:
		return
	var art := Stadium.cover(area, 0)
	%Stadium.position = art.position
	%Stadium.size = art.size
	var plate := Stadium.point(art, Stadium.PLATES[0])
	actors.arrange(area, Stadium.point(art, Stadium.MOUNDS[0]), plate - Vector2(0, area.y * .142))
	seek(playhead)


func seek(time: float) -> void:
	playhead = time
	actors.animate(time, time)
	if time < Timeline.RELEASE:
		ball.position = actors.pitcher.release_point()
	elif time <= Timeline.CONTACT:
		var u := inverse_lerp(Timeline.RELEASE, Timeline.CONTACT, time)
		ball.position = actors.release_anchor.lerp(actors.contact_anchor, u) + Vector3.UP * sin(u * PI) * .16
	else:
		var travel := time - Timeline.CONTACT
		ball.position = actors.contact_anchor + Vector3(6.1, 5.1 - 4.3 * travel, -19.5) * travel
	ball.visible = time < Timeline.CONTACT + .66
	%Event.text = _event_label(time)


func _set_speed(value: float) -> void:
	speed = value
	%Normal.set_pressed_no_signal(speed == 1.0)
	%Slow.set_pressed_no_signal(speed == .25)


func _pause() -> void:
	paused = not paused
	%Pause.text = "재생" if paused else "일시 정지"


static func _event_label(time: float) -> String:
	if time < .59:
		return "투구 준비"
	if time < Timeline.RELEASE:
		return "스트라이드 · 팔 가속"
	if time < Timeline.RELEASE + .11:
		return "공 릴리스"
	if time < Timeline.CONTACT:
		return "스윙 준비"
	if time < Timeline.CONTACT + .21:
		return "배트 접촉"
	return "팔로스루"
