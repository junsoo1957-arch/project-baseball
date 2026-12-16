extends RefCounted
## Drawn league pieces on the lobby design tokens: club emblems, segmented choices, progress meters,
## trophy and rank medals, and the table rows of the standings, schedule and player records.
## Presentation only; every number shown is passed in by the league screen.

const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Kit := preload("res://scripts/ui/roster_kit.gd")
const Art := preload("res://scripts/ui/recruit_art.gd")
const Me := preload("res://scripts/ui/league_art.gd")

## Emblem colours (light, deep) and outline shape for the league clubs. Other clubs derive theirs from the id.
const CLUBS := {
	"league-silver": [Color("#dfe8f5"), Color("#40608f"), 0],
	"league-crimson": [Color("#ff6b6b"), Color("#7d1022"), 1],
	"league-iron": [Color("#b9c1ca"), Color("#3a424c"), 2],
	"league-thunder": [Color("#ffd54a"), Color("#4b2491"), 3],
	"league-frost": [Color("#a8ecff"), Color("#1b5ca6"), 1],
}
const USER_COLORS := [Color("#ffe08a"), Color("#c8740f")]
const WIN := Color("#3fd68b")
const LOSS := Color("#ff5d6c")
const DRAW := Color("#9fb1cc")
const MEDALS := [Color("#ffd35c"), Color("#dfe7f2"), Color("#e39a5b")]
## Standings columns after the rank, emblem and name: caption and width.
const TABLE := [["경기", 58.0], ["승", 50.0], ["패", 50.0], ["무", 46.0], ["승률", 82.0], ["게임 차", 78.0]]


static func result_color(kind: String) -> Color:
	return WIN if kind == "W" else (LOSS if kind == "L" else DRAW)


static func result_text(kind: String) -> String:
	return "승" if kind == "W" else ("패" if kind == "L" else "무")


## Two-letter mark from the club name: first letters of the first and last words.
static func monogram(name: String) -> String:
	var words := name.strip_edges().split(" ", false)
	if words.is_empty():
		return "?"
	var first: String = words[0]
	if first.unicode_at(0) > 0x2fff:
		return first.left(1)
	if words.size() == 1:
		return first.left(2).to_upper()
	return (first.left(1) + str(words[words.size() - 1]).left(1)).to_upper()


static func pill(canvas: CanvasItem, rect: Rect2, fill: Color, edge := Color(1, 1, 1, 0.0)) -> void:
	var outline := Tokens.rounded(rect, rect.size.y * 0.5)
	canvas.draw_colored_polygon(outline, fill)
	if edge.a > 0.0:
		outline.append(outline[0])
		canvas.draw_polyline(outline, edge, 1.5, true)


