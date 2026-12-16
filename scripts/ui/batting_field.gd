extends Control

const Presentation = preload("res://scripts/ui/presentation.gd")

const Practice = preload("res://scripts/domain/batting_practice.gd")
const Rig = preload("res://scripts/ui/sd_baseball_rig.gd")
const Batter = preload("res://scripts/ui/batter_sprite.gd")
const Stadium = preload("res://scripts/ui/stadium_art.gd")
const Motion = preload("res://scripts/ui/motion_track.gd")
const Trajectory = preload("res://scripts/ui/batted_trajectory.gd")
const PitchView = preload("res://scripts/ui/pitch_view.gd")
const Catcher = preload("res://scripts/ui/match/catcher_foreground.gd")
const DirectBatter = preload("res://scripts/ui/characters/direct_batter.gd")
const MeshPitcher = preload("res://scripts/ui/characters/mesh_pitcher.gd")
## PB-VISUAL-002: generic players are the prerendered common player (V2Batter, V2Pitcher); signature players keep
## their Build 35 rigs. The field swaps the node when the player at bat or on the mound changes kind.
const V2Frames = preload("res://scripts/ui/characters/v2/v2_frames.gd")
const V2Batter = preload("res://scripts/ui/characters/v2/v2_batter.gd")
const V2Pitcher = preload("res://scripts/ui/characters/v2/v2_pitcher.gd")
## PB-CHAR-ASSET-002: the batter is the player's own character in a world layer that follows the field's shake and
## zoom; the zone and ball draw in a front layer above it so the character never hides the ball.
## PB-INTEGRATION-007: the pitcher (2.5D, MeshPitcher) and the batter (2.5D mesh rig) both live in that world layer;
## the 3D actors pass is gone.
var _world: Node2D
## PB-GAMEPLAY-002-R1: the stadium draws on this child at the bottom of the field's own z stack. Rig parts drawn
## behind their body (legs, seat, far arm, back hair: z -7..-1) sort by absolute z, so with the stadium on the field
## itself at z 0 they went behind the stadium and the lower body vanished. The field is lifted by LIFT and the
## backdrop lowered by LIFT: the stadium stays at the field's original z, every rig part, the ball layer, catcher,
## effects and badges keep their order among themselves and now all draw above the stadium.
var _backdrop: Control
const LIFT := 16
var _pitcher: MeshPitcher
var _batter: DirectBatter
var _front: Control
var _canvas: CanvasItem = self

const RIG_MOUND := Vector2(.50, .43)
const RELEASE := Vector2(.53, .28)
const LINE := Color("#fff0ca")
const INK := Color("#142331")

@export var live_framing := false

var stadium_index := 0
## PB-ART-003: art zoom about home plate, used with the wide dome in live matches.
var stadium_zoom := 1.0
var _catcher: Control
## PB-GAMEPLAY-002-R1: -1 (default) holds the contact frame per result from data/ui/hit_feedback.json (foul, hit,
## perfect, home run; never a whiff). 0 turns the hold off; a positive value is the older comparison mode (that many
## ms on perfect contact only). Display only: the judge, the game clock and the input never wait for it.
var hitstop_ms := -1
const HIT_FEEDBACK := "res://data/ui/hit_feedback.json"
static var _hitstops: Dictionary = {}
var _batter_track := Motion.get_track("batter")
var _pitcher_track := Motion.get_track("pitcher")
var _impact_index := Motion.event_index(_batter_track, "contact")
var _release_index := Motion.event_index(_pitcher_track, "release")
var visual_shake := Vector2.ZERO
var visual_zoom := 1.0
var _game: Practice
var _elapsed := 0.0
var _feedback := 0.0
var _swing_time := -1.0
var _idle_clock := 0.0
## PB-ANIM-001: seconds until the screen starts the next pitch by itself, or negative when it waits for input.
## Display only: the judge and the input window keep their own clock.
var next_pitch_in := -1.0
const LEAD_IN := .45
var _windup_span := 0.0
var _pending_span := 0.0
var _pitch_clock := 0.0
## PB-INTEGRATION-007: true when the screen rendered this frame. After the result the screen may stop driving the
## field (waiting for the next pitch); the field then plays the follow-through and the swing on to their rest poses.
var _rendered := false
var _mitt := Vector2.INF
var _impact_anchor := Vector2.INF
var _camera := Transform2D.IDENTITY
var _return_from := Transform2D.IDENTITY


