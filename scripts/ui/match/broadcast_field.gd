extends "res://scripts/ui/runner_field.gd"
## Portrait broadcast stage for the automatic match. It keeps RunnerField's snapshot contract (show_snapshot,
## clear_motion, visual_destination, _bases, _base_points, _fielders) and replays the committed plate appearance:
## pitch, swing, batted ball, fielder and runners. Every visual choice comes from hash(match_id, plate
## appearance); the engine's numbers are never read or used.
## PB-ART-004-R1: the figures are 2D bone rigs (scripts/ui/characters/) in club colours on a background from
## data/ui/stadium_venues.json, and replay moments raise sound_event for the sound table.
## PB-CHAR-002: with a roster (card instance id -> original player id) the batter, pitcher, catcher and runners wear
## their players' own skins (CharacterSkins.stage_skin), heads change expression with the play, and a pitcher whose
## skin draws a ball throws that ball. Skins for the next batter and pitcher are built ahead, one per frame.

signal sound_event(name: String)

const Palette := preload("res://scripts/ui/match/team_palette.gd")
const Venue := preload("res://scripts/ui/match/stadium_venue.gd")
const Rig := preload("res://scripts/ui/characters/ball_player_rig.gd")
const SpriteFigure := preload("res://scripts/ui/characters/v2/sprite_figure.gd")
const Library := preload("res://scripts/ui/characters/rig_library.gd")
const Skins := preload("res://scripts/ui/characters/character_skins.gd")
const UMPIRE_KIT := {"main": Color("#22324a"), "accent": Color("#8aa0bd"), "pants": Color("#58667a"),
	"dark": Color("#111a28"), "light": Color("#8aa0bd")}
## Replay timeline as shares of the motion time.
const RELEASE := 0.1
const CONTACT := 0.2
const LANDING := 0.58
const RUN_START := 0.25
const THROW := 0.66
const RUNNERS := 4

## Kits by side: {"away": kit, "home": kit}. Set by the play screen when a match starts.
var kits: Dictionary = {}
## Half inning now at bat (0 top: away bats, 1 bottom: home bats).
var batting_half := 0

var _event: Dictionary = {}
var _before := PackedStringArray(EMPTY)
var _seed := 0
var _venue: Dictionary = {}
var _cast: Node2D
var _shadows: Control
var _fx: Control
var _actors: Dictionary = {}
var _clock := 0.0
var _dressed := ""
var _fired: Dictionary = {}
var _feet: Array = []
var _release_point := Vector2.ZERO
var _throw_point := Vector2.ZERO
## PB-ANIM-001: seconds until the play screen shows its next play, or negative while it waits (4x, an offer, the
## end). Display only: the pitcher winds up and the batter loads ahead of the next play; the pace is unchanged.
var next_play_in: Callable
## Longest windup shown before a play, and the share of a release-to-release cycle left for the follow-through.
const MAX_LEAD := 0.9
const FOLLOW_SHARE := 0.45
## Pitch clip time from which the next batter starts his load.
const LOAD_FROM := 0.48
var _pitch_clip := -1.0
var _lead_from := -1.0
var _lead_span := 0.0
var _follow_rate := 0.0
var _last_release := 0.06
var _bat_from := 0.0
var _lead_lost_at := -1.0
const LEAD_GRACE := 0.25
## {"away"|"home": {"players": {card_id: player_id}, "positions": {position: card_id}}} from MatchDirector.roster().
var _roster: Dictionary = {}
var _at_bat := ""
var _pitching := ""
var _warm: Array = []


func _ready() -> void:
	super._ready()
	if not stadium_view:
		return
	_venue = Venue.venue()
	_base_points = _venue["bases"]
	_fielders = _venue["fielders"].duplicate()
	_shadows = _layer("Shadows")
	_shadows.draw.connect(_draw_shadows)
	_cast = Node2D.new()
	_cast.name = "Cast"
	_cast.y_sort_enabled = true
	add_child(_cast)
	_fx = _layer("Effects")
	_fx.draw.connect(_draw_fx)
	for position in _fielders:
		_actors[position] = _rig({"P": "pitcher", "C": "catcher"}.get(position, "fielder"))
	_actors["batter"] = _rig("batter")
	_actors["umpire"] = _rig("umpire")
	for index in RUNNERS:
		_actors["runner%d" % index] = _rig("runner")
	_actors["umpire"].set_kit(UMPIRE_KIT)
	resized.connect(_refresh_stage)
	visibility_changed.connect(_refresh_stage)
	set_process(true)
	_refresh_stage()


