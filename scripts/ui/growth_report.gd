extends Control
## PB-UI-009: full-screen growth result shown after a training session (club growth, career amateur and pro).
## It only draws the report the caller builds from saved results; it never changes game state.
## Report keys (all optional but "name"):
##   title, name, subtitle            text
##   xp: {gain, level_before, level, max_level, from, to, caption}   from/to are 0..1 progress in the level
##       or {gain, total_before, total, caption} where XP has no levels (career)
##   condition: {before, after}
##   skills: [[name, before, after]], ovr: [before, after], ovr_label (default "OVR")
##   graph: {title, hint, labels: [], marks: [], series: [{name, values: [], color}]}
##   rival: {title, hint, name, rows: [[name, mine, theirs]], note}
##   facts: values for the coach line (see coach_line), actions: [[caption, Callable, id]]

signal closed

const Kit := preload("res://scripts/ui/roster_kit.gd")
const Style := preload("res://scripts/ui/career_style.gd")
const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const COACH_ICON := preload("res://assets/ui/approved/icons/growth.png")
const FEEDBACK := "res://data/config/coach_feedback.json"
const LINE_KEYS := ["max_level", "level_up", "low_condition", "skill_up", "rest", "near_level", "steady"]
const RIVAL_KEYS := ["ahead", "even", "behind"]
const PLACEHOLDERS := ["level", "level_before", "gains", "condition", "condition_before", "xp", "remaining", "rival",
	"gap"]
const LOW_CONDITION := 40
const DURATION := 1.1
const OTHER := Color("#9aa8bd")

var report: Dictionary = {}
var progress := 0.0
var _xp_bar: Control
var _xp_label: Label
var _level_label: Label
var _rows: Array = []
var _chart: Control
var _tween: Tween


static func open(owner: Control, data: Dictionary) -> Control:
	var view: Control = load("res://scripts/ui/growth_report.gd").new()
	view.name = "GrowthResult"
	view.report = data
	owner.add_child(view)
	return view


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var margins := Kit.overlay(self, "Layer")
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	margins.add_child(body)
	var head := Kit.header(str(report.get("title", tr("Growth result"))))
	head.get_node("Back").pressed.connect(close)
	body.add_child(head)
	var column := Kit.scroll(body)
	_hero(column)
	var grid := Kit.columns(column)
	if report.has("xp"):
		_xp_panel(grid)
	if report.has("skills") or report.has("condition"):
		_skill_panel(grid)
	if report.has("graph"):
		_graph_panel(grid)
	if report.has("rival"):
		_rival_panel(grid)
	var line := coach_line(report.get("facts", {}))
	if not line.is_empty():
		_coach_panel(grid, line)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	body.add_child(bar)
	for entry in report.get("actions", []):
		var extra := Kit.action(entry[0], "Menu")
		extra.name = entry[2]
		extra.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		extra.pressed.connect(func() -> void:
			close()
			(entry[1] as Callable).call())
		bar.add_child(extra)
	var done := Kit.action(tr("Confirm"), "Active")
	done.name = "Confirm"
	done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	done.pressed.connect(close)
	bar.add_child(done)
	_animate(0.0)
	_tween = create_tween()
	_tween.tween_interval(0.2)
	_tween.tween_method(_animate, 0.0, 1.0, DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func close() -> void:
	if is_queued_for_deletion():
		return
	hide()
	closed.emit()
	queue_free()


## Jumps every count-up to its final value (tests and captures).
func finish() -> void:
	if _tween != null:
		_tween.kill()
	_animate(1.0)


func _hero(parent: Control) -> void:
	var panel := Kit.panel(18)
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var name_label := Kit.label(str(report.get("name", "")), 34, Color.WHITE, true)
	name_label.name = "PlayerName"
	box.add_child(name_label)
	if report.has("subtitle"):
		box.add_child(Kit.label(str(report["subtitle"]), 19, Kit.MUTED))
	var tags := HFlowContainer.new()
	tags.add_theme_constant_override("h_separation", 8)
	box.add_child(tags)
	var xp: Dictionary = report.get("xp", {})
	if int(xp.get("gain", 0)) > 0:
		tags.add_child(Kit.tag("+%d XP" % int(xp["gain"]), Color(Style.ACCENT, 0.3), Color.WHITE, 19))
	if int(xp.get("level", 0)) > int(xp.get("level_before", 0)):
		tags.add_child(Kit.tag(tr("LEVEL UP") + "  Lv %d → %d" % [int(xp["level_before"]), int(xp["level"])],
			Color(Kit.VALUE, 0.9), Style.INK, 19))
	if report.has("ovr"):
		var ovr: Array = report["ovr"]
		tags.add_child(Kit.tag("%s %d → %d" % [str(report.get("ovr_label", "OVR")), int(ovr[0]), int(ovr[1])],
			Color(1, 1, 1, 0.12), Color.WHITE, 19))


func _card(parent: Control, title: String, hint := "") -> VBoxContainer:
	var panel := Kit.panel(16)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(Kit.section(title, hint))
	return box


func _xp_panel(parent: Control) -> void:
	var xp: Dictionary = report["xp"]
	var box := _card(parent, tr("Experience"), str(xp.get("caption", "")))
	box.name = "Experience"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	_level_label = Kit.label("", 40, Color.WHITE, true)
	_level_label.name = "Level"
	row.add_child(_level_label)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(right)
	_xp_label = Kit.label("", 24, Kit.UP, true)
	_xp_label.name = "Gain"
	_xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_xp_label)
	if xp.has("level"):
		_xp_bar = Kit.meter(float(xp.get("from", 0.0)), Style.ACCENT, 16)
		_xp_bar.name = "XpBar"
		box.add_child(_xp_bar)