func _ready() -> void:
	if not live_framing:
		return
	z_index = LIFT
	_backdrop = Control.new()
	_backdrop.name = "Backdrop"
	_backdrop.z_index = -LIFT
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)
	_backdrop.draw.connect(_draw_backdrop)
	_world = Node2D.new()
	_world.name = "World"
	add_child(_world)
	_pitcher = _new_pitcher("")
	_pitcher.setup("", {})
	_batter = _new_batter("")
	_batter.setup("", {})
	_front = Control.new()
	_front.name = "Front"
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_front)
	_front.draw.connect(_draw_front)
	_catcher = Catcher.new()
	_catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_catcher)
	resized.connect(_arrange_actors)
	_arrange_actors()


## PB-VISUAL-002: the pitcher node for a player (the common player for generic pitchers), in the world layer.
func _new_pitcher(player_id: String) -> MeshPitcher:
	var node: MeshPitcher = V2Pitcher.new() if V2Frames.pitcher_eligible(player_id) else MeshPitcher.new()
	node.name = "Pitcher"
	_world.add_child(node)
	_world.move_child(node, 0)
	return node


func _new_batter(player_id: String) -> DirectBatter:
	var node: DirectBatter = V2Batter.new() if V2Frames.batter_eligible(player_id) else DirectBatter.new()
	node.name = "DirectBatter"
	_world.add_child(node)
	return node


## Field pixels per pixel of the v2 park's render (0 on the other parks).
func _park_scale() -> float:
	return _art().size.x / float(Stadium.park()["size"][0]) if stadium_index == Stadium.V2 else 0.0


func _arrange_actors() -> void:
	if size.x < 2 or size.y < 2:
		return
	_place_v2()
	_pitcher.arrange(_mound(), size)
	_batter.arrange(_crossing(), _zone_unit(), size)
	_update_actors()


func _update_actors() -> void:
	if _pitcher == null or _game == null or _game.pitch.is_empty():
		return
	var prep := _game.preparation()
	var since_release := _elapsed - prep
	var pitch_pose := _pitcher.follow_time(since_release)
	if since_release < 0:
		pitch_pose = _pitcher.windup_time(-since_release, _windup_span if _windup_span > 0 else prep)
	elif next_pitch_in >= 0 and pitch_pose >= _pitcher.set_return_time():
		# Start the next windup once the follow-through is back in the set, at most LEAD_IN before the pitch.
		var to_release := next_pitch_in + prep
		if _pending_span <= 0 and to_release <= prep + LEAD_IN:
			_pending_span = to_release
		if _pending_span > 0:
			pitch_pose = _pitcher.windup_time(to_release, _pending_span)
	_pitch_clock = pitch_pose
	_pitcher.show_time(pitch_pose)


## Called when a pitch starts. A windup already begun in the previous pitch's feedback carries on at its own rate,
## so the ball still leaves the hand exactly at the judge's release time.
func begin_pitch(lead: bool) -> void:
	_return_from = _camera
	_impact_anchor = Vector2.INF
	_mitt = Vector2.INF
	_windup_span = _pending_span if lead else 0.0
	_pending_span = 0.0
	next_pitch_in = -1.0


## How far the pitcher's arm has come from the hand break to release (0..1), for the batter's timing.
func windup_share() -> float:
	if _pitcher == null:
		return clampf(_elapsed / maxf(.01, _game.preparation()), 0, 1) if _game != null else 0.0
	return clampf(inverse_lerp(_pitcher.hand_break_time(), _pitcher.release_time(), _pitch_clock), 0, 1) \
		if _elapsed < _game.preparation() else 1.0