func _layer(layer_name: String) -> Control:
	var layer := Control.new()
	layer.name = layer_name
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(layer)
	return layer


## PB-VISUAL-002: every figure is a SpriteFigure: the common player's frames for generic players, the Build 35 rig
## parts for signature skins and for clips without frames.
func _rig(role: String) -> Node2D:
	var rig := SpriteFigure.new()
	rig.name = role.capitalize() + str(_cast.get_child_count())
	_cast.add_child(rig)
	rig.setup(role)
	return rig


func set_kits(value: Dictionary) -> void:
	kits = value
	_dressed = ""
	_refresh_stage()


## Who plays for each side, so figures can wear their players' skins. An empty roster keeps role skins.
func set_roster(roster: Dictionary) -> void:
	_roster = roster
	_refresh_stage()


## The batter now up and the pitcher on the mound (card instance ids); their sheets (the batter's as a runner too)
## are prepared ahead, one per frame.
func set_matchup(batter_id: String, pitcher_id: String) -> void:
	if batter_id == _at_bat and pitcher_id == _pitching:
		return
	_at_bat = batter_id
	_pitching = pitcher_id
	for pair in [[batter_id, "batter"], [batter_id, "runner"], [pitcher_id, "pitcher"]]:
		var role: String = pair[1]
		var skin := Skins.stage_skin(_player_of(pair[0]), role)
		_warm.append([skin, Library.spec()["roles"][role]["view"], role])


func _player_of(card_id: String) -> String:
	for side in _roster:
		var players: Dictionary = _roster[side].get("players", {})
		if players.has(card_id):
			return players[card_id]
	return ""


func _wear(rig: Node2D, card_id: String) -> void:
	var player := _player_of(card_id)
	rig.set_skin(Skins.stage_skin(player, rig.role))
	rig.set_player(player)


func show_snapshot(match_id: String, play: int, bases: PackedStringArray, labels: Dictionary,
		event: Dictionary = {}, animate_seconds: float = 0.0) -> void:
	var consecutive := _match_id == match_id and _play + 1 == play
	var new_play := _match_id != match_id or play != _play
	var previous := _bases
	var shown_clip := _pitch_clip
	super.show_snapshot(match_id, play, bases, labels, event, animate_seconds)
	if stadium_view:
		set_process(true)
	if not new_play or not consecutive or animate_seconds <= 0.0 or not event.has("outcome") \
			or event.get("bases_before", EMPTY) != previous:
		_refresh_stage()
		return
	_event = event
	_before = previous
	_seed = absi(hash("%s:%d" % [match_id, play]))
	_seconds = 0.0
	_duration = animate_seconds
	# A windup already under way carries on into this play's release.
	_lead_from = shown_clip if shown_clip >= 0.0 and shown_clip < _release_clip() else -1.0
	_bat_from = _load_clip(shown_clip) if _lead_from >= 0.0 else 0.0
	_lead_span = 0.0
	_lead_lost_at = -1.0
	_follow_rate = 0.0
	_last_release = _moment(RELEASE)
	_fired.clear()
	set_process(true)
	_refresh_stage()


func clear_motion() -> void:
	_event = {}
	super.clear_motion()
	if stadium_view:
		set_process(true)
		_refresh_stage()


func is_replaying() -> bool:
	return not _event.is_empty()


func _image_rect() -> Rect2:
	if _venue.is_empty():
		return Rect2(Vector2.ZERO, size)
	return Venue.image_rect(_venue, size)


func _offense_kit() -> Dictionary:
	var half: int = _event.get("half", batting_half) if is_replaying() else batting_half
	return _kit("away" if half == 0 else "home")


