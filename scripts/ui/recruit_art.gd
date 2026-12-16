extends RefCounted
## Drawn recruitment art on the lobby tokens: player pack, light rays, sparkle bursts, pack product buttons
## and the touch-sized number and choice inputs of the automatic recruitment sheet. No game rules live here.

const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Kit := preload("res://scripts/ui/roster_kit.gd")
const Me := preload("res://scripts/ui/recruit_art.gd")
## Top, bottom and rim colours of the three pack products and of the premium showcase pack.
const PACKS := {
	1: [Color("#5fb4ff"), Color("#123f96"), Color("#c4e6ff")],
	5: [Color("#b98bff"), Color("#3a1a8e"), Color("#e2d0ff")],
	10: [Color("#ffd977"), Color("#b8650c"), Color("#fff1bd")],
}
## Light colour for each grade: the pack glow, card halo and burst use it.
const LIGHT := {"C": Color("#e0b089"), "B": Color("#e6f0ff"), "A": Color("#c79bff"), "S": Color("#ffd666"),
	"SIG": Color("#7fe9ff")}


static func bold(control: Control) -> Font:
	return Tokens.title_font(control.get_theme_default_font())


## Baseline-centred single line of text with an outline, shrunk with an ellipsis to fit the rect.
static func text(canvas: CanvasItem, font: Font, value: String, rect: Rect2, size: int, color: Color,
		align := HORIZONTAL_ALIGNMENT_CENTER, outline := Tokens.INK, outline_size := 4) -> void:
	var fitted := value
	while fitted.length() > 1 and font.get_string_size(fitted, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > rect.size.x:
		fitted = fitted.left(fitted.length() - 2) + "…"
	var baseline := rect.position + Vector2(0, (rect.size.y + font.get_ascent(size) - font.get_descent(size)) * 0.5)
	if outline_size > 0:
		canvas.draw_string_outline(font, baseline, fitted, align, rect.size.x, size, outline_size, outline)
	canvas.draw_string(font, baseline, fitted, align, rect.size.x, size, color)


## Soft radial light: opaque centre fading to transparent at the rim.
static func halo(canvas: CanvasItem, centre: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array([centre])
	var colors := PackedColorArray([color])
	for step in 33:
		var angle := TAU * step / 32.0
		points.append(centre + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
		colors.append(Color(color, 0.0))
	var fan := PackedInt32Array()
	for step in 32:
		fan.append_array([0, step + 1, step + 2])
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), fan, points, colors)


## Baseball emblem: shaded ball with two red stitch seams.
static func ball(canvas: CanvasItem, centre: Vector2, radius: float, rim: Color) -> void:
	canvas.draw_circle(centre + Vector2(0, radius * 0.08), radius * 1.02, Color(0, 0, 0, 0.35))
	canvas.draw_circle(centre, radius * 1.08, rim)
	canvas.draw_circle(centre, radius, Color("#f6f1e6"))
	canvas.draw_circle(centre + Vector2(-radius * 0.25, -radius * 0.3), radius * 0.45, Color(1, 1, 1, 0.55))
	for side in [-1.0, 1.0]:
		var seam := PackedVector2Array()
		for step in 15:
			var angle := lerpf(-0.95, 0.95, step / 14.0)
			seam.append(centre + Vector2(side * radius * (1.32 - cos(angle) * 0.72), sin(angle) * radius * 0.86))
		canvas.draw_polyline(seam, Color("#d1263b"), maxf(radius * 0.07, 1.5), true)
		for step in range(1, 14, 2):
			var point: Vector2 = seam[step]
			var across := Vector2(-side, 0).rotated(-side * (point.y - centre.y) / radius * 0.6) * radius * 0.09
			canvas.draw_line(point - across + Vector2(0, -radius * 0.05), point + across + Vector2(0, radius * 0.05),
				Color("#d1263b"), maxf(radius * 0.05, 1.0), true)


## Particle burst that frees itself. Points are soft dots in the given colour.
static func burst(parent: Node, at: Vector2, tint: Color, amount := 26, power := 1.0) -> CPUParticles2D:
	var particles := CPUParticles2D.new()
	particles.name = "Burst"
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.amount = amount
	particles.lifetime = 0.85
	particles.spread = 180.0
	particles.direction = Vector2.UP
	particles.initial_velocity_min = 150.0 * power
	particles.initial_velocity_max = 360.0 * power
	particles.gravity = Vector2(0, 420)
	particles.damping_min = 40.0
	particles.damping_max = 90.0
	particles.scale_amount_min = 0.35 * power
	particles.scale_amount_max = 0.9 * power
	particles.texture = _dot()
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	particles.color_ramp = fade
	particles.color = tint
	particles.position = at
	parent.add_child(particles)
	particles.emitting = true
	particles.finished.connect(particles.queue_free)
	return particles


static func _dot() -> Texture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 24
	texture.height = 24
	return texture


## A foil player pack: crimped ends, gradient body, baseball emblem, caption and count badge.
## glow lights it from behind, tear lifts the top seal off, shine sweeps a highlight across while animated.
class PackArt extends Control:
	var colors: Array = PACKS[10]
	var caption := "PLAYER PACK"
	var badge := ""
	var glow := 0.0:
		set(value):
			glow = value
			queue_redraw()
	var glow_color := Color.WHITE
	var tear := 0.0:
		set(value):
			tear = value
			queue_redraw()
	var aspect := 0.7
	var animate := false:
		set(value):
			animate = value
			set_process(value)
	var _shine := 0.0
	var _font: Font

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)

	func _process(delta: float) -> void:
		_shine = fmod(_shine + delta * 0.45, 1.8)
		queue_redraw()

	func body() -> Rect2:
		var height := minf(size.y * 0.94, size.x * 0.94 / aspect)
		var width := height * aspect
		return Rect2((size - Vector2(width, height)) * 0.5, Vector2(width, height))

	func _draw() -> void:
		var r := body()
		if r.size.x < 16.0:
			return
		if _font == null:
			_font = Tokens.title_font(get_theme_default_font())
		if glow > 0.0:
			Me.halo(self, r.get_center(), r.size * Vector2(1.05, 0.8), Color(glow_color, 0.75 * glow))
		var crimp := r.size.y * 0.075
		var core := Rect2(r.position + Vector2(0, crimp * 0.6), Vector2(r.size.x, r.size.y - crimp * 1.2))
		var radius := r.size.x * 0.07
		Tokens.draw_surface(self, core, colors[0], colors[1], colors[2], radius, 0.0, 3.0)
		var outline := Tokens.rounded(core.grow(-3), maxf(radius - 3, 2))
		# Foil stripes and the moving sheen, clipped to the pack body.
		for index in 7:
			var x := core.position.x + core.size.x * (index * 0.22 - 0.4)
			var band := PackedVector2Array([Vector2(x, core.end.y), Vector2(x + core.size.x * 0.08, core.end.y),
				Vector2(x + core.size.x * 0.58, core.position.y), Vector2(x + core.size.x * 0.5, core.position.y)])
			for piece in Geometry2D.intersect_polygons(band, outline):
				draw_colored_polygon(piece, Color(1, 1, 1, 0.07))
		if animate:
			var x := core.position.x + core.size.x * (_shine - 0.6)
			var sheen := PackedVector2Array([Vector2(x, core.end.y), Vector2(x + core.size.x * 0.22, core.end.y),
				Vector2(x + core.size.x * 0.72, core.position.y), Vector2(x + core.size.x * 0.5, core.position.y)])
			for piece in Geometry2D.intersect_polygons(sheen, outline):
				draw_colored_polygon(piece, Color(1, 1, 1, 0.18))
		# Crimped seals; the top one lifts and fades as the pack tears open.
		var lift := Vector2(r.size.x * 0.05 * tear, -r.size.y * 0.32 * tear)
		_seal(Rect2(r.position + lift, Vector2(r.size.x, crimp)), true, 1.0 - tear)
		_seal(Rect2(Vector2(r.position.x, r.end.y - crimp), Vector2(r.size.x, crimp)), false, 1.0)
		var emblem := Vector2(core.get_center().x, core.position.y + core.size.y * 0.47)
		Me.halo(self, emblem, Vector2.ONE * core.size.x * 0.42, Color(1, 1, 1, 0.28))
		Me.ball(self, emblem, core.size.x * 0.2, colors[2])
		var title_size := int(clampf(core.size.x * 0.13, 10.0, 40.0))
		if core.size.x >= 90.0:
			Me.text(self, _font, caption, Rect2(core.position.x + 6, core.position.y + core.size.y * 0.1, core.size.x - 12,
				title_size * 1.3), title_size, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, Tokens.INK, maxi(3, title_size / 4))
		if not badge.is_empty():
			var badge_size := int(clampf(core.size.x * 0.2, 14.0, 64.0))
			Me.text(self, _font, badge, Rect2(core.position.x, core.position.y + core.size.y * 0.7, core.size.x,
				badge_size * 1.3), badge_size, Tokens.GOLD, HORIZONTAL_ALIGNMENT_CENTER, Tokens.INK, maxi(3, badge_size / 5))

	func _seal(rect: Rect2, top: bool, alpha: float) -> void:
		if alpha <= 0.01:
			return
		var teeth := 14
		var points := PackedVector2Array()
		var edge := rect.position.y if top else rect.end.y
		var inner := rect.end.y if top else rect.position.y
		points.append(Vector2(rect.position.x + 2, inner))
		for index in teeth * 2 + 1:
			var x := rect.position.x + 2 + (rect.size.x - 4) * index / float(teeth * 2)
			var depth := rect.size.y * (0.0 if index % 2 == 0 else 0.35)
			points.append(Vector2(x, edge + (depth if top else -depth)))
		points.append(Vector2(rect.end.x - 2, inner))
		var fill := PackedColorArray()
		for point in points:
			var light := clampf((point.y - rect.position.y) / maxf(rect.size.y, 1.0), 0.0, 1.0)
			fill.append(Color(Color(colors[2]).lerp(Color(colors[1]), light * 0.6), alpha))
		draw_polygon(points, fill)
		for index in 5:
			var y := rect.position.y + rect.size.y * (0.25 + index * 0.13)
			draw_line(Vector2(rect.position.x + 6, y), Vector2(rect.end.x - 6, y), Color(0, 0, 0, 0.12 * alpha), 1.0)


