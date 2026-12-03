extends PanelContainer
## Presentation only; never changes match state.
const COLORS := {"fire": Color("#ff7849"), "gold": Color("#ffda70"), "wind": Color("#63e7b1"), "ice": Color("#76dfff"), "lightning": Color("#e8e875"), "shadow": Color("#c59aff")}
var _label: Label
var _animation: Tween

static func caption_for(abilities: Array) -> String:
	var names := PackedStringArray()
	for item in abilities:
		if item is Dictionary and COLORS.has(item.get("theme", "")):
			names.append(str(item.get("name", "")))
	return " / ".join(names)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 24)
	add_child(_label)
	hide()

func show_abilities(abilities: Array, animated: bool, prefix: String = "필살기 발동") -> void:
	var caption := caption_for(abilities)
	if caption.is_empty():
		return
	var color := Color.WHITE
	for item in abilities:
		if item is Dictionary and COLORS.has(item.get("theme", "")):
			color = COLORS[item["theme"]]
			break
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#102039")
	style.border_color = color
	style.set_border_width_all(3)
	style.set_corner_radius_all(12)
	add_theme_stylebox_override("panel", style)
	_label.add_theme_color_override("font_color", color)
	_label.text = prefix + " · " + caption
	if _animation != null and _animation.is_valid():
		_animation.kill()
	modulate.a = 1.0
	show()
	_animation = create_tween()
	_animation.tween_interval(0.8 if animated else 1.0)
	if animated:
		_animation.tween_property(self, "modulate:a", 0.0, 0.3)
	_animation.tween_callback(hide)
