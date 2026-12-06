extends Button
## Collectible player card: grade-coloured frame, large portrait and drawn overlays in one surface.
## It holds presentation only; the screen that owns it decides what a press means.

const Kit := preload("res://scripts/ui/roster_kit.gd")
const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const CardView := preload("res://scripts/ui/player_card_view.gd")
const RATIO := 1.36

var card_id := ""
var player_id := ""
var grade := "C"
var player_name := ""
var position_code := ""
var level := 1
var rating := 0
var copies := 1
var tag := ""
var selected := false:
	set(value):
		selected = value
		queue_redraw()
		if _overlay != null:
			_overlay.queue_redraw()
var dimmed := false:
	set(value):
		dimmed = value
		modulate = Color(1, 1, 1, 0.4) if value else Color.WHITE
var _art: TextureRect
var _overlay: Control
var _bold: Font


func _init() -> void:
	text = ""
	focus_mode = Control.FOCUS_ALL
	clip_contents = false
	custom_minimum_size = Vector2(112, 112 * RATIO)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, empty)
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Color("#9fd4ff")
	ring.set_border_width_all(3)
	ring.set_corner_radius_all(16)
	ring.set_expand_margin_all(3)
	add_theme_stylebox_override("focus", ring)
	_art = TextureRect.new()
	_art.name = "Portrait"
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art)
	_overlay = Control.new()
	_overlay.name = "Overlay"
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	resized.connect(_layout)


## Fills the card from resolved values (level, OVR, copies); the tile knows no game rules.
func show_card(id: String, player: Dictionary, card_level: int, overall: int, count := 1, caption := "") -> void:
	card_id = id
	player_id = str(player.get("player_id", ""))
	grade = Kit.grade_key(player)
	player_name = tr(str(player.get("name", "")))
	position_code = str(player.get("position", ""))
	level = card_level
	rating = overall
	copies = count
	tag = caption
	_art.texture = CardView.portrait(player)
	var parts := [player_name, position_code, str(player.get("grade", ""))]
	if grade == "SIG":
		parts.append("SIG")
	parts.append("Lv %d" % level)
	parts.append("OVR %d" % rating)
	if copies > 1:
		parts.append("x%d" % copies)
	var spoken := " · ".join(parts)
	accessibility_name = spoken if caption.is_empty() else "%s · %s" % [caption, spoken]
	tooltip_text = accessibility_name
	_layout()
	queue_redraw()
	_overlay.queue_redraw()


func grade_text() -> String:
	return "SIG" if grade == "SIG" else grade


func _layout() -> void:
	var inset := maxf(4.0, size.x * 0.04)
	_art.position = Vector2(inset, size.y * 0.06)
	_art.size = Vector2(size.x - inset * 2.0, size.y * 0.70)
	_overlay.queue_redraw()


func _draw() -> void:
	if size.x < 40.0 or size.y < 40.0:
		return
	var palette: Dictionary = Kit.GRADES[grade]
	var shade := 0.0
	match get_draw_mode():
		DRAW_PRESSED, DRAW_HOVER_PRESSED: shade = 0.2
		DRAW_HOVER: shade = -0.05
	var radius := _radius()
	var box := Rect2(Vector2.ZERO, size)
	if selected:
		draw_colored_polygon(Tokens.rounded(box.grow(6), radius + 6), Tokens.GOLD)
		draw_colored_polygon(Tokens.rounded(box.grow(2), radius + 2), Color("#6b3500"))
	var rim_width := 3.5 if grade in ["A", "S", "SIG"] else 2.5
	Tokens.draw_surface(self, box, palette["glow"], palette["deep"], palette["rim"], radius, shade, rim_width)
	# Spotlight behind the portrait keeps the illustration readable on every grade.
	var centre := Vector2(size.x * 0.5, size.y * 0.36)
	var glow := PackedVector2Array()
	var tints := PackedColorArray()
	for step in 24:
		var angle := TAU * step / 24.0
		glow.append(centre + Vector2(cos(angle) * size.x * 0.44, sin(angle) * size.y * 0.30))
		tints.append(Color(palette["rim"], 0.0))
	glow.append(centre)
	tints.append(Color(palette["rim"], 0.30))
	var fan := PackedInt32Array()
	for step in 24:
		fan.append_array([24, step, (step + 1) % 24])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), fan, glow, tints)


