extends "res://scripts/ui/runner_field.gd"
## Portrait broadcast stage for the automatic match. It keeps RunnerField's snapshot contract (show_snapshot,
## clear_motion, visual_destination, _bases, _base_points, _fielders) and adds team-coloured temporary SD
## figures and a short replay of the committed plate appearance: pitch, swing, batted ball, fielder and runners.
## Every visual choice comes from hash(match_id, plate appearance); the engine's numbers are never read or used.

const Palette := preload("res://scripts/ui/match/team_palette.gd")
## Share of the source image that must stay visible across the stage width and height.
const VISIBLE_WIDTH := 0.5
const VISIBLE_HEIGHT := 0.5
## Outer fielders move in so the narrower portrait crop keeps all nine on screen.
const PORTRAIT_FIELDERS := {
	"LF": [0.31, 0.615], "CF": [0.5, 0.588], "RF": [0.69, 0.615],
	"3B": [0.288, 0.7], "1B": [0.712, 0.7], "SS": [0.405, 0.656], "2B": [0.595, 0.656],
	"P": [0.5, 0.716], "C": [0.5, 0.94],
}
const BATTER_BOX := Vector2(0.468, 0.866)
const UMPIRE := Vector2(0.514, 0.985)
const FENCE_Y := 0.47
const BAT := Color("#d9a66b")
const LEATHER := Color("#6b3d1f")
const UMPIRE_KIT := {"main": Color("#22324a"), "accent": Color("#8aa0bd"), "pants": Color("#58667a"),
	"dark": Color("#111a28"), "light": Color("#8aa0bd")}
## Replay timeline as shares of the motion time.
const RELEASE := 0.1
const CONTACT := 0.2
const LANDING := 0.58
const RUN_START := 0.25

## Kits by side: {"away": kit, "home": kit}. Set by the play screen when a match starts.
var kits: Dictionary = {}
## Half inning now at bat (0 top: away bats, 1 bottom: home bats).
var batting_half := 0

var _event: Dictionary = {}
var _before := PackedStringArray(EMPTY)
var _seed := 0


func _ready() -> void:
	super._ready()
	if stadium_view:
		for position in PORTRAIT_FIELDERS:
			var point: Array = PORTRAIT_FIELDERS[position]
			_fielders[position] = Vector2(point[0], point[1])


func set_kits(value: Dictionary) -> void:
	kits = value
	queue_redraw()


func show_snapshot(match_id: String, play: int, bases: PackedStringArray, labels: Dictionary,
		event: Dictionary = {}, animate_seconds: float = 0.0) -> void:
	var consecutive := _match_id == match_id and _play + 1 == play
	var new_play := _match_id != match_id or play != _play
	var previous := _bases
	super.show_snapshot(match_id, play, bases, labels, event, animate_seconds)
	if not new_play or not consecutive or animate_seconds <= 0.0 or not event.has("outcome") \
			or event.get("bases_before", EMPTY) != previous:
		return
	_event = event
	_before = previous
	_seed = absi(hash("%s:%d" % [match_id, play]))
	_seconds = 0.0
	_duration = animate_seconds
	set_process(true)


func clear_motion() -> void:
	_event = {}
	super.clear_motion()


func is_replaying() -> bool:
	return not _event.is_empty()


func _image_rect() -> Rect2:
	var source := STADIUM.get_size()
	var scale := minf(size.x / (source.x * VISIBLE_WIDTH), size.y / (source.y * VISIBLE_HEIGHT))
	var drawn := source * scale
	var top := size.y - drawn.y
	if top > 0.0:
		top *= 0.72
	return Rect2(Vector2((size.x - drawn.x) * 0.5, top), drawn)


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