func _defense_kit() -> Dictionary:
	var half: int = _event.get("half", batting_half) if is_replaying() else batting_half
	return _kit("home" if half == 0 else "away")


func _kit(side: String) -> Dictionary:
	if kits.has(side):
		return kits[side]
	return Palette.kit(Color("#c8740f"), Color("#ffe08a")) if side == "home" else Palette.kit(Color("#40608f"), Color("#dfe8f5"))


func _process(delta: float) -> void:
	if not stadium_view:
		super._process(delta)
		return
	if not is_visible_in_tree():
		return
	_clock += delta
	if not _warm.is_empty():
		# One step per frame: decode a sheet's files, then build it on the next frame.
		var next: Array = _warm.front()
		if not Skins.fetch(next[0], next[1], "stage", next[2]):
			_warm.pop_front()
			Skins.warm(next[0], next[1], "stage", next[2])
	if is_replaying() or not _motion.is_empty() or not _reaction.is_empty():
		_seconds += delta
		_fire_sounds()
		if _seconds >= _duration:
			clear_motion()
			return
	_refresh_stage()


func _refresh_stage() -> void:
	if not stadium_view or _cast == null or size.x < 2.0 or size.y < 2.0:
		return
	_update_cast()
	queue_redraw()
	_shadows.queue_redraw()
	_fx.queue_redraw()


func _draw() -> void:
	if not stadium_view:
		super._draw()
		return
	var texture: Texture2D = _venue["texture"]
	var field := _image_rect()
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	var backdrop := texture.get_size() * maxf(size.x / texture.get_width(), size.y / texture.get_height())
	draw_texture_rect(texture, Rect2((size - backdrop) * 0.5, backdrop), false, _venue["backdrop_tint"])
	draw_texture_rect(texture, field, false)
	if field.position.y > 0.0:
		var seam := field.position.y
		var fade := minf(90.0, field.size.y * 0.14)
		draw_polygon(PackedVector2Array([Vector2(0, seam), Vector2(size.x, seam), Vector2(size.x, seam + fade),
			Vector2(0, seam + fade)]), PackedColorArray([Color(INK, 0.85), Color(INK, 0.85), Color(INK, 0.0), Color(INK, 0.0)]))


func _at(field: Rect2, anchor: Vector2) -> Vector2:
	return field.position + anchor * field.size


func _progress() -> float:
	return clampf(_seconds / maxf(_duration, 0.001), 0.0, 1.0) if is_replaying() else 1.0


## Seconds into the replay when the share `at` of it is reached.
func _moment(at: float) -> float:
	return at * _duration


## Poses, places and dresses every character for this frame.
func _update_cast() -> void:
	var field := _image_rect()
	var progress := _progress()
	_dress()
	_cast_skins()
	_feet.clear()
	_place_fielders(field, progress)
	_place_batter(field, progress)
	_place_runners(field, progress)
	var umpire: Node2D = _actors["umpire"]
	_put(umpire, field, _venue["umpire"], "umpire")
	umpire.pose("umpire", _clock)


func _dress() -> void:
	var offense := _offense_kit()
	var defense := _defense_kit()
	var signature := str([offense.get("main"), defense.get("main")])
	if signature == _dressed:
		return
	_dressed = signature
	for key in _actors:
		if key == "umpire":
			continue
		_actors[key].set_kit(offense if key == "batter" or key.begins_with("runner") else defense)


## Batter, pitcher and catcher in their players' skins; fielders keep the role skin unless the policy says otherwise.
func _cast_skins() -> void:
	var half: int = _event.get("half", batting_half) if is_replaying() else batting_half
	var defense: Dictionary = _roster.get("home" if half == 0 else "away", {}).get("positions", {})
	for position in _fielders:
		var card: String = defense.get(position, "")
		if position == "P":
			card = _event.get("pitcher_id", card) if is_replaying() else (_pitching if not _pitching.is_empty() else card)
		_wear(_actors[position], card)
	_wear(_actors["batter"], _event.get("batter_id", "") if is_replaying() else _at_bat)


