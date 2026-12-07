extends Control
## Catcher seen from behind for the catcher-rear live camera, kept below the strike zone and cropped by the
## bottom edge. PB-ART-004-R1: the PB-ART-003 drawing is replaced by the shared 2D bone rig (catcher role) in
## the fielding club's colours; it crouches and reaches for every pitch that is not put in play. Display only.
## PB-CHAR-002: drawn from the close-up tier and in the fielding catcher's own skin when kit carries
## "catcher_player_id" (MatchDirector.direct_info()).

const Rig := preload("res://scripts/ui/characters/ball_player_rig.gd")
const Library := preload("res://scripts/ui/characters/rig_library.gd")
const Skins := preload("res://scripts/ui/characters/character_skins.gd")
## Rig height and foot position as shares of this control's height: only helmet and shoulders stay in frame.
const HEIGHT := 0.34
const FOOT := 1.17

var kit: Dictionary = {}:
	set(value):
		kit = value
		if _rig != null:
			_rig.set_kit(value)
			_rig.set_skin(Skins.skin_for(value.get("catcher_player_id", ""), "catcher"))
		_arrange()

var _rig: Node2D
var _clock := 0.0
var _catch := -1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_rig = Rig.new()
	add_child(_rig)
	_rig.setup("catcher", Skins.skin_for(kit.get("catcher_player_id", ""), "catcher"), kit, "close")
	resized.connect(_arrange)
	_arrange()


func _arrange() -> void:
	if _rig == null:
		return
	_rig.visible = not kit.is_empty() and size.y >= 40.0
	_rig.place(Vector2(size.x * 0.5, size.y * FOOT), size.y * HEIGHT)


## Seconds since the pitch reached the glove (negative before it arrives); below zero the catcher waits.
func receive(seconds_after_arrival: float) -> void:
	_catch = seconds_after_arrival


func _process(delta: float) -> void:
	if _rig == null or not is_visible_in_tree():
		return
	_clock += delta
	var catch_at := Library.event_time("back/catch", "catch")
	if _catch > -catch_at and _catch < Library.clip_length("back/catch"):
		_rig.pose("catch", catch_at + _catch)
	else:
		_rig.pose("crouch", _clock)