## Light rays turning around the centre.
class Rays extends Control:
	var color := Color("#ffe197")
	var strength := 1.0:
		set(value):
			strength = value
			queue_redraw()
	var count := 14
	var spin := 0.25
	var _angle := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if spin != 0.0 and is_visible_in_tree():
			_angle = fmod(_angle + delta * spin, TAU)
			queue_redraw()

	func _draw() -> void:
		if strength <= 0.01:
			return
		var centre := size * 0.5
		var reach := size.length() * 0.55
		var width := PI / count * 0.42
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		var indices := PackedInt32Array()
		for index in count:
			var angle := _angle + TAU * index / count
			var base := points.size()
			points.append_array([centre, centre + Vector2.from_angle(angle - width) * reach,
				centre + Vector2.from_angle(angle + width) * reach])
			colors.append_array([Color(color, 0.55 * strength), Color(color, 0.0), Color(color, 0.0)])
			indices.append_array([base, base + 1, base + 2])
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, points, colors)


## One recruitment product (1, 5 or 10 cards): pack art, title and price in a single drawn button.
class Product extends Button:
	var count := 1
	var cost := 0
	var note := ""
	var _pack: PackArt
	var _font: Font

	func _init(cards: int) -> void:
		count = cards
		text = ""
		clip_contents = false
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(96, 64)
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(state, empty)
		var ring := StyleBoxFlat.new()
		ring.draw_center = false
		ring.border_color = Tokens.GOLD
		ring.set_border_width_all(3)
		ring.set_corner_radius_all(20)
		ring.set_expand_margin_all(3)
		add_theme_stylebox_override("focus", ring)
		_pack = PackArt.new()
		_pack.name = "PackArt"
		_pack.colors = PACKS[cards]
		_pack.caption = "PLAYER PACK"
		_pack.badge = "×%d" % cards
		add_child(_pack)
		resized.connect(_layout)

	func title() -> String:
		return "%d회 영입" % count

	func set_offer(price: int, reason: String) -> void:
		cost = price
		note = reason
		accessibility_name = "%s · %s 골드%s" % [title(), Tokens.grouped(price), "" if reason.is_empty() else " · " + reason]
		tooltip_text = accessibility_name
		queue_redraw()

	func _layout() -> void:
		var art := size.y >= 150.0
		_pack.visible = art
		if art:
			var top := size.y * 0.2
			_pack.position = Vector2(0, top)
			_pack.size = Vector2(size.x, size.y - top - size.y * 0.27)
		queue_redraw()

	func _draw() -> void:
		if size.x < 40.0:
			return
		if _font == null:
			_font = Tokens.title_font(get_theme_default_font())
		var colors: Array = PACKS[count]
		var shade := 0.0
		match get_draw_mode():
			DRAW_PRESSED, DRAW_HOVER_PRESSED: shade = 0.2
			DRAW_HOVER: shade = -0.05
		var top: Color = Color(colors[0]).darkened(0.35)
		var bottom: Color = Color(colors[1]).darkened(0.45)
		if disabled:
			top = top.lerp(Color("#2a3446"), 0.7)
			bottom = bottom.lerp(Color("#121a28"), 0.7)
		var box := Rect2(Vector2.ZERO, size)
		# PB-UI-008: flat product card (no gloss or drop shadow) with a thin rim in the pack colour.
		var card := StyleBoxFlat.new()
		card.bg_color = top.lerp(bottom, 0.5).darkened(maxf(shade, 0.0)).lightened(maxf(-shade, 0.0))
		card.border_color = Color(Color(colors[2]) if not disabled else Color("#4c5d78"), 0.7)
		card.set_border_width_all(2)
		card.set_corner_radius_all(18)
		card.anti_aliasing = true
		draw_style_box(card, box)
		var compact := size.y < 150.0
		var title_size := int(clampf(size.x * 0.13, 17.0, 28.0))
		var title_rect := Rect2(8, size.y * (0.04 if not compact else 0.08), size.x - 16, title_size * 1.35)
		Me.text(self, _font, title(), title_rect, title_size, Color.WHITE if not disabled else Color("#a9b6c9"))
		# Price plate along the bottom edge with the approved coin icon.
		var plate_h := clampf(size.y * (0.24 if not compact else 0.44), 30.0, 52.0)
		var plate := Rect2(6, size.y - plate_h - 6, size.x - 12, plate_h)
		draw_colored_polygon(Tokens.rounded(plate, plate_h * 0.5 - 0.5), Color(0.01, 0.04, 0.1, 0.72))
		var price := Tokens.grouped(cost)
		var price_size := int(clampf(plate_h * 0.56, 15.0, 27.0))
		var coin := plate_h * 0.72
		var price_w := _font.get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, price_size).x
		var start := plate.get_center().x - (coin + 6 + price_w) * 0.5
		draw_texture_rect(Kit.GOLD_ICON, Rect2(start, plate.get_center().y - coin * 0.5, coin, coin), false,
			Color.WHITE if not disabled else Color(1, 1, 1, 0.45))
		Me.text(self, _font, price, Rect2(start + coin + 6, plate.position.y, price_w + 4, plate_h), price_size,
			Tokens.GOLD if not disabled else Color("#9aa6b8"), HORIZONTAL_ALIGNMENT_LEFT)
		if not note.is_empty():
			var note_size := int(clampf(size.x * 0.085, 13.0, 18.0))
			var note_y := plate.position.y - note_size * 1.5 if not compact else title_rect.end.y - 2
			Me.text(self, _font, note, Rect2(6, note_y, size.x - 12, note_size * 1.4), note_size, Color("#ff9aa8"),
				HORIZONTAL_ALIGNMENT_CENTER, Tokens.INK, 3)