## Places a character on an anchor at its role's height. Returns the foot point.
func _put(rig: Node2D, field: Rect2, anchor: Vector2, figure: String, facing := 1.0) -> Vector2:
	var foot := _at(field, anchor)
	var height := float(_venue["figures"][figure]) * field.size.y * Venue.depth_scale(_venue, anchor.y)
	rig.place(foot, height, facing)
	rig.visible = true
	_feet.append([foot, height, rig])
	return foot


func _place_fielders(field: Rect2, progress: float) -> void:
	var replaying := is_replaying()
	var outcome: String = _event.get("outcome", "")
	var chaser := _chaser()
	var target := _landing() if replaying else Vector2.ZERO
	for position in _fielders:
		var rig: Node2D = _actors[position]
		var anchor: Vector2 = _fielders[position]
		var idle_offset := float(absi(hash(position)) % 97) / 97.0
		if position == "P":
			_put(rig, field, anchor, "pitcher")
			_pitch_clip = _pitcher_clip()
			if _pitch_clip >= 0.0:
				if replaying and progress < RELEASE:
					# The pitched ball starts exactly where the hand is on the release frame.
					rig.pose("pitch", _release_clip())
					_release_point = rig.bone_point("hand_r")
				rig.pose("pitch", _pitch_clip)
				rig.set_expression("focus" if not replaying or progress < CONTACT else _pitcher_mood(outcome))
			else:
				rig.pose("set", _clock)
				rig.set_expression(_pitcher_mood(outcome) if replaying else "")
			continue
		if position == "C":
			_put(rig, field, anchor, "catcher")
			if replaying and outcome in ["strikeout", "walk"] and progress >= CONTACT - 0.05:
				rig.pose("catch", Library.event_time("back/catch", "catch") + _seconds - _moment(CONTACT + 0.04))
			else:
				rig.pose("crouch", _clock + idle_offset)
			continue
		if position != chaser or progress <= CONTACT:
			_put(rig, field, anchor, "fielder")
			rig.pose("ready", _clock + idle_offset)
			rig.set_expression("")
			continue
		# The fielder who plays the ball runs to it, catches or picks it up, then throws.
		var reach := 1.0 if outcome == "out" else 0.82
		var spot := anchor.lerp(target, smoothstep(CONTACT + 0.02, LANDING, progress) * reach)
		_put(rig, field, spot, "fielder")
		var catch_at := _moment(LANDING) - Library.event_time("front/catch", "catch")
		var throw_at := _moment(THROW) - Library.event_time("front/throw", "release")
		rig.set_expression("joy" if outcome == "out" and _seconds >= catch_at else "focus")
		if _seconds < catch_at:
			rig.pose("run", _clock)
		elif _seconds < throw_at or not _throws():
			rig.pose("catch", _seconds - catch_at)
		else:
			rig.pose("throw", _seconds - throw_at)
			if progress < THROW:
				_throw_point = rig.bone_point("hand_r")


func _release_clip() -> float:
	return Library.event_time("front/pitch", "release")


func _next_play_in() -> float:
	return float(next_play_in.call()) if next_play_in.is_valid() else -1.0


## PB-ANIM-001: the pitch clip time to show, or -1 for the set. In a replay the windup reaches the release at the
## replay's RELEASE share and the follow-through is fitted into the cycle; between plays the next windup starts
## from the set so that it reaches its release when the next play's replay does.
func _pitcher_clip() -> float:
	var release := _release_clip()
	var length := Library.clip_length("front/pitch")
	var next_in := _next_play_in()
	if is_replaying():
		var at := _moment(RELEASE)
		if _seconds < at:
			var from := _lead_from if _lead_from >= 0.0 else release - at
			return lerpf(from, release, _seconds / maxf(at, 0.001))
		if _follow_rate <= 0.0:
			_follow_rate = 1.0
			if next_in >= 0.0:
				_follow_rate = maxf(1.0, (length - release) / maxf(0.15, FOLLOW_SHARE * (next_in + _last_release)))
		var follow := release + (_seconds - at) * _follow_rate
		if follow < length:
			return follow
	if next_in < 0.0:
		# The play screen is about to show the play (or has stopped): hold a windup briefly, then go back to the set.
		if _lead_span > 0.0 and _pitch_clip >= 0.0 and _pitch_clip < release:
			if _lead_lost_at < 0.0:
				_lead_lost_at = _clock
			if _clock - _lead_lost_at < LEAD_GRACE:
				return _pitch_clip
		_lead_span = 0.0
		return -1.0
	_lead_lost_at = -1.0
	var to_release := next_in + _last_release
	if _lead_span <= 0.0:
		if to_release > MAX_LEAD:
			return -1.0
		_lead_span = to_release
	return release * clampf(1.0 - to_release / _lead_span, 0.0, 1.0)