## Club crest: one of four outlines in the club colours with a diagonal band and the club monogram.
class Emblem extends Control:
	var club_id := ""
	var club_name := "":
		set(value):
			club_name = value
			queue_redraw()
	var user := false:
		set(value):
			user = value
			queue_redraw()
	var _font: Font

	func _init(id := "", display_name := "", is_user := false) -> void:
		club_id = id
		club_name = display_name
		user = is_user
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func colors() -> Array:
		if user:
			return [USER_COLORS[0], USER_COLORS[1], 0]
		if CLUBS.has(club_id):
			return CLUBS[club_id]
		var hue := float(absi(club_id.hash()) % 360) / 360.0
		return [Color.from_hsv(hue, 0.45, 1.0), Color.from_hsv(hue, 0.75, 0.42), absi(club_id.hash()) % 4]

	func outline(box: Rect2, shape: int) -> PackedVector2Array:
		var c := box.get_center()
		var w := box.size.x * 0.5
		var h := box.size.y * 0.5
		match shape:
			1:
				var round_points := PackedVector2Array()
				for step in 40:
					round_points.append(c + Vector2.from_angle(TAU * step / 40.0) * minf(w, h))
				return round_points
			2:
				var hexagon := PackedVector2Array()
				for step in 6:
					hexagon.append(c + Vector2.from_angle(TAU * step / 6.0 - PI * 0.5) * Vector2(w * 0.98, h))
				return hexagon
			3:
				return PackedVector2Array([c + Vector2(0, -h), c + Vector2(w, -h * 0.35), c + Vector2(w * 0.72, h * 0.6),
					c + Vector2(0, h), c + Vector2(-w * 0.72, h * 0.6), c + Vector2(-w, -h * 0.35)])
			_:
				var shield := PackedVector2Array([c + Vector2(-w, -h * 0.9), c + Vector2(-w * 0.5, -h), c + Vector2(0, -h * 0.86),
					c + Vector2(w * 0.5, -h), c + Vector2(w, -h * 0.9), c + Vector2(w, h * 0.05)])
				for step in range(1, 12):
					var t := step / 12.0
					shield.append(c + Vector2(w * cos(t * PI * 0.5), h * 0.05 + h * 0.95 * sin(t * PI * 0.5)))
				shield.append(c + Vector2(0, h))
				for step in range(1, 12):
					var t := 1.0 - step / 12.0
					shield.append(c + Vector2(-w * cos(t * PI * 0.5), h * 0.05 + h * 0.95 * sin(t * PI * 0.5)))
				shield.append(c + Vector2(-w, h * 0.05))
				return shield

	func _draw() -> void:
		var side := minf(size.x, size.y)
		if side < 8.0:
			return
		var palette := colors()
		var light: Color = palette[0]
		var deep: Color = palette[1]
		var box := Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side)).grow(-side * 0.04)
		var body := outline(box, int(palette[2]))
		var shadow := PackedVector2Array()
		for point in body:
			shadow.append(point + Vector2(0, side * 0.05))
		draw_colored_polygon(shadow, Color(0, 0, 0, 0.4))
		var fill := PackedColorArray()
		for point in body:
			fill.append(light.lerp(deep, clampf((point.y - box.position.y) / box.size.y * 1.25, 0.0, 1.0)))
		draw_polygon(body, fill)
		# Diagonal band clipped to the crest.
		var band := PackedVector2Array([box.position + Vector2(box.size.x * 0.05, box.size.y),
			box.position + Vector2(box.size.x * 0.3, box.size.y), box.end - Vector2(0, box.size.y * 0.95),
			box.end - Vector2(box.size.x * 0.25, box.size.y * 0.95)])
		for piece in Geometry2D.intersect_polygons(body, band):
			draw_colored_polygon(piece, Color(1, 1, 1, 0.16))
		var inner := PackedVector2Array()
		var centre := box.get_center()
		for point in body:
			inner.append(centre + (point - centre) * 0.84)
		inner.append(inner[0])
		draw_polyline(inner, Color(1, 1, 1, 0.35), maxf(side * 0.025, 1.0), true)
		var rim := body.duplicate()
		rim.append(rim[0])
		draw_polyline(rim, Tokens.GOLD if user else light.lightened(0.45), maxf(side * 0.045, 1.5), true)
		if _font == null:
			_font = Art.bold(self)
		var mark := Me.monogram(club_name)
		var font_size := int(side * (0.36 if mark.length() > 1 else 0.44))
		Art.text(self, _font, mark, Rect2(box.position.x, centre.y - side * 0.26, box.size.x, side * 0.46), font_size,
			Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, deep.darkened(0.55), maxi(3, int(side * 0.07)))
		if user:
			var star := PackedVector2Array()
			var top := Vector2(centre.x, box.position.y + side * 0.2)
			for step in 10:
				var radius := side * (0.09 if step % 2 == 0 else 0.04)
				star.append(top + Vector2.from_angle(-PI * 0.5 + TAU * step / 10.0) * radius)
			draw_colored_polygon(star, Tokens.GOLD)


## Row of chips where exactly one is selected; select() and selected match the OptionButton it replaces.
class Segmented extends HBoxContainer:
	signal item_selected(index: int)
	var selected := 0
	var disabled := false:
		set(value):
			disabled = value
			for item in _items:
				item.disabled = value
	var _items: Array[Button] = []

	func _init() -> void:
		add_theme_constant_override("separation", 6)

	func add_item(caption: String, accent := Color("#ffd977")) -> Button:
		var chip := Button.new()
		chip.text = caption
		chip.name = "Item%d" % _items.size()
		Kit.style_chip(chip, accent)
		chip.add_theme_font_size_override("font_size", 20)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.custom_minimum_size.x = 0
		chip.clip_text = true
		var index := _items.size()
		chip.pressed.connect(func() -> void:
			select(index)
			item_selected.emit(index))
		_items.append(chip)
		add_child(chip)
		select(selected)
		return chip

	func select(index: int) -> void:
		selected = clampi(index, 0, maxi(_items.size() - 1, 0))
		for item in _items.size():
			_items[item].set_pressed_no_signal(item == selected)

	func get_item_text(index: int) -> String:
		return _items[index].text

	func item(index: int) -> Button:
		return _items[index]