func _draw() -> void:
	if not stadium_view:
		super._draw()
		return
	var field := _image_rect()
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	var backdrop := STADIUM.get_size() * maxf(size.x / STADIUM.get_width(), size.y / STADIUM.get_height())
	draw_texture_rect(STADIUM, Rect2((size - backdrop) * 0.5, backdrop), false, Color("#3a5271"))
	draw_texture_rect(STADIUM, field, false)
	if field.position.y > 0.0:
		var seam := field.position.y
		var fade := minf(90.0, field.size.y * 0.14)
		draw_polygon(PackedVector2Array([Vector2(0, seam), Vector2(size.x, seam), Vector2(size.x, seam + fade),
			Vector2(0, seam + fade)]), PackedColorArray([Color(INK, 0.85), Color(INK, 0.85), Color(INK, 0.0), Color(INK, 0.0)]))
	var progress := clampf(_seconds / maxf(_duration, 0.001), 0.0, 1.0) if is_replaying() else 1.0
	var figures: Array = []
	_collect_fielders(figures, field, progress)
	_collect_batter(figures, field, progress)
	_collect_runners(figures, field, progress)
	figures.append({"foot": _at(field, UMPIRE), "height": field.size.y * 0.08, "kit": UMPIRE_KIT, "pose": "ump"})
	figures.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["foot"].y < b["foot"].y)
	for figure in figures:
		_figure(figure["foot"], figure["height"], figure["kit"], figure["pose"], figure.get("t", 0.0),
			figure.get("face", 1.0), figure.get("label", ""))
	if is_replaying():
		_draw_ball(field, progress)
		_draw_scores(field, progress)


func _at(field: Rect2, anchor: Vector2) -> Vector2:
	return field.position + anchor * field.size


func _scale_at(anchor: Vector2) -> float:
	return lerpf(0.84, 1.0, clampf((anchor.y - 0.58) / 0.36, 0.0, 1.0))


func _collect_fielders(figures: Array, field: Rect2, progress: float) -> void:
	var kit := _defense_kit()
	var target := _landing() if is_replaying() else Vector2.ZERO
	var chaser := _chaser()
	for position in _fielders:
		var anchor: Vector2 = _fielders[position]
		var pose := "ready"
		var t := 0.0
		var height := field.size.y * 0.058 * _scale_at(anchor)
		if position == "P":
			pose = "pitch"
			t = clampf(progress / CONTACT, 0.0, 1.0) if is_replaying() else 0.0
			height *= 1.22
		elif position == "C":
			pose = "catch"
			height *= 1.3
		elif position == chaser and progress > CONTACT:
			var reach := 1.0 if _event["outcome"] == "out" else 0.82
			anchor = anchor.lerp(target, smoothstep(CONTACT + 0.02, LANDING, progress) * reach)
			pose = "run" if progress < LANDING else "ready"
			t = progress * 9.0
		figures.append({"foot": _at(field, anchor), "height": height, "kit": kit, "pose": pose, "t": t})


func _collect_batter(figures: Array, field: Rect2, progress: float) -> void:
	var batter: String = _event.get("batter_id", "") if is_replaying() else ""
	if is_replaying() and progress >= RUN_START:
		for route in _motion:
			if route["id"] == batter:
				return
		if _event["outcome"] == "home_run":
			return
	var pose := "stance"
	var t := 0.0
	if is_replaying():
		var outcome: String = _event["outcome"]
		var swings := outcome != "walk" and not (outcome == "strikeout" and _seed % 3 == 0)
		if swings and progress > CONTACT - 0.05:
			pose = "swing"
			t = clampf((progress - CONTACT + 0.05) / 0.09, 0.0, 1.0)
		if outcome in ["strikeout", "out"] and progress > 0.42:
			pose = "slump"
	figures.append({"foot": _at(field, BATTER_BOX), "height": field.size.y * 0.078, "kit": _offense_kit(),
		"pose": pose, "t": t})


