extends Control
## One recruited card: a drawn card back that flips to the collectible face, a NEW or duplicate ribbon,
## a grade halo for A and above, and a pulsing light on the best card of the draw.

const Kit := preload("res://scripts/ui/roster_kit.gd")
const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Tile := preload("res://scripts/ui/player_card_tile.gd")
const Art := preload("res://scripts/ui/recruit_art.gd")

var card_id := ""
var grade := "C"
var is_new := true
var face_up := true
var tile: Tile
## Grade light that leaks around the card back before it flips (0 hides it).
var hint := 0.0:
	set(value):
		hint = value
		queue_redraw()
var best := false:
	set(value):
		best = value
		set_process(value and is_inside_tree())
		queue_redraw()
		_marks.queue_redraw()
var _pulse := 0.0
var _marks: Control
var _font: Font


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	tile = Tile.new()
	tile.custom_minimum_size = Vector2.ZERO
	tile.size_flags_horizontal = Control.SIZE_FILL
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.focus_mode = Control.FOCUS_NONE
	tile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(tile)
	_marks = Control.new()
	_marks.name = "Marks"
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	resized.connect(func() -> void: pivot_offset = size * 0.5)
	set_process(false)


func _ready() -> void:
	set_process(best)


## Shows the card face from resolved values; copies is how many cards of this player the club now owns.
func show_result(id: String, player: Dictionary, level: int, overall: int, copies: int, new_player: bool) -> void:
	card_id = id
	grade = Kit.grade_key(player)
	is_new = new_player
	tile.show_card(id, player, level, overall, copies)
	accessibility_name = "%s · %s" % ["신규" if new_player else "중복", tile.accessibility_name]
	tooltip_text = accessibility_name
	queue_redraw()


func set_face(up: bool) -> void:
	face_up = up
	tile.visible = up
	_marks.visible = up
	queue_redraw()


func _process(delta: float) -> void:
	_pulse = fmod(_pulse + delta * 1.6, TAU)
	queue_redraw()


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	if size.x < 30.0:
		return
	var radius := clampf(size.x * 0.09, 10.0, 18.0)
	if face_up:
		if grade in ["A", "S", "SIG"]:
			Art.halo(self, box.get_center(), size * Vector2(0.8, 0.66), Color(Art.LIGHT[grade], 0.45))
		if best:
			var swell := 4.0 + sin(_pulse) * 2.5
			Art.halo(self, box.get_center(), size * Vector2(0.78, 0.68), Color(Tokens.GOLD, 0.35 + sin(_pulse) * 0.1))
			var ring := Tokens.rounded(box.grow(swell + 3.0), radius + swell + 3.0)
			ring.append(ring[0])
			draw_polyline(ring, Color(Tokens.GOLD, 0.95), 4.0, true)
		return
	_draw_back(box, radius)


func _draw_back(box: Rect2, radius: float) -> void:
	var light: Color = Art.LIGHT[grade]
	if hint > 0.0:
		Art.halo(self, box.get_center(), size * Vector2(0.85, 0.72), Color(light, 0.7 * hint))
	var rim := Color("#7fb2ef").lerp(light, hint)
	Tokens.draw_surface(self, box, Color("#1f4f96"), Color("#0a1c3f"), rim, radius, 0.0, 3.0 + hint * 1.5)
	var inner := box.grow(-maxf(6.0, size.x * 0.06))
	var frame := Tokens.rounded(inner, maxf(radius - 5.0, 4.0))
	frame.append(frame[0])
	draw_polyline(frame, Color(rim, 0.55), 1.5, true)
	# Diamond lattice across the back.
	var cell := maxf(size.x * 0.16, 10.0)
	var y := inner.position.y + cell * 0.5
	var row := 0
	while y < inner.end.y - cell * 0.3:
		var x := inner.position.x + cell * (0.5 if row % 2 == 0 else 1.0)
		while x < inner.end.x - cell * 0.3:
			var half := cell * 0.22
			draw_colored_polygon(PackedVector2Array([Vector2(x, y - half), Vector2(x + half, y), Vector2(x, y + half),
				Vector2(x - half, y)]), Color(1, 1, 1, 0.06))
			x += cell
		y += cell * 0.5
		row += 1
	var centre := Vector2(box.get_center().x, box.position.y + box.size.y * 0.44)
	Art.halo(self, centre, Vector2.ONE * size.x * 0.4, Color(light if hint > 0.0 else Color("#9fd4ff"), 0.3 + hint * 0.3))
	Art.ball(self, centre, size.x * 0.2, Color(Tokens.GOLD).lerp(light, hint))
	if _font == null:
		_font = Art.bold(self)
	var font_size := int(clampf(size.x * 0.09, 9.0, 18.0))
	Art.text(self, _font, "PROJECT BASEBALL", Rect2(inner.position.x, box.position.y + box.size.y * 0.74,
		inner.size.x, font_size * 1.4), font_size, Tokens.GOLD, HORIZONTAL_ALIGNMENT_CENTER, Tokens.INK, 3)


## NEW or duplicate ribbon on the top edge, BEST plate on the bottom edge.
func _draw_marks() -> void:
	if size.x < 30.0:
		return
	if _font == null:
		_font = Art.bold(self)
	var font_size := int(clampf(size.x * 0.1, 12.0, 19.0))
	var height := font_size * 1.5
	var label := "NEW" if is_new else "중복"
	var width := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + height * 0.9
	var ribbon := Rect2(size.x * 0.5 - width * 0.5, -height * 0.45, width, height)
	var fill := Color("#2fd07a") if is_new else Color("#3a4a63")
	var edge := Color("#c9ffe0") if is_new else Color("#9fb1cc")
	_pill(ribbon, fill, edge)
	Art.text(_marks, _font, label, ribbon, font_size, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER,
		Color("#06301a") if is_new else Tokens.INK, 3)
	if best:
		var best_width := _font.get_string_size("BEST", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + height * 1.1
		var plate := Rect2(size.x * 0.5 - best_width * 0.5, size.y - height * 0.55, best_width, height)
		_pill(plate, Color("#ffcc4d"), Color("#fff1bd"))
		Art.text(_marks, _font, "BEST", plate, font_size, Color("#3a2200"), HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.5), 2)


func _pill(rect: Rect2, fill: Color, edge: Color) -> void:
	var outline := Tokens.rounded(rect, rect.size.y * 0.5 - 0.5)
	_marks.draw_colored_polygon(outline, fill)
	outline.append(outline[0])
	_marks.draw_polyline(outline, edge, 1.5, true)