## Rounded progress track with a gradient fill; stripes scroll across the fill while running fast.
class Meter extends Control:
	var max_value := 1.0:
		set(value):
			max_value = value
			queue_redraw()
	var value := 0.0:
		set(next):
			value = next
			queue_redraw()
	var tint := Color("#4fc3ff"):
		set(next):
			tint = next
			queue_redraw()
	var stripes := false:
		set(next):
			stripes = next
			set_process(next)
			queue_redraw()
	var _shift := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.y = 18
		set_process(false)

	func ratio() -> float:
		return clampf(value / maxf(max_value, 0.0001), 0.0, 1.0)

	func _process(delta: float) -> void:
		_shift = fmod(_shift + delta * 90.0, 40.0)
		queue_redraw()

	func _draw() -> void:
		var track := Rect2(Vector2.ZERO, size)
		var radius := size.y * 0.5
		draw_colored_polygon(Tokens.rounded(track, radius), Color(0.01, 0.05, 0.13, 0.9))
		var width := size.x * ratio()
		if width >= 2.0:
			var fill_rect := Rect2(Vector2.ZERO, Vector2(maxf(width, size.y), size.y))
			var body := Tokens.rounded(fill_rect, radius)
			var colors := PackedColorArray()
			for point in body:
				colors.append(tint.lightened(0.35).lerp(tint.darkened(0.25), point.y / size.y))
			draw_polygon(body, colors)
			if stripes:
				var x := -40.0 + _shift
				while x < fill_rect.size.x + size.y:
					var stripe := PackedVector2Array([Vector2(x, size.y), Vector2(x + 14, size.y),
						Vector2(x + 14 + size.y, 0), Vector2(x + size.y, 0)])
					for piece in Geometry2D.intersect_polygons(body, stripe):
						draw_colored_polygon(piece, Color(1, 1, 1, 0.22))
					x += 40.0
			draw_rect(Rect2(4, 2, maxf(fill_rect.size.x - 8, 0), size.y * 0.32), Color(1, 1, 1, 0.18))
		var rim := Tokens.rounded(track, radius)
		rim.append(rim[0])
		draw_polyline(rim, Color("#3f6fae"), 1.5, true)


## Gold cup for the champion, drawn from polygons with a star on the bowl.
class Trophy extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s := minf(size.x, size.y)
		if s < 24.0:
			return
		var c := size * 0.5
		var gold := Color("#ffd35c")
		var deep := Color("#b8720c")
		Art.halo(self, c, Vector2(s, s) * 0.62, Color(1.0, 0.85, 0.4, 0.45))
		var bowl := PackedVector2Array()
		for step in 21:
			var t := step / 20.0
			bowl.append(c + Vector2(lerpf(-0.3, 0.3, t) * s, (-0.28 + 0.26 * sin(t * PI)) * s))
		bowl.append(c + Vector2(0.06 * s, 0.12 * s))
		bowl.append(c + Vector2(-0.06 * s, 0.12 * s))
		var shade := PackedColorArray()
		for point in bowl:
			shade.append(gold.lerp(deep, clampf((point.x - c.x) / (0.6 * s) + 0.5, 0.0, 1.0)))
		for side in [-1.0, 1.0]:
			var handle := PackedVector2Array()
			for step in 13:
				var angle := lerpf(-PI * 0.5, PI * 0.5, step / 12.0)
				handle.append(c + Vector2(side * (0.27 + 0.08 * cos(angle)) * s, (-0.17 + 0.075 * sin(angle)) * s))
			draw_polyline(handle, deep, s * 0.045, true)
			draw_polyline(handle, gold, s * 0.025, true)
		draw_polygon(bowl, shade)
		draw_rect(Rect2(c + Vector2(-0.05, 0.1) * s, Vector2(0.1, 0.12) * s), deep)
		draw_colored_polygon(Tokens.rounded(Rect2(c + Vector2(-0.17, 0.21) * s, Vector2(0.34, 0.08) * s), 0.02 * s), gold)
		draw_colored_polygon(Tokens.rounded(Rect2(c + Vector2(-0.22, 0.28) * s, Vector2(0.44, 0.07) * s), 0.02 * s), deep)
		draw_rect(Rect2(c + Vector2(-0.22, -0.3) * s, Vector2(0.1, 0.24) * s), Color(1, 1, 1, 0.25))
		var star := PackedVector2Array()
		var at := c + Vector2(0, -0.11) * s
		for step in 10:
			star.append(at + Vector2.from_angle(-PI * 0.5 + TAU * step / 10.0) * s * (0.085 if step % 2 == 0 else 0.038))
		draw_colored_polygon(star, Color("#fff4cf"))