## True while the pitcher holds the ball outside the glove before release (the pitcher's hand draws it).
func ball_in_hand() -> bool:
	return _pitcher != null and _game != null and not _game.pitch.is_empty() and _pitcher.ball_in_hand()


func pitcher() -> MeshPitcher:
	return _pitcher


## PB-INTEGRATION-007: dresses the pitcher as the opposing pitcher (original player id; "" in practice without one)
## in the fielding kit.
func set_pitcher(player_id: String, kit: Dictionary) -> void:
	if _pitcher == null:
		return
	if V2Frames.pitcher_eligible(player_id) != (_pitcher is V2Pitcher):
		_pitcher.free()
		_pitcher = _new_pitcher(player_id)
	_pitcher.setup(player_id, kit)
	if size.x >= 2 and size.y >= 2:
		_place_v2()
		_pitcher.arrange(_mound(), size)
	_update_actors()


## PB-CHAR-ASSET-002: poses the character batter from the same clock, input and recorded result as the judge.
func _update_batter() -> void:
	if _batter == null:
		return
	_batter.effects_enabled = Presentation.current().options["effects"]
	if _game == null or _game.pitch.is_empty():
		_batter.update({"elapsed": -1.0, "idle": _idle_clock})
		return
	var last: Dictionary = _game.last
	var flight := float(_game.pitch["flight"])
	var contact := _crossing()
	if last.get("kind") in ["foul", "ball_in_play"]:
		contact = contact_position(last) * size
	_batter.update({"elapsed": _elapsed, "preparation": _game.preparation(), "flight": flight,
		"playback": Batter.playback_time(_swing_time, _active_hitstop()) if _swing_time >= 0.0 else -1.0,
		"kind": last.get("kind", ""), "outcome": last.get("outcome", ""),
		"input_time": float(last.get("flight_time", flight)), "feedback": _feedback, "idle": _idle_clock,
		"target": _game.pitch.get("target", Vector2.ZERO), "contact": contact,
		"windup": windup_share()})


## PB-CHAR-ASSET-002: dresses the direct batter as the player at bat (original player id) in the batting kit.
func set_batter(player_id: String, kit: Dictionary) -> void:
	if _batter == null:
		return
	if V2Frames.batter_eligible(player_id) != (_batter is V2Batter):
		_batter.free()
		_batter = _new_batter(player_id)
	_batter.setup(player_id, kit)
	if size.x >= 2 and size.y >= 2:
		_place_v2()
		_batter.arrange(_crossing(), _zone_unit(), size)
	_update_batter()


func batter() -> DirectBatter:
	return _batter


## Seconds a home run's ceremony holds the screen (0 without a character batter).
func ceremony_seconds() -> float:
	return _batter.ceremony_seconds() if _batter != null else 0.0


func batter_cut_in_art() -> Dictionary:
	return _batter.cut_in_art() if _batter != null else {}


func _refresh() -> void:
	_camera = _world_transform()
	queue_redraw()
	if _backdrop != null:
		_backdrop.queue_redraw()
	if _front != null:
		_world.transform = _camera
		_front.queue_redraw()


## PB-ART-003: one park for the whole match. Re-pins the pitcher and batter to the new mound and plate.
func set_venue(index: int, zoom: float) -> void:
	stadium_index = index
	stadium_zoom = zoom
	if _catcher != null:
		# PB-VISUAL-002: the v2 park is seen from behind the batter, like the approved design, without the catcher
		# figure; the catcher's mitt still receives every pitch (invisible), so the ball ends where it always did.
		_catcher.modulate.a = 0.0 if index == Stadium.V2 else 1.0
	if _pitcher != null:
		_arrange_actors()
	queue_redraw()
	if _backdrop != null:
		_backdrop.queue_redraw()