func _collect_runners(figures: Array, field: Rect2, progress: float) -> void:
	var kit := _offense_kit()
	var height := field.size.y * 0.064
	var moving: Array[String] = []
	if is_replaying():
		for route in _motion:
			moving.append(route["id"])
			var trip := _trip(route, progress)
			var path: PackedVector2Array = route["path"]
			var span := trip * (path.size() - 1)
			var index := mini(floori(span), path.size() - 2)
			var anchor := path[index].lerp(path[index + 1], span - index)
			if trip >= 1.0 and route["to"] == 3:
				continue
			var left := path[index + 1].x < path[index].x
			figures.append({"foot": _at(field, anchor), "height": height, "kit": kit,
				"pose": "run" if trip > 0.0 and trip < 1.0 else "ready", "t": progress * 11.0,
				"face": -1.0 if left else 1.0, "label": _labels.get(route["id"], "")})
	var shown := _before if is_replaying() and _event.get("half_ended", false) else _bases
	for index in 3:
		var runner: String = shown[index]
		if not runner.is_empty() and runner not in moving:
			figures.append({"foot": _at(field, _base_points[index]), "height": height, "kit": kit,
				"pose": "ready", "label": _labels.get(runner, "")})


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
			return Vector2(0.5 + side * 0.17, FENCE_Y)
	return _base_points[3]


func _draw_ball(field: Rect2, progress: float) -> void:
	var outcome: String = _event["outcome"]
	var pitcher: Vector2 = _fielders["P"]
	var release := _at(field, pitcher) - Vector2(0, field.size.y * 0.05)
	var plate := _at(field, _base_points[3]) - Vector2(0, field.size.y * 0.03)
	var radius := maxf(3.0, field.size.y * 0.0075)
	if progress < RELEASE:
		return
	if progress < CONTACT:
		var q := (progress - RELEASE) / (CONTACT - RELEASE)
		_ball(release.lerp(plate, q), radius * lerpf(0.8, 1.15, q))
		return
	if outcome in ["strikeout", "walk"]:
		var mitt := _at(field, _fielders["C"]) - Vector2(0, field.size.y * 0.035)
		if outcome == "walk":
			mitt.x += field.size.y * 0.03
		_ball(plate.lerp(mitt, clampf((progress - CONTACT) / 0.04, 0.0, 1.0)), radius * 1.15)
		return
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
			draw_circle(plate.lerp(landing, q), radius * 0.8, Color(0, 0, 0, 0.25), true, -1, true)
			_ball(at, radius * lerpf(1.1, 0.85, q))
		return
	if outcome == "home_run":
		_burst(landing, (progress - LANDING) / (1.0 - LANDING), field.size.y)
		return
	# Return throw: a ground out goes to first, a hit comes back to second base.
	var catcher := _chaser()
	var holder := _at(field, _fielders[catcher].lerp(_landing(), 1.0 if outcome == "out" else 0.82))
	var to_base := _at(field, _base_points[0 if outcome == "out" and catcher in ["3B", "SS", "2B"] else 1])
	var throw := clampf((progress - 0.66) / 0.14, 0.0, 1.0)
	if outcome == "out" and catcher in ["LF", "CF", "RF"]:
		throw = 0.0
	if throw >= 1.0:
		return
	_ball(holder.lerp(to_base, throw) - Vector2(0, sin(throw * PI) * field.size.y * 0.02), radius)


func _ball(at: Vector2, radius: float) -> void:
	draw_circle(at, radius + 1.5, INK, true, -1, true)
	draw_circle(at, radius, Color("#fff8e6"), true, -1, true)
	draw_arc(at, radius * 0.62, -0.9, 0.9, 6, Color("#d0464f"), 1.0, true)


func _trail(from: Vector2, to: Vector2, arc: float, q: float, radius: float) -> void:
	for step in 4:
		var back := maxf(0.0, q - 0.04 * (step + 1))
		var at := from.lerp(to, back) - Vector2(0, sin(back * PI) * arc)
		draw_circle(at, radius * (0.8 - step * 0.15), Color(1.0, 0.86, 0.45, 0.45 - step * 0.1), true, -1, true)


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
			draw_line(centre + direction * reach * 0.55, centre + direction * reach, fade, 2.4, true)