## Round medal with the final rank: gold, silver and bronze for the top three, blue below.
class Medal extends Control:
	var rank := 1:
		set(value):
			rank = value
			queue_redraw()
	var _font: Font

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s := minf(size.x, size.y)
		if s < 24.0:
			return
		var c := size * 0.5
		var tone: Color = MEDALS[rank - 1] if rank >= 1 and rank <= 3 else Color("#6fa8ff")
		Art.halo(self, c, Vector2(s, s) * 0.6, Color(tone, 0.35))
		for side in [-1.0, 1.0]:
			draw_colored_polygon(PackedVector2Array([c + Vector2(side * 0.08, 0.1) * s, c + Vector2(side * 0.3, 0.1) * s,
				c + Vector2(side * 0.36, 0.46) * s, c + Vector2(side * 0.22, 0.38) * s, c + Vector2(side * 0.12, 0.48) * s]),
				Color("#2f63c7") if side < 0 else Color("#d8334a"))
		draw_circle(c + Vector2(0, -0.04) * s + Vector2(0, s * 0.03), s * 0.3, Color(0, 0, 0, 0.35))
		draw_circle(c + Vector2(0, -0.04) * s, s * 0.3, tone.darkened(0.3))
		draw_circle(c + Vector2(0, -0.04) * s, s * 0.25, tone)
		draw_circle(c + Vector2(-0.07, -0.12) * s, s * 0.1, Color(1, 1, 1, 0.35))
		if _font == null:
			_font = Art.bold(self)
		Art.text(self, _font, str(rank), Rect2(c.x - s * 0.25, c.y - s * 0.26, s * 0.5, s * 0.44), int(s * 0.28),
			Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, tone.darkened(0.6), 4)


## Base for drawn table rows: glass surface, optional gold highlight, emblem child and right-aligned columns.
class Row extends Control:
	var highlight := false
	var accent := Color(0, 0, 0, 0)
	var emblem: Emblem
	var _font: Font
	var _bold: Font

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size.y = 64

	func fonts() -> void:
		if _font == null:
			_font = get_theme_default_font()
			_bold = Art.bold(self)

	func add_emblem(id: String, name: String, is_user: bool, at := 56.0, side := 46.0) -> void:
		emblem = Emblem.new(id, name, is_user)
		emblem.position = Vector2(at, 0)
		emblem.size = Vector2(side, side)
		add_child(emblem)
		resized.connect(func() -> void: emblem.position.y = (size.y - side) * 0.5)

	func surface() -> void:
		var box := Rect2(Vector2(0, 2), size - Vector2(0, 4))
		# PB-UI-008: flat list row; the user's club gets an accent tint and rim instead of gold gloss.
		var row := StyleBoxFlat.new()
		row.bg_color = Color("#24407a") if highlight else Color("#1b3260")
		row.set_corner_radius_all(14)
		row.anti_aliasing = true
		if highlight:
			row.border_color = Kit.Style.ACCENT
			row.set_border_width_all(2)
		draw_style_box(row, box)
		if accent.a > 0.0:
			draw_colored_polygon(Tokens.rounded(Rect2(box.position + Vector2(5, 10), Vector2(5, box.size.y - 20)), 2.5), accent)

	## Draws values right-aligned in the given columns, ending at the row's right padding.
	func columns(values: Array, widths: Array, font_size := 21, colors: Array = []) -> float:
		fonts()
		var x := size.x - 14.0
		for index in range(values.size() - 1, -1, -1):
			var width: float = widths[index]
			x -= width
			var tone: Color = colors[index] if index < colors.size() else Color.WHITE
			Art.text(self, _bold, str(values[index]),
				Rect2(x, 0, width, size.y), font_size, tone, HORIZONTAL_ALIGNMENT_CENTER, Tokens.INK, 3)
		return x