## Swing clip time of the next batter's load for a pitch clip time: up to the stride as the pitcher comes through.
func _load_clip(pitch_clip: float) -> float:
	if pitch_clip < 0.0:
		return 0.0
	return Library.event_time("back/swing", "stride", 0.3) * smoothstep(LOAD_FROM, _release_clip(), pitch_clip)


## The pitcher's face once the ball is in play: pleased by outs, rattled by extra-base hits and home runs.
func _pitcher_mood(outcome: String) -> String:
	if outcome in ["strikeout", "out"]:
		return "joy"
	if outcome in ["double", "triple", "home_run"]:
		return "upset"
	return ""


func _throws() -> bool:
	var outcome: String = _event.get("outcome", "")
	return outcome in ["single", "double", "triple"] or (outcome == "out" and _chaser() in ["3B", "SS", "2B"])


func _place_batter(field: Rect2, progress: float) -> void:
	var rig: Node2D = _actors["batter"]
	var batter: String = _event.get("batter_id", "") if is_replaying() else ""
	if is_replaying() and progress >= RUN_START:
		for route in _motion:
			if route["id"] == batter:
				rig.visible = false
				return
		if _event["outcome"] == "home_run":
			rig.visible = false
			return
	_put(rig, field, _venue["batter_box"], "batter")
	if not is_replaying():
		var loading := _load_clip(_pitch_clip)
		if loading > 0.0:
			rig.pose("swing", loading)
			rig.set_expression("focus")
		else:
			rig.pose("stance", _clock)
			rig.set_expression("")
		return
	var outcome: String = _event["outcome"]
	var contact := _moment(CONTACT)
	var swing_from := contact - Library.event_time("back/swing", "contact")
	if _seconds < contact:
		rig.set_expression("focus")
	else:
		rig.set_expression("upset" if outcome in ["strikeout", "out"] else ("joy" if outcome != "walk" else ""))
	if _swings() and (_seconds >= swing_from or _bat_from > 0.0):
		if outcome in ["strikeout", "out"] and _seconds > contact + 0.45:
			rig.pose("slump", _seconds - contact - 0.45)
		else:
			# A batter who loaded before the play holds the load until the swing clock passes it.
			rig.pose("swing", maxf(_seconds - swing_from, _bat_from))
	elif outcome == "strikeout" and _seconds > contact + 0.2:
		rig.pose("slump", _seconds - contact - 0.2)
	elif _bat_from > 0.0 and _seconds < contact:
		# A take: the load eases back into the stance as the pitch arrives.
		rig.pose("swing", _bat_from * (1.0 - smoothstep(0.0, contact, _seconds)))
	else:
		rig.pose("stance", _clock)


func _swings() -> bool:
	var outcome: String = _event.get("outcome", "")
	return outcome != "walk" and not (outcome == "strikeout" and _seed % 3 == 0)