## "+1" rises above home plate for each runner that has crossed it.
func _draw_scores(field: Rect2, progress: float) -> void:
	var font := get_theme_default_font()
	var home := _at(field, _base_points[3])
	var kit := _offense_kit()
	var count := 0
	for route in _motion:
		if route["to"] != 3:
			continue
		var arrival := RUN_START if _event.get("outcome", "") != "home_run" else LANDING
		var bases := float(route["path"].size() - 1)
		arrival += minf(0.16 * bases + 0.08, 0.97 - arrival)
		if progress < arrival:
			continue
		count += 1
		var rise := clampf((progress - arrival) / 0.2, 0.0, 1.0)
		var at := home + Vector2(-24 + count * 14, -field.size.y * (0.05 + 0.06 * rise))
		var font_size := int(clampf(field.size.y * 0.045, 18.0, 40.0))
		draw_string_outline(font, at, "+1", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, INK)
		draw_string(font, at, "+1", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(kit["accent"], 1.0 - rise * 0.3))


func _ellipse(at: Vector2, radii: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for step in 18:
		points.append(at + Vector2.from_angle(TAU * step / 18.0) * radii)
	draw_colored_polygon(points, color)


## A temporary SD figure in club colours. Poses: ready, pitch, stance, swing, slump, catch, run, ump.
## t is the pose's own progress (pitch and swing) or a running phase (run).
func _figure(foot: Vector2, h: float, kit: Dictionary, pose: String, t := 0.0, face := 1.0, label := "") -> void:
	var main: Color = kit["main"]
	var accent: Color = kit["accent"]
	var pants: Color = kit["pants"]
	var dark: Color = kit["dark"]
	var crouch := pose in ["catch", "ump"]
	_ellipse(foot, Vector2(h * 0.27, h * 0.07), Color(0, 0, 0, 0.34))
	var hip := foot + Vector2(0, -h * (0.22 if crouch else 0.34))
	var neck := hip + Vector2(0, -h * (0.24 if crouch else 0.28))
	var stride := sin(t * TAU) * h * 0.12 if pose == "run" else 0.0
	var feet := [foot + Vector2(-h * 0.1 - stride, 0), foot + Vector2(h * 0.1 + stride, 0)]
	if crouch:
		feet = [foot + Vector2(-h * 0.17, 0), foot + Vector2(h * 0.17, 0)]
	if pose in ["stance", "swing"]:
		feet = [foot + Vector2(-h * 0.15, 0), foot + Vector2(h * 0.13, -h * 0.01)]
	for index in 2:
		var side := -1.0 if index == 0 else 1.0
		var knee := hip.lerp(feet[index], 0.5) + Vector2(side * h * (0.1 if crouch else 0.02), 0)
		draw_polyline(PackedVector2Array([hip + Vector2(side * h * 0.07, 0), knee, feet[index]]), pants, h * 0.12, true)
		_ellipse(feet[index] + Vector2(side * h * 0.02, -h * 0.02), Vector2(h * 0.07, h * 0.04), Color("#1a2233"))
	var torso := PackedVector2Array([neck + Vector2(-h * 0.17, 0), neck + Vector2(h * 0.17, 0),
		hip + Vector2(h * 0.14, 0), hip + Vector2(-h * 0.14, 0)])
	draw_colored_polygon(torso, main)
	draw_line(neck + Vector2(0, h * 0.02), hip, accent, maxf(1.0, h * 0.035), true)
	draw_line(hip + Vector2(-h * 0.14, 0), hip + Vector2(h * 0.14, 0), dark, maxf(1.0, h * 0.04), true)
	if pose == "catch":
		draw_colored_polygon(PackedVector2Array([neck + Vector2(-h * 0.12, h * 0.02), neck + Vector2(h * 0.12, h * 0.02),
			hip + Vector2(h * 0.1, -h * 0.03), hip + Vector2(-h * 0.1, -h * 0.03)]), dark)
	var shoulders := [neck + Vector2(-h * 0.15, h * 0.03), neck + Vector2(h * 0.15, h * 0.03)]
	var hands := _hands(pose, t, h, neck, hip, face)
	for index in 2:
		draw_line(shoulders[index], hands[index], main.darkened(0.08), h * 0.085, true)
		draw_circle(hands[index], h * 0.045, Palette.SKIN, true, -1, true)
	if pose in ["ready", "pitch", "catch"] and kit != UMPIRE_KIT:
		draw_circle(hands[0], h * (0.08 if pose == "catch" else 0.06), LEATHER, true, -1, true)
	if pose in ["stance", "swing"]:
		var grip: Vector2 = hands[1]
		var angle := -2.2 if pose == "stance" else lerpf(-2.2, 0.9, t)
		var direction := Vector2.from_angle(angle) * Vector2(face, 1.0)
		draw_line(grip, grip + direction * h * 0.5, BAT, maxf(2.0, h * 0.055), true)
	var bow := h * 0.04 if pose == "slump" else 0.0
	var head := neck + Vector2(0, -h * 0.14 + bow)
	var radius := h * 0.165
	draw_circle(head + Vector2(0, 1.5), radius + 1.5, Color(INK, 0.6), true, -1, true)
	draw_circle(head, radius, Palette.SKIN, true, -1, true)
	var cap := PackedVector2Array()
	for step in 13:
		cap.append(head + Vector2.from_angle(PI + PI * step / 12.0) * radius * 1.04)
	draw_colored_polygon(cap, dark if crouch else main)
	draw_line(head + Vector2(-radius * 0.2 * face, -radius * 0.1), head + Vector2(radius * 1.25 * face, -radius * 0.05),
		dark, maxf(1.5, radius * 0.32), true)
	if crouch:
		for bar in 3:
			var y := head.y + radius * (0.1 + bar * 0.25)
			draw_line(Vector2(head.x - radius * 0.7, y), Vector2(head.x + radius * 0.7, y), Color(INK, 0.8), 1.2, true)
	if not label.is_empty():
		var font := get_theme_default_font()
		var font_size := int(clampf(h * 0.3, 10.0, 18.0))
		var badge := head + Vector2(0, -radius * 1.9)
		draw_circle(badge, font_size * 0.72, accent, true, -1, true)
		draw_circle(badge, font_size * 0.72, INK, false, 1.5, true)
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, badge + Vector2(-width * 0.5, font_size * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)


func _hands(pose: String, t: float, h: float, neck: Vector2, hip: Vector2, face: float) -> Array:
	match pose:
		"pitch":
			if t < 0.5:
				var lift := t * 2.0
				return [neck + Vector2(-h * 0.12, h * 0.12 - lift * h * 0.1), neck + Vector2(h * 0.26, -h * 0.02 - lift * h * 0.2)]
			var follow := (t - 0.5) * 2.0
			return [neck + Vector2(-h * 0.2, h * 0.18), neck + Vector2(h * 0.26 - follow * h * 0.42, -h * 0.22 + follow * h * 0.42)]
		"stance":
			return [neck + Vector2(h * 0.08 * face, h * 0.02), neck + Vector2(h * 0.13 * face, -h * 0.01)]
		"swing":
			var reach := Vector2.from_angle(lerpf(-2.4, 0.6, t)) * h * 0.2
			return [neck + Vector2(0, h * 0.12) + reach * Vector2(face, 1.0) * 0.8, neck + Vector2(0, h * 0.1) + reach * Vector2(face, 1.0)]
		"slump":
			return [hip + Vector2(-h * 0.17, -h * 0.02), hip + Vector2(h * 0.17, -h * 0.02)]
		"catch":
			return [neck + Vector2(-h * 0.04, h * 0.14), hip + Vector2(h * 0.18, -h * 0.02)]
		"ump":
			return [hip + Vector2(-h * 0.16, h * 0.02), hip + Vector2(h * 0.16, h * 0.02)]
		"run":
			var swing := sin(t * TAU) * h * 0.13
			return [neck + Vector2(-h * 0.18 + swing, h * 0.18), neck + Vector2(h * 0.18 + swing, h * 0.18)]
	return [hip + Vector2(-h * 0.2, -h * 0.07), hip + Vector2(h * 0.2, -h * 0.07)]