## Standings line: rank badge, club emblem and name, then games, W, L, D, PCT and GB.
class StandingRow extends Row:
	var data: Dictionary = {}

	func _init(row: Dictionary, display_name: String, is_user: bool, mark_name := "") -> void:
		super()
		data = row.duplicate()
		highlight = is_user
		custom_minimum_size.y = 60
		add_emblem(row["club_id"], mark_name if not mark_name.is_empty() else display_name, is_user, 62.0, 46.0)
		data["display"] = display_name
		accessibility_name = "%d위 %s · %d경기 %d승 %d패 %d무 · 승률 %s · 게임 차 %s" % [row["rank"], display_name, row["games"],
			row["wins"], row["losses"], row["draws"], Me.pct(row["win_pct"]), Me.games_back(row["games_back"])]

	func _draw() -> void:
		surface()
		fonts()
		var rank: int = data["rank"]
		var badge := Rect2(14, size.y * 0.5 - 19, 38, 38)
		if rank <= 3:
			draw_circle(badge.get_center(), 19, MEDALS[rank - 1].darkened(0.35))
			draw_circle(badge.get_center(), 16, MEDALS[rank - 1])
		Art.text(self, _bold, str(rank), badge, 22, Color("#2a1a00") if rank <= 3 else Color.WHITE,
			HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.35) if rank <= 3 else Tokens.INK, 2 if rank <= 3 else 3)
		var widths: Array = []
		for column in TABLE:
			widths.append(column[1])
		var left := columns([data["games"], data["wins"], data["losses"], data["draws"], Me.pct(data["win_pct"]),
			Me.games_back(data["games_back"])], widths, 21,
			[Tokens.MUTED, WIN.lightened(0.3), LOSS.lightened(0.3), DRAW, Color.WHITE, Tokens.MUTED])
		Art.text(self, _bold, str(data["display"]), Rect2(122, 0, left - 128, size.y), 22,
			Tokens.GOLD if highlight else Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, Tokens.INK, 4)


## Column captions drawn over the same widths as the rows below.
class HeaderRow extends Row:
	var captions: Array = []
	var widths: Array = []
	var lead := ""

	func _init(lead_text: String, column_captions: Array, column_widths: Array) -> void:
		super()
		lead = lead_text
		captions = column_captions
		widths = column_widths
		custom_minimum_size.y = 34

	func _draw() -> void:
		fonts()
		var muted: Array = []
		for caption in captions:
			muted.append(Tokens.MUTED)
		var left := columns(captions, widths, 17, muted)
		Art.text(self, _font, lead, Rect2(16, 0, left - 16, size.y), 17, Tokens.MUTED, HORIZONTAL_ALIGNMENT_LEFT, Tokens.INK, 2)


