extends Control
## PB-ART-003 temporary catcher seen from behind for the catcher-rear live camera: helmet, shoulders and
## chest-protector straps in the fielding club's colours, kept below the strike zone. Display only.

const Palette := preload("res://scripts/ui/match/team_palette.gd")
const INK := Color("#101a2c")

var kit: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	if kit.is_empty() or size.y < 40.0:
		return
	var main: Color = kit["main"]
	var dark: Color = kit["dark"]
	var unit := minf(size.y * 0.115, size.x * 0.2)
	var base := Vector2(size.x * 0.5, size.y + unit * 0.08)
	var back := PackedVector2Array()
	for step in 17:
		var angle := PI + PI * step / 16.0
		back.append(base + Vector2(cos(angle) * unit * 1.05, sin(angle) * unit * 0.62))
	draw_colored_polygon(back, main)
	draw_line(base + Vector2(-unit * 0.62, -unit * 0.42), base + Vector2(unit * 0.25, 0), INK.lerp(dark, 0.5), unit * 0.07, true)
	draw_line(base + Vector2(unit * 0.62, -unit * 0.42), base + Vector2(-unit * 0.25, 0), INK.lerp(dark, 0.5), unit * 0.07, true)
	var head := base + Vector2(0, -unit * 0.74)
	draw_circle(head + Vector2(0, unit * 0.04), unit * 0.36, Color(0, 0, 0, 0.3), true, -1, true)
	draw_circle(head, unit * 0.34, dark, true, -1, true)
	draw_arc(head, unit * 0.34, PI * 1.1, PI * 1.9, 12, main.lightened(0.35), unit * 0.06, true)
	draw_line(head + Vector2(-unit * 0.3, unit * 0.2), head + Vector2(unit * 0.3, unit * 0.2), Palette.SKIN.darkened(0.3), unit * 0.08, true)
