extends "res://scripts/ui/lobby_action.gd"
## Lobby button drawn with the navy and gold design system (PB-UI-004). Keeps the lobby_action
## interface (title, subtitle, alert chip, accessible name) so routes and tests are unchanged.

const LobbyTheme := preload("res://scripts/ui/lobby_theme.gd")

## Tone for navigation tabs: inactive tabs draw no surface, the current tab draws "NavActive".


func _ready() -> void:
	super._ready()
	_restyle()
	# The medallion follows the icon, whose rect is only known after the container lays it out.
	var art := find_child("Artwork", true, false) as Control
	if art != null and layout == "menu":
		art.resized.connect(queue_redraw)
		art.item_rect_changed.connect(queue_redraw)


func _draw() -> void:
	var shade := 0.0
	match get_draw_mode():
		DRAW_PRESSED, DRAW_HOVER_PRESSED: shade = 0.22
		DRAW_HOVER: shade = -0.06
		DRAW_DISABLED: shade = 0.45
	if layout == "navigation":
		if tone == "NavActive":
			LobbyTheme.draw(self, Rect2(Vector2(6, 4), size - Vector2(12, 8)), "NavActive", 22.0, shade)
		elif shade > 0.0:
			LobbyTheme.draw(self, Rect2(Vector2(6, 4), size - Vector2(12, 8)), "Pressed", 22.0, 0.0, 1.5)
		return
	var skin := tone if LobbyTheme.SKINS.has(tone) else "Tile"
	LobbyTheme.draw(self, Rect2(Vector2.ZERO, size), skin, _radius(), shade)
	if layout == "menu":
		_draw_medallion()
	elif layout == "feature":
		var middle := size.y * 0.5
		var ink := LobbyTheme.GOLD_900 if skin == "Primary" else LobbyTheme.NAVY_950
		var tint := Color.WHITE if skin == "Primary" else LobbyTheme.GOLD_500
		for index in 2:
			var x := size.x - 46.0 + index * 16.0
			var chevron := PackedVector2Array([Vector2(x, middle - 13), Vector2(x + 12, middle), Vector2(x, middle + 13)])
			draw_polyline(chevron, Color(ink, 0.8), 10.0, true)
			draw_polyline(chevron, tint, 5.0, true)


## Dark disc with a gold ring behind the menu icon, so every icon reads at the same weight.
func _draw_medallion() -> void:
	var art := find_child("Artwork", true, false) as Control
	if art == null or art.size.y <= 0.0:
		return
	var rect := Rect2(art.global_position - global_position, art.size)
	var radius := minf(rect.size.y, rect.size.x) * 0.5 + 6.0
	var centre := rect.get_center()
	draw_circle(centre, radius, LobbyTheme.NAVY_950.lerp(LobbyTheme.NAVY_800, 0.4))
	draw_arc(centre, radius, 0.0, TAU, 48, Color(LobbyTheme.GOLD_500, 0.85), 2.5, true)


func _radius() -> float:
	return {"feature": 24.0, "badge": 22.0, "navigation": 22.0, "action": 18.0}.get(layout, 18.0)


func _restyle() -> void:
	var labels: Array[Label] = []
	for node in find_children("*", "Label", true, false):
		if node.name != "Alert":
			labels.append(node)
	match layout:
		"feature":
			var primary := tone == "Primary"
			for label in labels:
				var heading := label.get_theme_font_size("font_size") > 20
				if heading:
					LobbyTheme.heading(label, LobbyTheme.DISPLAY, Color.WHITE, 8)
					label.add_theme_color_override("font_outline_color", LobbyTheme.GOLD_900 if primary else LobbyTheme.NAVY_950)
				else:
					LobbyTheme.body(label, 17, LobbyTheme.GOLD_900 if primary else LobbyTheme.TEXT_DIM)
					if primary:
						# Dark ink on the gold face reads better than light text with an outline.
						label.add_theme_constant_override("outline_size", 0)
		"menu":
			for label in labels:
				if label == _subtitle_label:
					LobbyTheme.body(label, LobbyTheme.CAPTION, LobbyTheme.TEXT_DIM)
				else:
					LobbyTheme.heading(label, 21, LobbyTheme.TEXT, 5)
		"navigation":
			var active := tone == "NavActive"
			for label in labels:
				LobbyTheme.heading(label, 18, Color.WHITE if active else LobbyTheme.TEXT_DIM, 5)
				if active:
					label.add_theme_color_override("font_outline_color", LobbyTheme.GOLD_900)
		"badge":
			for label in labels:
				LobbyTheme.heading(label, 17, LobbyTheme.TEXT, 6)
	var ring := get_theme_stylebox("focus") as StyleBoxFlat
	if ring != null:
		ring.border_color = LobbyTheme.GOLD_300