## One of the user's fixtures: round, home or away, opponent, then the result badge and score or "예정".
class FixtureRow extends Row:
	var round_number := 0
	var home := true
	var opponent := ""
	var kind := ""
	var score := ""
	var next := false

	func _init(day: int, is_home: bool, opponent_id: String, opponent_name: String, result_kind: String,
			score_text: String, is_next: bool, mark_name := "") -> void:
		super()
		round_number = day
		home = is_home
		opponent = opponent_name
		kind = result_kind
		score = score_text
		next = is_next
		highlight = is_next
		accent = Me.result_color(kind) if not kind.is_empty() else Color(0, 0, 0, 0)
		add_emblem(opponent_id, mark_name if not mark_name.is_empty() else opponent_name, false, 150.0, 44.0)
		var outcome := "예정" if kind.is_empty() else "%s %s" % [Me.result_text(kind), score]
		accessibility_name = "라운드 %d · %s · %s · %s" % [day, "홈" if home else "원정", opponent_name, outcome]

	func _draw() -> void:
		surface()
		fonts()
		Art.text(self, _bold, "R%d" % round_number, Rect2(18, 0, 60, size.y), 21, Tokens.GOLD if next else Color.WHITE,
			HORIZONTAL_ALIGNMENT_LEFT, Tokens.INK, 3)
		var venue := Rect2(80, size.y * 0.5 - 15, 60, 30)
		Me.pill(self, venue, Color("#1d5fb0") if home else Color("#4a3a7a"), Color(1, 1, 1, 0.3))
		Art.text(self, _bold, "홈" if home else "원정", venue, 17, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, Tokens.INK, 2)
		var right := size.x - 14.0
		if kind.is_empty():
			var tag := Rect2(right - 112, size.y * 0.5 - 17, 112, 34)
			Me.pill(self, tag, Color(Tokens.GOLD, 0.92) if next else Color(1, 1, 1, 0.08), Color(1, 1, 1, 0.25))
			Art.text(self, _bold, "다음 경기" if next else "예정", tag, 18, Color("#2a1a00") if next else Tokens.MUTED,
				HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.3) if next else Tokens.INK, 2)
			right = tag.position.x
		else:
			Art.text(self, _bold, score, Rect2(right - 92, 0, 92, size.y), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, Tokens.INK, 4)
			var tag := Rect2(right - 92 - 46, size.y * 0.5 - 19, 38, 38)
			draw_circle(tag.get_center(), 19, Me.result_color(kind))
			Art.text(self, _bold, Me.result_text(kind), tag, 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, Color(0, 0, 0, 0.45), 3)
			right = tag.position.x
		Art.text(self, _bold, opponent, Rect2(204, 0, right - 212, size.y), 21, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT,
			Tokens.INK, 3)


## A player's season line: name and position on the left, statistic columns on the right.
class StatRow extends Row:
	var title := ""
	var detail := ""
	var values: Array = []
	var widths: Array = []

	func _init(name: String, position_text: String, column_values: Array, column_widths: Array, captions: Array) -> void:
		super()
		title = name
		detail = position_text
		values = column_values
		widths = column_widths
		custom_minimum_size.y = 62
		var parts: Array = []
		for index in captions.size():
			parts.append("%s %s" % [captions[index], values[index]])
		accessibility_name = "%s · %s · %s" % [name, position_text, " · ".join(parts)]

	func _draw() -> void:
		surface()
		var left := columns(values, widths, 20)
		Art.text(self, _bold, title, Rect2(18, 0, left - 80, size.y), 21, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, Tokens.INK, 3)
		var tag := Rect2(left - 62, size.y * 0.5 - 14, 52, 28)
		Me.pill(self, tag, Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.22))
		Art.text(self, _font, detail, tag, 16, Tokens.MUTED, HORIZONTAL_ALIGNMENT_CENTER, Tokens.INK, 2)


## Recent results as coloured dots with 승/패/무; newest on the right.
class Form extends Control:
	var results: Array = []:
		set(value):
			results = value
			queue_redraw()
	var _font: Font

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(5 * 34, 34)

	func _draw() -> void:
		if _font == null:
			_font = Art.bold(self)
		var step := minf(size.x / 5.0, size.y + 4.0)
		var radius := minf(step * 0.5 - 3.0, size.y * 0.5)
		for index in 5:
			var centre := Vector2(size.x - step * (4.5 - index), size.y * 0.5)
			var at := results.size() - 5 + index
			if at < 0:
				draw_circle(centre, radius, Color(1, 1, 1, 0.08))
				continue
			var kind: String = results[at]
			draw_circle(centre, radius, Me.result_color(kind))
			Art.text(self, _font, Me.result_text(kind), Rect2(centre - Vector2(radius, radius), Vector2(radius, radius) * 2),
				int(radius * 1.05), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, Color(0, 0, 0, 0.45), 3)


static func pct(value: float) -> String:
	return "%.3f" % value


static func games_back(value: float) -> String:
	return "—" if value <= 0.0 else ("%.1f" % value)
