extends Control
## Key-moment layer over the broadcast stage: a player cut-in for home runs, walk-offs and big scoring plays,
## and a short band when a half inning ends. It shows only committed facts (name, card portrait, runs and the
## batter's home runs in this match); distance, exit speed and season totals are not in the engine and never shown.

const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Hud := preload("res://scripts/ui/match/match_hud.gd")
const INK := Color("#07172d")
const SLIDE := 0.16
const FADE := 0.15

var _cue: Dictionary = {}
var _info: Dictionary = {}
var _seconds := 0.0
var _title: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = Tokens.title_font(get_theme_default_font())
	set_process(false)


## info: name, portrait (Texture2D), kit, home_runs, inning_change (seconds), inning, bottom.
func play(cue: Dictionary, info: Dictionary) -> void:
	_cue = cue
	_info = info
	_seconds = 0.0
	set_process(not cue.is_empty() and float(cue.get("hold", 0.0)) > 0.0)
	queue_redraw()


func clear() -> void:
	_cue = {}
	set_process(false)
	queue_redraw()


func is_showing_cut_in() -> bool:
	var window := _cut_in_window()
	return window.y > window.x and _seconds >= window.x and _seconds < window.y


func _process(delta: float) -> void:
	_seconds += delta
	if _seconds >= float(_cue.get("hold", 0.0)):
		clear()
	else:
		queue_redraw()


func _cut_in_window() -> Vector2:
	if _cue.is_empty() or not _cue.get("cut_in", false) or float(_cue.get("motion", 0.0)) <= 0.0:
		return Vector2.ZERO
	var start := float(_cue["motion"]) * (0.56 if _cue["kind"] in ["home_run", "walk_off"] else 0.62)
	var finish := float(_cue["hold"]) - _inning_seconds() - 0.05
	return Vector2(start, finish)


func _inning_seconds() -> float:
	return float(_info.get("inning_change", 0.0)) if _cue.get("half_ended", false) and not _cue.get("walk_off", false) else 0.0


func _draw() -> void:
	if _cue.is_empty():
		return
	var window := _cut_in_window()
	if window.y > window.x and _seconds >= window.x and _seconds < window.y:
		_draw_cut_in(_seconds - window.x, window.y - window.x)
	var inning := _inning_seconds()
	var hold := float(_cue["hold"])
	if inning > 0.0 and float(_cue.get("motion", 0.0)) > 0.0 and _seconds >= hold - inning:
		_draw_inning_band((_seconds - hold + inning) / inning)


func _korean() -> bool:
	return TranslationServer.get_locale().begins_with("ko")


func _headline() -> String:
	var runs := int(_cue.get("runs", 0))
	if _cue.get("walk_off", false):
		return "끝내기!" if _korean() else "WALK-OFF!"
	if _cue["kind"] == "home_run":
		if runs >= 4:
			return "만루 홈런!" if _korean() else "GRAND SLAM!"
		return tr("Home Run") + "!"
	return ("%d점 득점" % runs) if _korean() else ("%d RUNS SCORE" % runs)


func _detail() -> String:
	var runs := int(_cue.get("runs", 0))
	var parts := PackedStringArray()
	if _cue["kind"] == "home_run" or (_cue.get("walk_off", false) and _cue.get("outcome") == "home_run"):
		var count := int(_info.get("home_runs", 0))
		if count > 0:
			parts.append(("이번 경기 %d호" % count) if _korean() else ("HR #%d TODAY" % count))
	parts.append(("%d점" % runs) if _korean() else ("%d R" % runs))
	if _cue.get("lead_change", false) and not _cue.get("walk_off", false):
		parts.append("역전" if _korean() else "LEAD CHANGE")
	return "  ·  ".join(parts)