## Number input for phones: large − / + buttons around the value, with optional preset chips below.
class Stepper extends VBoxContainer:
	signal changed
	var min_value := 1.0
	var max_value := 100.0
	var step := 1.0
	var unit := ""
	var value := 1.0:
		set(next):
			value = clampf(roundf(next), min_value, max_value)
			if _shown != null:
				_shown.text = "%s%s" % [Tokens.grouped(int(value)), unit]
			changed.emit()
	var _shown: Label
	var _presets: HBoxContainer

	func _init(low: float, high: float, start: float, suffix: String) -> void:
		min_value = low
		max_value = high
		unit = suffix
		add_theme_constant_override("separation", 6)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		add_child(row)
		var minus := _button("−", "Decrease")
		minus.pressed.connect(func() -> void: value -= step)
		row.add_child(minus)
		_shown = Kit.label("", 26, Tokens.GOLD, true)
		_shown.name = "Value"
		_shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_shown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_shown.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var plate := PanelContainer.new()
		plate.add_theme_stylebox_override("panel", Kit.glass(16, 6))
		plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		plate.add_child(_shown)
		row.add_child(plate)
		var plus := _button("+", "Increase")
		plus.pressed.connect(func() -> void: value += step)
		row.add_child(plus)
		_presets = HBoxContainer.new()
		_presets.add_theme_constant_override("separation", 6)
		add_child(_presets)
		value = start

	func add_preset(caption: String, amount: float) -> Button:
		var chip := Button.new()
		chip.text = caption
		Kit.style_chip(chip)
		chip.toggle_mode = false
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.custom_minimum_size.y = 56
		chip.pressed.connect(func() -> void: value = amount)
		_presets.add_child(chip)
		return chip

	func _button(caption: String, id: String) -> Button:
		var button := Button.new()
		button.name = id
		button.text = caption
		Kit.style_chip(button)
		button.toggle_mode = false
		button.custom_minimum_size = Vector2(64, 60)
		button.add_theme_font_size_override("font_size", 30)
		return button


## Segmented choice; select() and selected mirror OptionButton.
class Choice extends HBoxContainer:
	signal item_selected(index: int)
	var selected := 0
	var _items: Array[Button] = []

	func _init() -> void:
		add_theme_constant_override("separation", 6)

	func add_item(caption: String) -> void:
		var chip := Button.new()
		chip.text = caption
		Kit.style_chip(chip)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var index := _items.size()
		chip.pressed.connect(func() -> void:
			select(index)
			item_selected.emit(index))
		_items.append(chip)
		add_child(chip)
		select(selected)

	func select(index: int) -> void:
		selected = clampi(index, 0, maxi(_items.size() - 1, 0))
		for item in _items.size():
			_items[item].set_pressed_no_signal(item == selected)

	func get_item_text(index: int) -> String:
		return _items[index].text