## PB-ART-003: club colours for the batter, pitcher and catcher. Display only.
func dress(offense: Dictionary, defense: Dictionary) -> void:
	if _pitcher != null and not defense.is_empty():
		_pitcher.set_kit(defense)
	if _batter != null and not offense.is_empty():
		_batter.set_kit(offense)
	if _catcher != null:
		_catcher.kit = defense
		_catcher.queue_redraw()


func render(game: Practice, elapsed: float, feedback: float, swing_time: float) -> void:
	if _game != game or game.last.is_empty():
		_impact_anchor = Vector2.INF
	_game = game
	_rendered = true
	_elapsed = elapsed
	_feedback = feedback
	_swing_time = swing_time
	_update_actors()
	_update_batter()
	if _catcher != null and not game.pitch.is_empty():
		# PB-ART-004-R1: the catcher reaches for every pitch that is not put in play.
		var in_play: bool = game.last.get("kind") in ["foul", "ball_in_play"]
		# PB-ANIM-001: the mitt closes on the ball where it is last drawn, at the end of the late swing window.
		var flight := float(game.pitch["flight"])
		_catcher.receive(-1.0 if in_play else elapsed - game.preparation() - catch_seconds(),
			_crossing() + Vector2(game.sample(flight)["offset"]) * _zone_unit())
		# Hold the last receiving point during a hit. The batter, impact
		# effect and outbound ball must all see the same late-contact anchor.
		if not in_play:
			_mitt = _catcher.arrival_mitt()
	_refresh()


## Pitch time at which the ball reaches the catcher's mitt: the judge's last swing moment.
func catch_seconds() -> float:
	return float(_game.pitch["flight"]) + _game.windows()[2]


func _art() -> Rect2:
	return Stadium.cover(size, stadium_index, stadium_zoom)


func _plate() -> Vector2:
	return Stadium.point(_art(), Stadium.PLATES[stadium_index])


func _mound() -> Vector2:
	return Stadium.point(_art(), Stadium.MOUNDS[stadium_index])


func _crossing() -> Vector2:
	if stadium_index == Stadium.V2:
		return Stadium.point(_art(), Stadium.park_anchor("zone_centre"))
	return _plate() - Vector2(0, size.y * .142)


## Field pixels of one zone unit. PB-VISUAL-002: on the v2 park, the rendered strike zone (projected from the park's
## camera) over the batting config's zone half size, so the drawn zone is the zone of the rendered plate.
func _zone_unit() -> Vector2:
	if stadium_index == Stadium.V2:
		var art := _art()
		var half := (Stadium.point(art, Stadium.park_anchor("zone_bottom_right"))
			- Stadium.point(art, Stadium.park_anchor("zone_top_left"))) * .5
		var units: Array = Stadium.park().get("zone_half_units", [.76, .72])
		return Vector2(half.x / float(units[0]), half.y / float(units[1]))
	return Vector2(.102, .077) * size.y


## PB-VISUAL-002: the common player's frames keep the v2 park's scale there (0 elsewhere: sized like the rigs).
func _place_v2() -> void:
	var scale := _park_scale()
	if _pitcher is V2Pitcher:
		_pitcher.plate_scale = scale
		_pitcher.park_origin = _art().position
	if _batter is V2Batter:
		_batter.plate_scale = scale
		_batter.park_origin = _art().position


func _rig_unit() -> float:
	return size.y * .81


func _release() -> Vector2:
	if _pitcher != null:
		return _pitcher.release_point()
	if _release_index >= 0:
		var release: Dictionary = _pitcher_track[_release_index]
		var offset: Vector2 = release["socket"] - release["origin"]
		return _mound() + offset * _pitcher_sprite_scale()
	var pose := Rig.pitcher_pose(RELEASE, 1.0)
	return _mound() + (Vector2(pose["hand"]) - RIG_MOUND) * _rig_unit()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or (_game != null and _game.paused):
		return
	_idle_clock += delta
	var rendered := _rendered
	_rendered = false
	if not rendered and _game != null and not _game.pitch.is_empty() and not _game.last.is_empty():
		_elapsed += delta
		_feedback += delta
		if _swing_time >= 0.0:
			_swing_time += delta
		_update_actors()
		_update_batter()
	if not rendered or _swing_time < 0.0 or _swing_time > .60:
		if _batter != null and (_game == null or _game.pitch.is_empty() or _game.phase == Practice.Phase.PREPARING):
			_update_batter()
		_refresh()