func _skill_panel(parent: Control) -> void:
	var box := _card(parent, tr("Ability change"), tr("Before → after"))
	box.name = "Abilities"
	if report.has("condition"):
		var condition: Dictionary = report["condition"]
		_stat_row(box, tr("Condition"), int(condition["before"]), int(condition["after"]), Style.GOOD)
	for entry in report.get("skills", []):
		_stat_row(box, str(entry[0]), int(entry[1]), int(entry[2]), Style.ACCENT)


func _stat_row(parent: Control, title: String, before: int, after: int, tint: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var name_label := Kit.label(title, 20, Kit.MUTED, true)
	name_label.custom_minimum_size.x = 92
	row.add_child(name_label)
	var bar := Kit.StatBar.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	var value := Kit.label("", 22, Color.WHITE, true)
	value.custom_minimum_size.x = 52
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	var delta := Kit.label(_signed(after - before), 20, _delta_color(after - before), true)
	delta.custom_minimum_size.x = 52
	delta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(delta)
	_rows.append({"bar": bar, "value": value, "delta": delta, "before": before, "after": after, "tint": tint})


func _graph_panel(parent: Control) -> void:
	var graph: Dictionary = report["graph"]
	var box := _card(parent, str(graph.get("title", "")), str(graph.get("hint", "")))
	box.name = "History"
	_chart = LineChart.new()
	_chart.name = "Chart"
	_chart.labels = graph.get("labels", [])
	_chart.marks = graph.get("marks", [])
	_chart.series = graph.get("series", [])
	box.add_child(_chart)
	var legend := HFlowContainer.new()
	legend.add_theme_constant_override("h_separation", 14)
	box.add_child(legend)
	for line in _chart.series:
		var key := Kit.label("● " + str(line.get("name", "")), 17, line.get("color", Style.ACCENT), true)
		legend.add_child(key)


func _rival_panel(parent: Control) -> void:
	var rival: Dictionary = report["rival"]
	var box := _card(parent, str(rival.get("title", tr("Starting competition"))), str(rival.get("hint", "")))
	box.name = "Rival"
	if rival.has("name"):
		var names := HBoxContainer.new()
		box.add_child(names)
		var mine := Kit.label("● " + tr("Me"), 18, Style.ACCENT, true)
		mine.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		names.add_child(mine)
		names.add_child(Kit.label("● " + str(rival["name"]), 18, OTHER, true))
	for entry in rival.get("rows", []):
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		box.add_child(row)
		var line := HBoxContainer.new()
		row.add_child(line)
		var title := Kit.label(str(entry[0]), 19, Kit.MUTED, true)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(title)
		var gap := int(entry[1]) - int(entry[2])
		line.add_child(Kit.label("%d  vs  %d" % [int(entry[1]), int(entry[2])], 19, Color.WHITE, true))
		var mark := Kit.label("  " + _signed(gap), 19, _delta_color(gap), true)
		mark.custom_minimum_size.x = 48
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(mark)
		row.add_child(Kit.meter(float(entry[1]) / Style.SKILL_MAX, Style.ACCENT, 8))
		row.add_child(Kit.meter(float(entry[2]) / Style.SKILL_MAX, OTHER, 8))
	if rival.has("note"):
		box.add_child(Kit.label(str(rival["note"]), 18, Kit.MUTED))


func _coach_panel(parent: Control, line: String) -> void:
	var box := _card(parent, tr("Coach feedback"))
	box.name = "Coach"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	row.add_child(Kit.disc(COACH_ICON, 56))
	var text := Kit.label(line, 21, Color.WHITE)
	text.name = "CoachLine"
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(text)


func _animate(value: float) -> void:
	progress = value
	var xp: Dictionary = report.get("xp", {})
	if _level_label != null and _xp_bar == null:
		_level_label.text = "%d XP" % roundi(lerpf(float(xp.get("total_before", 0)), float(xp.get("total", 0)), value))
		_xp_label.text = "+%d XP" % roundi(float(xp.get("gain", 0)) * value)
	if _xp_bar != null:
		var levels := int(xp.get("level", 1)) - int(xp.get("level_before", 1))
		var start := float(xp.get("from", 0.0))
		var end := float(xp.get("to", 0.0))
		var point := start + value * (levels + end - start)
		var passed := mini(levels, floori(point))
		var fill := end if value >= 1.0 else clampf(point - passed, 0.0, 1.0)
		_xp_bar.ratio = fill
		_xp_bar.queue_redraw()
		_level_label.text = "Lv %d" % (int(xp.get("level_before", 1)) + passed)
		_xp_label.text = "+%d XP" % roundi(float(xp.get("gain", 0)) * value)
	for row in _rows:
		var now := lerpf(float(row["before"]), float(row["after"]), value)
		(row["bar"] as Kit.StatBar).show_values(float(row["before"]), now, Style.SKILL_MAX, row["tint"])
		(row["value"] as Label).text = str(roundi(now))
		(row["delta"] as Label).modulate.a = clampf(value * 2.0 - 1.0, 0.0, 1.0)
	if _chart != null:
		_chart.reveal = value
		_chart.queue_redraw()


## Picks the first coach line whose condition the real result meets and fills it with that result's numbers.
## facts: level, level_before, max_level, xp, remaining, gains (text), skill_delta, condition, condition_before,
## action, rival, mine, theirs. Returns "" when the feedback file is missing or invalid.
static func coach_line(facts: Dictionary, config: Variant = null) -> String:
	if facts.is_empty():
		return ""
	if config == null:
		config = JSON.parse_string(FileAccess.get_file_as_string(FEEDBACK)) if FileAccess.file_exists(FEEDBACK) else null
	if not valid_feedback(config):
		return ""
	var values := facts.duplicate()
	var level := int(facts.get("level", 0))
	var condition := int(facts.get("condition", -1))
	var met := {
		"max_level": facts.has("max_level") and level >= int(facts["max_level"]) and level > int(facts.get("level_before", level)),
		"level_up": level > int(facts.get("level_before", level)),
		"low_condition": condition >= 0 and condition < LOW_CONDITION and condition < int(facts.get("condition_before", condition)),
		"skill_up": int(facts.get("skill_delta", 0)) > 0,
		"rest": str(facts.get("action", "")) == "rest" and condition > int(facts.get("condition_before", condition)),
		"near_level": facts.has("remaining") and int(facts["remaining"]) > 0 and int(facts["remaining"]) <= int(facts.get("xp", 0)),
		"steady": true,
	}
	var lines := PackedStringArray()
	for entry in config["lines"]:
		if met[entry["when"]]:
			lines.append(str(entry["text"]).format(values))
			break
	if facts.has("rival") and facts.has("mine") and facts.has("theirs"):
		var gap := int(facts["mine"]) - int(facts["theirs"])
		values["gap"] = absi(gap)
		var state := "ahead" if gap > 0 else ("even" if gap == 0 else "behind")
		for entry in config["rival"]:
			if entry["when"] == state:
				lines.append(str(entry["text"]).format(values))
				break
	return " ".join(lines).replace("  ", " ").strip_edges()


static func valid_feedback(config: Variant) -> bool:
	if config is not Dictionary or int(config.get("version", 0)) != 1:
		return false
	var pattern := RegEx.create_from_string("\\{(\\w+)\\}")
	for group in [["lines", LINE_KEYS], ["rival", RIVAL_KEYS]]:
		var entries: Variant = config.get(group[0])
		if entries is not Array or entries.is_empty():
			return false
		for entry in entries:
			if entry is not Dictionary or entry.get("when") not in group[1] or entry.get("text") is not String \
					or str(entry["text"]).strip_edges().is_empty():
				return false
			for found in pattern.search_all(entry["text"]):
				if found.get_string(1) not in PLACEHOLDERS:
					return false
	return config["lines"].any(func(entry: Dictionary) -> bool: return entry["when"] == "steady")


static func _signed(value: int) -> String:
	return "±0" if value == 0 else "%+d" % value


static func _delta_color(value: int) -> Color:
	return Kit.UP if value > 0 else (Kit.MUTED if value == 0 else Color("#ff8a80"))


## Line chart of a few saved records: one line per series, point labels underneath, an optional mark above.
class LineChart extends Control:
	var series: Array = []
	var labels: Array = []
	var marks: Array = []
	var reveal := 1.0

	func _init() -> void:
		custom_minimum_size = Vector2(240, 230)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var font := get_theme_default_font()
		var count := 0
		var low := INF
		var high := -INF
		for line in series:
			var values: Array = line.get("values", [])
			count = maxi(count, values.size())
			for value in values:
				low = minf(low, float(value))
				high = maxf(high, float(value))
		if count == 0:
			return
		var spread := maxf(high - low, 4.0)
		low = floorf(low - spread * 0.15)
		high = ceilf(high + spread * 0.15)
		var area := Rect2(48, 26, size.x - 62, size.y - 62)
		for step in 3:
			var level := lerpf(low, high, step / 2.0)
			var y := area.end.y - area.size.y * step / 2.0
			draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), Color(1, 1, 1, 0.1), 1.0)
			draw_string(font, Vector2(0, y + 6), str(roundi(level)), HORIZONTAL_ALIGNMENT_RIGHT, 40, 16,
				Style.ON_NAVY_MUTED)
		var spacing := area.size.x / maxf(count - 1, 1)
		var shown := floori(reveal * (count - 1) + 0.0001) + 1
		var every := maxi(1, ceili(count * 58.0 / maxf(area.size.x, 1.0)))
		for index in count:
			if index < labels.size() and (index % every == 0 or index == count - 1):
				draw_string(font, Vector2(area.position.x + spacing * index - 40 if count > 1 else area.get_center().x - 40,
					area.end.y + 30), str(labels[index]), HORIZONTAL_ALIGNMENT_CENTER, 80, 15, Style.ON_NAVY_MUTED)
		for line_index in series.size():
			var line: Dictionary = series[line_index]
			var values: Array = line.get("values", [])
			var tint: Color = line.get("color", Style.ACCENT)
			var points := PackedVector2Array()
			for index in mini(values.size(), shown):
				var x := area.position.x + spacing * index if count > 1 else area.get_center().x
				points.append(Vector2(x, area.end.y - area.size.y * (float(values[index]) - low) / (high - low)))
			if points.size() > 1:
				draw_polyline(points, tint, 3.0, true)
			for index in points.size():
				var last := index == values.size() - 1
				draw_circle(points[index], 7.0 if last else 4.5, tint, true, -1.0, true)
				if last:
					draw_circle(points[index], 3.0, Style.NAVY, true, -1.0, true)
					draw_string(font, points[index] + Vector2(-40, -14), str(roundi(float(values[index]))),
						HORIZONTAL_ALIGNMENT_CENTER, 80, 18, Color.WHITE)
				elif line_index == 0 and index < marks.size() and not str(marks[index]).is_empty():
					draw_string(font, points[index] + Vector2(-40, -12), str(marks[index]), HORIZONTAL_ALIGNMENT_CENTER,
						80, 14, Kit.VALUE)