func _draw_cut_in(elapsed: float, length: float) -> void:
	if not _info.get("cut_in_art", {}).is_empty():
		_draw_art_cut_in(elapsed, length, _info["cut_in_art"])
		return
	var kit: Dictionary = _info.get("kit", {})
	var main: Color = kit.get("main", Color("#c8740f"))
	var accent: Color = kit.get("accent", Tokens.GOLD)
	if kit.get("road", false):
		main = accent.darkened(0.15)
		accent = Color.WHITE
	var enter := clampf(elapsed / SLIDE, 0.0, 1.0)
	var fade := clampf((length - elapsed) / FADE, 0.0, 1.0)
	var shift := (1.0 - ease(enter, 0.4)) * -size.x
	var band_height := clampf(size.y * 0.22, 118.0, 196.0)
	var top := size.y * 0.42 - band_height * 0.5
	var skew := band_height * 0.18
	var band := PackedVector2Array([Vector2(shift, top + skew), Vector2(size.x + shift, top),
		Vector2(size.x + shift, top + band_height - skew), Vector2(shift, top + band_height)])
	draw_colored_polygon(band, Color(main.darkened(0.25), 0.94 * fade))
	for edge in [[band[0], band[1]], [band[3], band[2]]]:
		draw_line(edge[0], edge[1], Color(accent, fade), 5.0, true)
	for stripe in 3:
		var x := size.x * (0.62 + stripe * 0.09) + shift
		draw_colored_polygon(PackedVector2Array([Vector2(x, top + skew * 0.4), Vector2(x + 26.0, top + skew * 0.3),
			Vector2(x - 8.0, top + band_height - skew * 0.3), Vector2(x - 34.0, top + band_height - skew * 0.2)]),
			Color(1, 1, 1, 0.07 * fade))
	var portrait: Texture2D = _info.get("portrait")
	var side := band_height * 0.92
	var frame := Rect2(Vector2(18.0 + shift * 1.15, top + (band_height - side) * 0.5), Vector2(side, side))
	if portrait != null:
		draw_rect(frame.grow(4.0), Color(accent, fade))
		draw_texture_rect(portrait, frame, false, Color(1, 1, 1, fade))
	var text_x := frame.end.x + 18.0
	var width := size.x - text_x - 16.0
	var headline_size := int(clampf(band_height * 0.34, 34.0, 62.0))
	var pop := 1.0 + 0.12 * (1.0 - clampf((elapsed - SLIDE) / 0.18, 0.0, 1.0)) if elapsed > SLIDE else 1.0
	var y := top + band_height * 0.46
	draw_string_outline(_title, Vector2(text_x, y), _headline(), HORIZONTAL_ALIGNMENT_LEFT, width,
		int(headline_size * pop), 8, Color(INK, fade))
	draw_string(_title, Vector2(text_x, y), _headline(), HORIZONTAL_ALIGNMENT_LEFT, width, int(headline_size * pop),
		Color(Tokens.GOLD if _cue["kind"] in ["home_run", "walk_off"] else Color.WHITE, fade))
	var font := get_theme_default_font()
	var name_size := int(clampf(band_height * 0.17, 20.0, 30.0))
	draw_string(font, Vector2(text_x, y + name_size * 1.35), tr(str(_info.get("name", ""))), HORIZONTAL_ALIGNMENT_LEFT,
		width, name_size, Color(1, 1, 1, fade))
	draw_string(font, Vector2(text_x, y + name_size * 2.5), _detail(), HORIZONTAL_ALIGNMENT_LEFT, width,
		int(name_size * 0.82), Color(accent.lightened(0.3), fade))