func _perfect_contact() -> bool:
	return _game != null and _game.last.get("timing") == "perfect" 		and _game.last.get("kind") in ["foul", "ball_in_play"] and Presentation.current().options["effects"]


func _world_transform() -> Transform2D:
	if not Presentation.current().options["effects"]:
		return Transform2D.IDENTITY
	var last := _game.last if _game != null else {}
	if last.get("kind") not in ["foul", "ball_in_play"]:
		return _return_from.interpolate_with(Transform2D.IDENTITY, _ease(0.0, .18, _elapsed))
	var time := Batter.playback_time(_feedback, _active_hitstop())
	var path := Trajectory.profile(Trajectory.choose(last))
	var weight := _follow_weight(time, float(path["seconds"]))
	var lead := track_ball(size, time, path)
	var perfect: bool = last["timing"] == "perfect"
	var homer: bool = last["outcome"] == "home_run"
	var zoom := 1.0 + weight * (.16 if homer else (.105 if perfect else .08))
	var kick := _ease(0.0, .055, time) * (1.0 - _ease(.15, .28, time))
	zoom += maxf(0.0, visual_zoom - 1.0) * kick
	var offset := size * (1.0 - zoom) * .5 + lead + visual_shake * kick
	var backdrop := _art()
	if stadium_index == Stadium.V2:
		# The sky above a narrow screen's park is filled from its top row: it counts as park.
		backdrop = backdrop.merge(Rect2(backdrop.position.x, 0, backdrop.size.x, 1))
	# Keep the park filling the screen even during a wide pan.
	offset = offset.clamp(size - backdrop.end * zoom, -backdrop.position * zoom)
	return Transform2D(Vector2(zoom, 0), Vector2(0, zoom), offset)


static func track_ball(view: Vector2, elapsed: float, path: Dictionary) -> Vector2:
	var duration := float(path["seconds"])
	var time := minf(elapsed, duration)
	var now := Trajectory.sample(Vector2.ZERO, view.y, time, path)
	var lead := Trajectory.sample(Vector2.ZERO, view.y, minf(time + .115, duration), path)
	return Vector2(
		_view_shift(now.x, lead.x, view.x * .10),
		_view_shift(now.y, lead.y, view.y * .12)
	) * _follow_weight(elapsed, duration)


static func _view_shift(position: float, lead: float, limit: float) -> float:
	return -limit * tanh(lerpf(position, lead, .62) * .51 / maxf(1.0, limit))


static func _follow_weight(elapsed: float, duration: float) -> float:
	return _ease(.025, .24, elapsed) * (1.0 - _ease(duration * .68, duration + .11, elapsed))


static func _ease(start: float, end: float, time: float) -> float:
	var t := clampf(inverse_lerp(start, end, time), 0.0, 1.0)
	return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)


## The impact overlay follows the same world transform as the ball and bat.
func screen_contact(position: Vector2) -> Vector2:
	return _camera * (position * size)


func _active_hitstop() -> int:
	if hitstop_ms >= 0:
		return hitstop_ms if _perfect_contact() else 0
	return result_hitstop(_game.last) if _game != null else 0