func _place_runners(field: Rect2, progress: float) -> void:
	var used := 0
	var moving: Array[String] = []
	if is_replaying():
		for route in _motion:
			moving.append(route["id"])
			var trip := _trip(route, progress)
			var path: PackedVector2Array = route["path"]
			var span := trip * (path.size() - 1)
			var index := mini(floori(span), path.size() - 2)
			var anchor := path[index].lerp(path[index + 1], span - index)
			# Off the field once home; a batter-runner appears when he leaves the box.
			if (trip >= 1.0 and route["to"] == 3) or (trip <= 0.0 and path[0] == _base_points[3]) or used >= RUNNERS:
				continue
			var left := path[index + 1].x < path[index].x
			var rig: Node2D = _actors["runner%d" % used]
			used += 1
			_wear(rig, route["id"])
			rig.set_expression("joy" if _event.get("outcome", "") == "home_run" else "focus")
			_put(rig, field, anchor, "runner", -1.0 if left else 1.0)
			rig.set_meta(&"label", _labels.get(route["id"], ""))
			rig.pose("run" if trip > 0.0 and trip < 1.0 else "lead", _clock * (1.0 if trip < 1.0 else 0.5))
	var shown := _before if is_replaying() and _event.get("half_ended", false) else _bases
	for index in 3:
		var runner: String = shown[index]
		if runner.is_empty() or runner in moving or used >= RUNNERS:
			continue
		var rig: Node2D = _actors["runner%d" % used]
		used += 1
		_wear(rig, runner)
		rig.set_expression("")
		# Leading off toward the next base: first and second face right-to-left on screen, third faces home.
		_put(rig, field, _base_points[index], "runner", -1.0 if index < 2 else 1.0)
		rig.set_meta(&"label", _labels.get(runner, ""))
		rig.pose("lead", _clock + index * 0.3)
	for index in range(used, RUNNERS):
		_actors["runner%d" % index].visible = false


## Each runner moves at the same pace, so a runner going one base arrives before one going home.
func _trip(route: Dictionary, progress: float) -> float:
	var bases := float(route["path"].size() - 1)
	var start := RUN_START if _event.get("outcome", "") != "home_run" else LANDING
	var span := minf(0.16 * bases + 0.08, 0.97 - start)
	return smoothstep(0.0, 1.0, clampf((progress - start) / span, 0.0, 1.0))


func _chaser() -> String:
	var outcome: String = _event.get("outcome", "")
	if outcome in ["strikeout", "walk", "home_run"] or not is_replaying():
		return ""
	if outcome == "out":
		return ["3B", "SS", "2B", "1B", "LF", "CF", "RF"][_seed % 7]
	return ["LF", "CF", "RF"][_seed % 3]


func _landing() -> Vector2:
	var outcome: String = _event.get("outcome", "")
	var chaser := _chaser()
	var side := float(_seed % 3) - 1.0
	match outcome:
		"out":
			return _fielders[chaser] + Vector2(0.0, 0.006)
		"single":
			return _fielders[chaser].lerp(_base_points[1], 0.35) + Vector2(side * 0.02, 0.0)
		"double", "triple":
			var gap := 0.075 if outcome == "double" else 0.11
			return _fielders[chaser] + Vector2(gap * (side if side != 0.0 else 1.0), -0.018)
		"home_run":
			return Vector2(0.5 + side * 0.17, float(_venue["fence_y"]))
	return _base_points[3]


## Sound moments of the replay, each raised once per plate appearance.
func _fire_sounds() -> void:
	var outcome: String = _event.get("outcome", "")
	var progress := _progress()
	var moments := [[RELEASE, "pitch_release"]]
	if outcome in ["strikeout", "walk"]:
		moments.append([CONTACT + 0.04, "mitt_catch"])
		if outcome == "strikeout":
			moments.append([CONTACT + 0.1, "strikeout_call"])
	else:
		moments.append([CONTACT, "bat_contact"])
		moments.append([CONTACT + 0.03, "crowd_roar" if outcome == "home_run" else ("crowd_cheer" if outcome != "out" else "")])
		if outcome == "out":
			moments.append([LANDING, "glove_catch"])
		if outcome == "home_run":
			moments.append([LANDING, "home_run_fanfare"])
		if _throws():
			moments.append([THROW, "throw"])
	for index in _motion.size():
		if _motion[index]["to"] == 3:
			moments.append([_arrival(_motion[index]), "run_scored"])
	for index in moments.size():
		var moment: Array = moments[index]
		var key := "%d:%s" % [index, moment[1]]
		if progress >= moment[0] and not _fired.has(key):
			_fired[key] = true
			if not str(moment[1]).is_empty():
				sound_event.emit(moment[1])