## PB-CHAR-ASSET-002: a player's own cut-in art (approved portrait) in a tall panel sliding in from the right,
## with the headline band on the left. Used only when the caller passes info["cut_in_art"] (direct batting).
func _draw_art_cut_in(elapsed: float, length: float, art: Dictionary) -> void:
	var kit: Dictionary = _info.get("kit", {})
	var main: Color = kit.get("main", Color("#c8740f"))
	var accent: Color = art.get("accent", Tokens.GOLD)
	if kit.get("road", false):
		main = main.darkened(0.2)
	var enter := clampf(elapsed / SLIDE, 0.0, 1.0)
	var fade := clampf((length - elapsed) / FADE, 0.0, 1.0)
	var band_height := clampf(size.y * 0.2, 112.0, 184.0)
	var top := size.y * 0.4 - band_height * 0.5
	var skew := band_height * 0.18
	var shift := (1.0 - ease(enter, 0.4)) * -size.x
	var band := PackedVector2Array([Vector2(shift, top + skew), Vector2(size.x + shift, top),
		Vector2(size.x + shift, top + band_height - skew), Vector2(shift, top + band_height)])
	draw_colored_polygon(band, Color(main.darkened(0.3), 0.92 * fade))
	for edge in [[band[0], band[1]], [band[3], band[2]]]:
		draw_line(edge[0], edge[1], Color(accent, fade), 5.0, true)
	var region: Rect2 = art["region"]
	var panel_width := minf(size.x * 0.4, size.y * 0.26)
	var panel := Vector2(panel_width, panel_width * region.size.y / region.size.x)
	var slide := (1.0 - ease(clampf((elapsed - 0.05) / SLIDE, 0.0, 1.0), 0.4)) * (panel.x + 40.0)
	var frame := Rect2(Vector2(size.x - panel.x - 14.0 + slide, top + band_height * 0.5 - panel.y * 0.5), panel)
	var corners := PackedVector2Array([frame.position + Vector2(18, 0), Vector2(frame.end.x, frame.position.y),
		frame.end - Vector2(18, 0), Vector2(frame.position.x, frame.end.y)])
	var outline := PackedVector2Array([corners[0] + Vector2(-2, -5), corners[1] + Vector2(5, -5), corners[2] + Vector2(2, 5),
		corners[3] + Vector2(-5, 5)])
	draw_colored_polygon(outline, Color(accent, fade))
	var uvs := PackedVector2Array()
	for corner in corners:
		var share := (corner - frame.position) / frame.size
		uvs.append((region.position + share * region.size) / art["texture"].get_size())
	draw_colored_polygon(corners, Color(1, 1, 1, fade), uvs, art["texture"])
	var text_x := 20.0
	var width := frame.position.x - text_x - 10.0
	var headline_size := int(clampf(band_height * 0.32, 32.0, 58.0))
	var pop := 1.0 + 0.14 * (1.0 - clampf((elapsed - SLIDE) / 0.18, 0.0, 1.0)) if elapsed > SLIDE else 1.0
	var y := top + band_height * 0.46
	draw_string_outline(_title, Vector2(text_x + shift, y), _headline(), HORIZONTAL_ALIGNMENT_LEFT, width,
		int(headline_size * pop), 8, Color(INK, fade))
	draw_string(_title, Vector2(text_x + shift, y), _headline(), HORIZONTAL_ALIGNMENT_LEFT, width, int(headline_size * pop),
		Color(Tokens.GOLD, fade))
	var font := get_theme_default_font()
	var name_size := int(clampf(band_height * 0.17, 20.0, 30.0))
	draw_string(font, Vector2(text_x + shift, y + name_size * 1.35), tr(str(_info.get("name", ""))),
		HORIZONTAL_ALIGNMENT_LEFT, width, name_size, Color(1, 1, 1, fade))
	draw_string(font, Vector2(text_x + shift, y + name_size * 2.5), _detail(), HORIZONTAL_ALIGNMENT_LEFT, width,
		int(name_size * 0.82), Color(accent.lightened(0.3), fade))


func _draw_inning_band(progress: float) -> void:
	var alpha := clampf(minf(progress / 0.2, (1.0 - progress) / 0.2), 0.0, 1.0)
	var height := 54.0
	var rect := Rect2(0, size.y * 0.5 - height * 0.5, size.x, height)
	draw_rect(rect, Color(INK, 0.82 * alpha))
	draw_line(rect.position, Vector2(rect.end.x, rect.position.y), Color(Tokens.GOLD, alpha), 2.0)
	draw_line(Vector2(rect.position.x, rect.end.y), rect.end, Color(Tokens.GOLD, alpha), 2.0)
	var text := Hud.inning_text(int(_info.get("inning", 1)), bool(_info.get("bottom", false)))
	text = ("%s 종료" % text) if _korean() else ("END OF %s" % text)
	draw_string(_title, Vector2(0, rect.position.y + height * 0.7), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 28,
		Color(Tokens.GOLD, alpha))