## Milliseconds the contact frame holds for a decided pitch result (0 for anything but a contact).
static func result_hitstop(event: Dictionary) -> int:
	if event.get("kind", "") not in ["foul", "ball_in_play"]:
		return 0
	if _hitstops.is_empty():
		_hitstops = JSON.parse_string(FileAccess.get_file_as_string(HIT_FEEDBACK))["hitstop_ms"]
	# A foul holds as a foul even on perfect timing; only fair contact earns the longer holds.
	var result := "foul" if event["kind"] == "foul" else "hit"
	if result == "hit" and event.get("outcome", "") == "home_run":
		result = "homerun"
	elif result == "hit" and event.get("timing", "") == "perfect":
		result = "perfect"
	return clampi(int(_hitstops.get(result, 0)), 0, 90)


func _draw() -> void:
	draw_set_transform_matrix(_camera)
	if _backdrop == null:
		draw_texture_rect(Stadium.TEXTURES[stadium_index], _art(), false)
	if _pitcher == null:
		_draw_players()
	if _game != null and _front == null:
		_draw_zone_and_ball()


func _draw_backdrop() -> void:
	_backdrop.draw_set_transform_matrix(_camera)
	_backdrop.draw_texture_rect(Stadium.TEXTURES[stadium_index], _art(), false)
	if stadium_index == Stadium.V2:
		Stadium.sky_fill(_backdrop, _art())


## Absolute z of the stadium (the backdrop) for the full-body visibility check: every rig part must draw above it.
func stadium_z() -> int:
	return _absolute_z(_backdrop) if _backdrop != null else _absolute_z(self)


static func _absolute_z(item: CanvasItem) -> int:
	var z := 0
	var node: Node = item
	while node is CanvasItem:
		z += (node as CanvasItem).z_index
		if not (node as CanvasItem).z_as_relative:
			break
		node = node.get_parent()
	return z


func _draw_front() -> void:
	if _game == null:
		return
	_canvas = _front
	_front.draw_set_transform_matrix(_camera)
	_draw_zone_and_ball()
	_canvas = self
func _draw_players() -> void:
	var windup := 0.0
	var follow := -1.0
	var flight_time := -1.0
	var target := _crossing()
	var seconds_to_plate := INF
	if _game != null:
		var preparation := _game.preparation()
		if _game.phase == Practice.Phase.PREPARING:
			windup = clampf(_elapsed / preparation, 0.0, 1.0)
		else:
			flight_time = _elapsed - preparation
			if _game.last.has("flight_time"):
				flight_time = float(_game.last["flight_time"]) + _feedback
			follow = clampf(flight_time / .38, 0.0, 1.0)
			if _game.phase == Practice.Phase.FLIGHT:
				seconds_to_plate = float(_game.pitch["flight"]) - flight_time
		if _game.last.get("kind") in ["foul", "ball_in_play"]:
			target = contact_position(_game.last) * size

	_draw_pitcher(windup, follow, flight_time)
	if _impact_index <= 0:
		return
	var animation := Batter.playback_time(_swing_time, _active_hitstop()) if _swing_time >= 0.0 else -1.0
	var index := Batter.frame_index(_batter_track, _impact_index, animation, seconds_to_plate)
	var scale := minf(size.y, size.x * 1.42) * .00113 if live_framing else size.y * .00110
	var region := Batter.sprite_rect(_batter_track, index, _impact_index, _crossing(), target, scale, animation)
	var pivot: Vector2 = region.position + _batter_track[index]["origin"] * scale
	_shadow(pivot, Vector2(97, 12) * scale, .24)
	if index == 0:
		draw_set_transform_matrix(_camera * Batter.idle_transform(pivot, _idle_clock))
	draw_texture_rect(_batter_track[index]["image"], region, false, Color("#fff5df"))
	draw_set_transform_matrix(_camera)


func _pitcher_sprite_scale() -> float:
	return size.y * .00063