func _draw_overlay() -> void:
	if size.x < 40.0 or size.y < 40.0:
		return
	if _bold == null:
		_bold = Tokens.title_font(get_theme_default_font())
	var palette: Dictionary = Kit.GRADES[grade]
	var w := size.x
	var h := size.y
	var pad := maxf(6.0, w * 0.06)
	var radius := _radius()
	# Name plate: soft fade from the portrait into a solid grade-dark band.
	var fade_top := h * 0.56
	var plate_top := h * 0.72
	var fade := PackedVector2Array([Vector2(3, fade_top), Vector2(w - 3, fade_top), Vector2(w - 3, plate_top), Vector2(3, plate_top)])
	var deep: Color = palette["deep"]
	_overlay.draw_polygon(fade, PackedColorArray([Color(deep, 0.0), Color(deep, 0.0), Color(deep, 0.96), Color(deep, 0.96)]))
	var plate := Tokens.rounded(Rect2(3, plate_top, w - 6, h - plate_top - 3), maxf(radius - 3, 3))
	var plate_fill := PackedColorArray()
	for point in plate:
		plate_fill.append(Color(deep, 0.96) if point.y < plate_top + radius else deep.darkened(0.25))
	_overlay.draw_polygon(plate, plate_fill)
	_overlay.draw_line(Vector2(pad, plate_top), Vector2(w - pad, plate_top), Color(palette["rim"], 0.75), 1.5, true)
	# Grade badge (top-left).
	var badge_size := clampf(w * 0.24, 26.0, 46.0)
	var badge_text := grade_text()
	var badge_font := int(badge_size * (0.48 if badge_text.length() > 1 else 0.62))
	var badge_width := maxf(badge_size, _bold.get_string_size(badge_text, HORIZONTAL_ALIGNMENT_LEFT, -1, badge_font).x + badge_size * 0.4)
	var badge := Rect2(pad * 0.7, pad * 0.7, badge_width, badge_size)
	Tokens.draw_surface(_overlay, badge, Color(palette["rim"]).lightened(0.2), Color(palette["rim"]).darkened(0.35), Color.WHITE if grade in ["S", "SIG"] else deep, badge_size * 0.3, 0.0, 2.0)
	_text(badge_text, badge, badge_font, Color("#0b1222"), HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.55), 2)
	# Overall rating (top-right).
	var ovr_font := int(clampf(w * 0.2, 20.0, 40.0))
	var ovr_rect := Rect2(w * 0.5, pad * 0.45, w * 0.5 - pad * 0.7, ovr_font * 1.05)
	_text(str(rating), ovr_rect, ovr_font, Tokens.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, Tokens.INK, 6)
	var small := int(clampf(w * 0.085, 11.0, 17.0))
	_text("OVR", Rect2(ovr_rect.position.x, ovr_rect.end.y - 3, ovr_rect.size.x, small * 1.2), small,
		Color("#ffe9b8"), HORIZONTAL_ALIGNMENT_RIGHT, Tokens.INK, 4)
	# Name and position/level line.
	var name_font := int(clampf(w * 0.125, 14.0, 26.0))
	var name_rect := Rect2(pad * 0.7, plate_top + h * 0.02, w - pad * 1.4, name_font * 1.25)
	_text(player_name, name_rect, name_font, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, Tokens.INK, 4)
	var info_font := int(clampf(w * 0.1, 12.0, 20.0))
	var info := "%s · Lv %d" % [position_code, level]
	_text(info, Rect2(pad * 0.7, name_rect.end.y, w - pad * 1.4, info_font * 1.25), info_font,
		Color(palette["rim"]).lightened(0.35), HORIZONTAL_ALIGNMENT_CENTER, Tokens.INK, 3)
	# Chips sit on the fade, above the name plate.
	var chip_font := int(clampf(w * 0.095, 12.0, 19.0))
	var chip_h := chip_font * 1.45
	if copies > 1:
		var copy_text := "×%d" % copies
		var copy_w := _bold.get_string_size(copy_text, HORIZONTAL_ALIGNMENT_LEFT, -1, chip_font).x + chip_h * 0.7
		var copy_rect := Rect2(w - pad * 0.7 - copy_w, plate_top - chip_h - 4, copy_w, chip_h)
		_chip(copy_rect, Color("#ff5c7a"), Color("#ffd2dc"))
		_text(copy_text, copy_rect, chip_font, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, Color("#5a0a1c"), 3)
	if not tag.is_empty():
		var tag_w := minf(_bold.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, chip_font).x + chip_h * 0.7, w * 0.62)
		var tag_rect := Rect2(pad * 0.7, plate_top - chip_h - 4, tag_w, chip_h)
		_chip(tag_rect, Color("#ffcc4d"), Color("#fff1bd"))
		_text(tag, tag_rect, chip_font, Color("#2a1600"), HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.4), 2)


func _radius() -> float:
	return clampf(size.x * 0.09, 10.0, 18.0)


func _chip(rect: Rect2, fill: Color, rim: Color) -> void:
	# Slightly under half the short side so the two end caps never share a vertex.
	var outline := Tokens.rounded(rect, minf(rect.size.x, rect.size.y) * 0.5 - 0.5)
	_overlay.draw_colored_polygon(outline, fill)
	outline.append(outline[0])
	_overlay.draw_polyline(outline, rim, 1.5, true)


## Draws one line of bold text inside rect, ellipsised to fit and vertically centred.
func _text(value: String, rect: Rect2, font_size: int, color: Color, align: HorizontalAlignment,
		outline: Color, outline_size: int) -> void:
	var fitted := value
	while fitted.length() > 1 and _bold.get_string_size(fitted, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > rect.size.x:
		fitted = fitted.left(fitted.length() - 2) + "…"
	var ascent := _bold.get_ascent(font_size)
	var descent := _bold.get_descent(font_size)
	var baseline := rect.position + Vector2(0, (rect.size.y + ascent - descent) * 0.5)
	if outline_size > 0:
		_overlay.draw_string_outline(_bold, baseline, fitted, align, rect.size.x, font_size, outline_size, outline)
	_overlay.draw_string(_bold, baseline, fitted, align, rect.size.x, font_size, color)