func _arrival(route: Dictionary) -> float:
	var start := RUN_START if _event.get("outcome", "") != "home_run" else LANDING
	var bases := float(route["path"].size() - 1)
	return start + minf(0.16 * bases + 0.08, 0.97 - start)


func _draw_shadows() -> void:
	for foot in _feet:
		var height: float = foot[1]
		if _venue.get("frame_shadows", false) and foot[2].uses_frames():
			# The common player's frames carry their own rendered shadow.
			continue
		_ellipse(_shadows, foot[0], Vector2(height * 0.2, height * 0.05), Color(0, 0, 0, 0.32))


func _draw_fx() -> void:
	var field := _image_rect()
	_draw_labels()
	if is_replaying():
		_draw_ball(field, _progress())
		_draw_scores(field, _progress())


## Batting-order badges above the runners.
func _draw_labels() -> void:
	var font := get_theme_default_font()
	for index in RUNNERS:
		var rig: Node2D = _actors["runner%d" % index]
		var label: String = rig.get_meta(&"label", "")
		if not rig.visible or label.is_empty():
			continue
		var height := absf(rig.scale.y) * float(Library.spec()["reference_height"])
		var font_size := int(clampf(height * 0.2, 11.0, 20.0))
		var badge := rig.position + Vector2(0, -height * 1.04)
		_fx.draw_circle(badge, font_size * 0.72, Color(_offense_kit()["accent"]), true, -1, true)
		_fx.draw_circle(badge, font_size * 0.72, INK, false, 1.5, true)
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		_fx.draw_string(font, badge + Vector2(-width * 0.5, font_size * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)


func _draw_ball(field: Rect2, progress: float) -> void:
	var outcome: String = _event["outcome"]
	var batter: Node2D = _actors["batter"]
	var plate := _at(field, _base_points[3]) - Vector2(0, field.size.y * 0.03)
	var release := _release_point if _release_point != Vector2.ZERO else _at(field, _fielders["P"]) - Vector2(0, field.size.y * 0.05)
	var radius := maxf(3.0, field.size.y * 0.0072)
	if progress < RELEASE:
		return
	if progress < CONTACT:
		var q := (progress - RELEASE) / (CONTACT - RELEASE)
		_ball(release.lerp(plate, q), radius * lerpf(0.8, 1.15, q))
		return
	if outcome in ["strikeout", "walk"]:
		var mitt: Vector2 = _actors["C"].bone_point("hand_l")
		if progress < CONTACT + 0.04:
			_ball(plate.lerp(mitt, (progress - CONTACT) / 0.04), radius * 1.15)
		return
	if progress < CONTACT + 0.03 and batter.visible:
		_swing_flash(batter, (progress - CONTACT) / 0.03, radius)
	var landing := _at(field, _landing())
	var arc: float = {"out": 0.02 if _seed % 7 < 4 else 0.15, "single": 0.05, "double": 0.11, "triple": 0.12,
		"home_run": 0.34}.get(outcome, 0.05) * field.size.y
	if progress < LANDING:
		var q := (progress - CONTACT) / (LANDING - CONTACT)
		var at := plate.lerp(landing, q) - Vector2(0, sin(q * PI) * arc)
		if outcome == "home_run":
			_ball(at, radius * lerpf(1.1, 0.55, q))
			_trail(plate, landing, arc, q, radius)
		else:
			_fx.draw_circle(plate.lerp(landing, q), radius * 0.8, Color(0, 0, 0, 0.25), true, -1, true)
			_ball(at, radius * lerpf(1.1, 0.85, q))
		return
	if outcome == "home_run":
		_burst(landing, (progress - LANDING) / (1.0 - LANDING), field.size.y)
		return
	if not _throws():
		return
	# Return throw from the fielder's hand: a ground out goes to first, a hit comes back to second base.
	var chaser: Node2D = _actors[_chaser()]
	var holder: Vector2 = chaser.bone_point("hand_r") if progress < THROW else _throw_point
	var to_base := _at(field, _base_points[0 if outcome == "out" else 1])
	var throw := clampf((progress - THROW) / 0.14, 0.0, 1.0)
	if throw >= 1.0:
		return
	if throw <= 0.0:
		_ball(chaser.bone_point("hand_l"), radius)
		return
	_ball(holder.lerp(to_base, throw) - Vector2(0, sin(throw * PI) * field.size.y * 0.02), radius)


## A short bright arc along the bat at contact.
func _swing_flash(batter: Node2D, q: float, radius: float) -> void:
	var grip: Vector2 = batter.bone_point("hand_r")
	var tip: Vector2 = batter.bat_tip()
	_fx.draw_line(grip, tip, Color(1.0, 0.95, 0.75, 0.7 * (1.0 - q)), radius * 1.4, true)
	_fx.draw_circle(tip, radius * (1.6 + q * 2.4), Color(1.0, 0.92, 0.6, 0.5 * (1.0 - q)), true, -1, true)


func _ball(at: Vector2, radius: float) -> void:
	var art: Dictionary = _actors["P"].ball_art() if _actors.has("P") else {}
	if not art.is_empty():
		# A character's own ball (dice, a dumpling...): drawn a little larger and tumbling along its path.
		var region: Rect2 = art["region"]
		var side := radius * 2.8
		var extent := region.size * (side / maxf(region.size.x, region.size.y))
		_fx.draw_set_transform(at, _seconds * 9.0, Vector2.ONE)
		_fx.draw_texture_rect_region(art["texture"], Rect2(-extent * 0.5, extent), region)
		_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	_fx.draw_circle(at, radius + 1.5, INK, true, -1, true)
	_fx.draw_circle(at, radius, Color("#fff8e6"), true, -1, true)
	_fx.draw_arc(at, radius * 0.62, -0.9, 0.9, 6, Color("#d0464f"), 1.0, true)


func _trail(from: Vector2, to: Vector2, arc: float, q: float, radius: float) -> void:
	for step in 4:
		var back := maxf(0.0, q - 0.04 * (step + 1))
		var at := from.lerp(to, back) - Vector2(0, sin(back * PI) * arc)
		_fx.draw_circle(at, radius * (0.8 - step * 0.15), Color(1.0, 0.86, 0.45, 0.45 - step * 0.1), true, -1, true)


func _burst(at: Vector2, q: float, unit: float) -> void:
	if q <= 0.0 or q >= 1.0:
		return
	var kit := _offense_kit()
	var colors: Array[Color] = [kit["main"].lightened(0.25), kit["accent"], Color("#ffd679")]
	for shell in 3:
		var local := clampf(q * 1.6 - shell * 0.25, 0.0, 1.0)
		if local <= 0.0 or local >= 1.0:
			continue
		var centre := at + Vector2((shell - 1) * unit * 0.12, -unit * (0.05 + 0.07 * ((_seed >> shell) % 3)))
		var reach := unit * 0.09 * sqrt(local)
		var fade := Color(colors[shell], 1.0 - local)
		for spark in 14:
			var direction := Vector2.from_angle(TAU * spark / 14.0 + shell)
			_fx.draw_line(centre + direction * reach * 0.55, centre + direction * reach, fade, 2.4, true)


## "+1" rises above home plate for each runner that has crossed it.
func _draw_scores(field: Rect2, progress: float) -> void:
	var font := get_theme_default_font()
	var home := _at(field, _base_points[3])
	var kit := _offense_kit()
	var count := 0
	for route in _motion:
		if route["to"] != 3:
			continue
		var arrival := _arrival(route)
		if progress < arrival:
			continue
		count += 1
		var rise := clampf((progress - arrival) / 0.2, 0.0, 1.0)
		var at := home + Vector2(-24 + count * 14, -field.size.y * (0.05 + 0.06 * rise))
		var font_size := int(clampf(field.size.y * 0.045, 18.0, 40.0))
		_fx.draw_string_outline(font, at, "+1", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, INK)
		_fx.draw_string(font, at, "+1", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(kit["accent"], 1.0 - rise * 0.3))


func _ellipse(canvas: CanvasItem, at: Vector2, radii: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for step in 18:
		points.append(at + Vector2.from_angle(TAU * step / 18.0) * radii)
	canvas.draw_colored_polygon(points, color)