func _draw_pitcher(windup: float, follow: float, flight_time: float) -> void:
	if _release_index >= 0:
		var index := 0
		if follow < 0.0:
			var duration := Motion.duration(_pitcher_track, 0, _release_index)
			index = Motion.frame_at(_pitcher_track, 0, _release_index, windup * duration)
		else:
			index = Motion.frame_at(_pitcher_track, _release_index, _pitcher_track.size(), flight_time)
			if index == _pitcher_track.size():
				index = 0
		var frame: Dictionary = _pitcher_track[index]
		var scale := _pitcher_sprite_scale()
		var texture: Texture2D = frame["image"]
		var origin: Vector2 = _mound() - frame["origin"] * scale
		_shadow(_mound(), Vector2(46.0, 10.0) * scale, .24)
		draw_texture_rect(texture, Rect2(origin, texture.get_size() * scale), false)
		if _game != null and _game.phase == Practice.Phase.PREPARING and frame.has("pitch_hand"):
			var hand: Array = frame["pitch_hand"]
			_ball(origin + Vector2(hand[0], hand[1]) * scale, size.y * .007)
		return
	var pose := Rig.pitcher_pose(RELEASE, windup, follow)
	var rig_unit := _rig_unit()
	var offset := _mound() - RIG_MOUND * rig_unit
	var pixels := Vector2.ONE * rig_unit / size
	var rig_transform := Transform2D(Vector2(pixels.x, 0), Vector2(0, pixels.y), offset)
	draw_set_transform_matrix(_camera * rig_transform)
	Rig.draw_pitcher(self, pose)
	draw_set_transform_matrix(_camera)
	if _game != null and _game.phase == Practice.Phase.PREPARING:
		_ball(pose["hand"] * rig_unit + offset, size.y * .007)


func contact_position(event: Dictionary) -> Vector2:
	if size.x <= 0.0 or size.y <= 0.0:
		return Vector2(.5, .78)
	var offset: Vector2 = event.get("contact_at", Vector2.ZERO)
	if _game == null or not event.has("flight_time"):
		return (_crossing() + offset * _zone_unit()) / size
	# The mitt can continue animating, but this pitch has already been hit.
	# Capture the same incoming point for the barrel, sound flash and first outgoing frame.
	if not _impact_anchor.is_finite():
		_impact_anchor = project_ball(float(event["flight_time"]), offset) / size
	return _impact_anchor


func project_ball(time: float, offset: Vector2) -> Vector2:
	var flight := float(_game.pitch["flight"])
	var target: Vector2 = _crossing() + Vector2(_game.pitch["target"]) * _zone_unit()
	var release := _release()
	var pitch_type := str(_game.pitch["type"])
	var position_on_path := PitchView.incoming(release, target, time / flight, pitch_type)
	if time > flight:
		# Match the projected velocity at the plate, without bending toward a moving mitt.
		var velocity := PitchView.plate_tangent(release, target, pitch_type) / flight
		position_on_path = PitchView.receive(target, velocity, _mitt, catch_seconds() - flight, time - flight)
	# An explicit target override, if present, keeps the preview API meaningful.
	return position_on_path + (offset - Vector2(_game.sample(time)["offset"])) * _zone_unit()


func _draw_zone_and_ball() -> void:
	var half := _game.zone_half() * _zone_unit()
	var zone := Rect2(_crossing() - half, half * 2.0)
	if _game.last.is_empty():
		_canvas.draw_rect(zone, Color(1.0, .95, .82, .08))
		_canvas.draw_rect(zone, LINE, false, 2.0)
	if _game.phase == Practice.Phase.FLIGHT:
		var time := _elapsed - _game.preparation()
		if _game.strike_hint() and time > float(_game.pitch["flight"]) * .55:
			var target: Vector2 = _game.pitch["target"]
			var color := Color("#b3fddc") if _game.in_zone(target) else Color("#ffbf88")
			_canvas.draw_arc(_crossing() + target * _zone_unit(), size.y * .014, 0, TAU, 24, color, 2.0, true)
		_draw_flight(time)
	elif not _game.last.is_empty():
		var kind: String = _game.last["kind"]
		if kind in ["foul", "ball_in_play"]:
			_draw_hit()
		elif kind == "swinging_strike" and _feedback < .27:
			var time := float(_game.last["flight_time"]) + _feedback
			if _catcher == null or time < catch_seconds():
				_draw_flight(time)


