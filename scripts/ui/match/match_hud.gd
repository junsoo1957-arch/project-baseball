extends Control
## Broadcast score bar: club emblems and short names, runs, inning with top/bottom arrow, outs and bases.
## Display only; every value is passed in from the committed match snapshot. A tap opens or closes the
## inning-by-inning grid (the drawer), which stays the existing %Innings node.

const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const LeagueArt := preload("res://scripts/ui/league_art.gd")
const Palette := preload("res://scripts/ui/match/team_palette.gd")

@export var drawer_path: NodePath

var _names := ["", ""]
var _scores := [0, 0]
var _inning := 1
var _bottom := false
var _outs := 0
var _bases := ["", "", ""]
var _kits: Dictionary = {}
var _live := false
var _emblems: Array = []
var _title: Font
var _serial := 0


func _ready() -> void:
	custom_minimum_size.y = maxf(custom_minimum_size.y, 92.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_title = Tokens.title_font(get_theme_default_font())
	for index in 2:
		var emblem := LeagueArt.Emblem.new()
		add_child(emblem)
		_emblems.append(emblem)
	resized.connect(_place)
	_place()


func set_clubs(away_id: String, away_name: String, home_id: String, home_name: String, kits: Dictionary,
		home_is_user := true) -> void:
	_names = [away_name, home_name]
	_kits = kits
	_emblems[0].club_id = away_id
	_emblems[0].user = false
	_emblems[0].club_name = away_name
	_emblems[1].club_id = home_id
	_emblems[1].user = home_is_user
	_emblems[1].club_name = home_name
	queue_redraw()


## delay holds the new numbers back until the replay of the play has finished, so the bar does not give the
## result away. A newer call always wins over a pending one.
func show_state(state: Dictionary, away_score: int, home_score: int, delay := 0.0) -> void:
	_serial += 1
	if delay > 0.0 and _live:
		var serial := _serial
		get_tree().create_timer(delay).timeout.connect(func() -> void:
			if serial == _serial:
				_apply(state, away_score, home_score))
		return
	_apply(state, away_score, home_score)


func _apply(state: Dictionary, away_score: int, home_score: int) -> void:
	_live = true
	_scores = [away_score, home_score]
	_inning = int(state.get("inning", 1))
	_bottom = int(state.get("half", 0)) == 1
	_outs = int(state.get("outs", 0))
	_bases = state.get("bases", ["", "", ""])
	queue_redraw()


## "3회 말" in Korean, "TOP 3" otherwise. Uses the existing TOP/BOTTOM phrases only.
static func inning_text(inning: int, bottom: bool) -> String:
	var half := str(TranslationServer.translate("BOTTOM" if bottom else "TOP"))
	return "%d회 %s" % [inning, half] if TranslationServer.get_locale().begins_with("ko") else "%s %d" % [half, inning]


func _gui_input(event: InputEvent) -> void:
	var tapped: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and event.pressed)
	if tapped and not drawer_path.is_empty():
		var drawer := get_node_or_null(drawer_path) as Control
		if drawer != null:
			drawer.visible = not drawer.visible
			accept_event()


func _place() -> void:
	var side := clampf(size.y * 0.66, 40.0, 66.0)
	for index in _emblems.size():
		var emblem: Control = _emblems[index]
		emblem.size = Vector2(side, side)
		emblem.position = Vector2(6.0 if index == 0 else size.x - side - 6.0, (size.y - side) * 0.5)
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var side := clampf(size.y * 0.66, 40.0, 66.0)
	var centre := size.x * 0.5
	var batting := 1 if _bottom else 0
	for index in 2:
		var left := index == 0
		var kit: Dictionary = _kits.get("away" if left else "home", {})
		var name_x := side + 16.0 if left else size.x - side - 16.0
		var align := HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT
		var width := maxf(40.0, centre - side - 110.0)
		var name: String = tr(_names[index])
		var origin_x := name_x if left else name_x - width
		draw_string(font, Vector2(origin_x, size.y * 0.36), name, align, width, 17, Tokens.MUTED)
		draw_string(_title, Vector2(origin_x, size.y * 0.86), str(_scores[index]), align, width, 40, Color.WHITE)
		if _live and index == batting and kit.has("main"):
			var bar_x := origin_x if left else origin_x + width - 48.0
			draw_rect(Rect2(bar_x, size.y - 7.0, 48.0, 4.0), Color(kit["accent"] if kit.get("road", false) else kit["main"]).lightened(0.25))
	if not _live:
		draw_string(_title, Vector2(centre - 60.0, size.y * 0.6), "VS", HORIZONTAL_ALIGNMENT_CENTER, 120.0, 30, Tokens.GOLD)
		return
	draw_string(_title, Vector2(centre - 70.0, size.y * 0.4), inning_text(_inning, _bottom), HORIZONTAL_ALIGNMENT_CENTER,
		140.0, 25, Tokens.GOLD)
	var arrow := PackedVector2Array([Vector2(centre - 62.0, size.y * 0.3), Vector2(centre - 54.0, size.y * 0.3 + (6.0 if _bottom else -6.0)),
		Vector2(centre - 46.0, size.y * 0.3)])
	if not _bottom:
		arrow = PackedVector2Array([Vector2(centre - 62.0, size.y * 0.33), Vector2(centre - 54.0, size.y * 0.21), Vector2(centre - 46.0, size.y * 0.33)])
	draw_colored_polygon(arrow, Tokens.GOLD)
	for out in 2 + 1:
		var at := Vector2(centre - 52.0 + out * 19.0, size.y * 0.72)
		draw_circle(at, 7.0, Tokens.ALERT if out < _outs else Color("#2a3d5c"), true, -1, true)
		draw_circle(at, 7.0, Color("#6f86a8"), false, 1.2, true)
	var diamond := Vector2(centre + 40.0, size.y * 0.7)
	var offsets := [Vector2(12, 0), Vector2(0, -12), Vector2(-12, 0)]
	for base in 3:
		var at: Vector2 = diamond + offsets[base]
		var square := PackedVector2Array([at + Vector2(0, -7), at + Vector2(7, 0), at + Vector2(0, 7), at + Vector2(-7, 0)])
		draw_colored_polygon(square, Tokens.GOLD if not str(_bases[base]).is_empty() else Color("#2a3d5c"))
		square.append(square[0])
		draw_polyline(square, Color("#6f86a8"), 1.2, true)