func _draw_flight(time: float) -> void:
	var sample := _game.sample(time)
	var depth: float = sample["depth"]
	var center := project_ball(time, sample["offset"])
	# PB-INTEGRATION-007: the flight starts at the size of the ball the pitcher's hand drew.
	var radius := _pitch_radius(depth)
	var ground := _mound().lerp(_plate(), depth)
	_shadow(Vector2(center.x, ground.y), Vector2(radius * 1.28, radius * .34), .29)
	_ball(center, radius)


func _pitch_radius(depth: float) -> float:
	var start := _pitcher.release_radius() if _pitcher != null else size.y * .007
	return PitchView.radius(start, size.y * .020, depth)


func _draw_hit() -> void:
	var origin := contact_position(_game.last) * size
	var id := Trajectory.choose(_game.last)
	var path := Trajectory.profile(id)
	var time := Batter.playback_time(_feedback, _active_hitstop())
	var duration: float = path["seconds"]
	if time > duration:
		return
	var flight := Trajectory.motion(origin, size.y, time, path)
	var depth := clampf(float(_game.last["flight_time"]) / float(_game.pitch["flight"]), 0.0, 1.0)
	var radius := lerpf(_pitch_radius(depth), size.y * .006, smoothstep(0.0, duration, time))
	var opacity := 1.0 - _ease(duration - .09, duration, time)
	var point: Vector2 = flight["ball"]
	var shadow: Vector2 = flight["shadow"]
	_shadow(shadow, Vector2(radius * 1.35, radius * .40),
		lerpf(.44, .12, clampf(flight["height"] * 3.0, 0, 1)) * opacity)
	if Presentation.current().options["effects"]:
		if not flight["landed"]:
			_draw_flight_tail(origin, time, point, radius, path, id, opacity)
		elif id == "ground":
			var dust := 1.0 - smoothstep(0.0, .13, float(flight["landing_age"]))
			if dust > 0.0:
				for index in 4:
					var drift := Vector2(float(index) - 1.5, -1.0) * radius * (1.0 - dust)
					_canvas.draw_circle(shadow + drift, radius * (.25 + .4 * (1.0 - dust)),
						Color(.98, .77, .47, dust * .32), true, -1, true)
	_ball(point, radius, opacity)


func _draw_flight_tail(origin: Vector2, time: float, point: Vector2, radius: float,
		path: Dictionary, id: String, opacity: float) -> void:
	var strong := id == "home_run"
	var interval := .021 if strong else (.014 if id == "line" else .009)
	var tint := Color("#ffc44e") if strong else Color("#fae4b9")
	var gain := .48 if strong else (.31 if id == "line" else .18)
	for index in range(1, 5):
		var previous := maxf(0.0, time - index * interval)
		var trailing := Trajectory.sample(origin, size.y, previous, path)
		_canvas.draw_line(trailing, point, Color(tint, opacity * gain / index),
			maxf(1.0, radius * (1.0 - index * .14)), true)


func _shadow(center: Vector2, radius: Vector2, opacity: float) -> void:
	for band in range(3, 0, -1):
		var points := PackedVector2Array()
		for index in 16:
			points.append(center + Vector2.from_angle(TAU * index / 16.0) * radius * (band / 3.0))
		_canvas.draw_colored_polygon(points, Color(.12, .11, .09, opacity * .35))


func _ball(position: Vector2, radius: float, opacity := 1.0) -> void:
	_canvas.draw_circle(position, radius * 1.12, Color(INK, opacity), true, -1, true)
	_canvas.draw_circle(position, radius, Color(Color("#fff8e8"), opacity), true, -1, true)
	_canvas.draw_line(position - Vector2(radius * .55, radius * .35),
		position + Vector2(radius * .4, radius * .55), Color(Color("#c14b40"), opacity), maxf(1.0, radius * .18), true)
