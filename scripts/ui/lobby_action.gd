extends Button
## Native button interaction with independent artwork and localized text.

const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Clubhouse := preload("res://scripts/ui/clubhouse_theme.gd")

@export var tone := "Neutral"
@export var artwork: Texture2D
@export var title := ""
@export var subtitle := ""
@export_enum("tile", "feature", "navigation", "reward") var layout := "tile"
var _subtitle_label: Label


func _ready() -> void:
	Clubhouse.button(self, tone)
	clip_contents = true
	var illustrated := layout in ["feature", "reward"]
	var content: BoxContainer = HBoxContainer.new() if illustrated else VBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 7
	content.offset_right = -7
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 12 if illustrated else 3)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	var image := TextureRect.new()
	image.texture = artwork
	image.custom_minimum_size = Vector2(63, 57)
	if layout == "feature":
		image.custom_minimum_size = Vector2(108, 84)
	elif layout == "reward":
		image.custom_minimum_size = Vector2(155, 118)
	image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(image)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(words)
	var heading := _label(tr(title), 31 if illustrated else 19, Color.WHITE)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if illustrated else HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_override("font", Tokens.title_font(get_theme_default_font()))
	words.add_child(heading)
	if illustrated:
		_subtitle_label = _label("", 17, Tokens.GOLD if layout == "reward" else Tokens.MUTED)
		words.add_child(_subtitle_label)
		var arrow := _label("»", 30, Tokens.GOLD)
		arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		content.add_child(arrow)
	elif layout == "navigation" and tone == "Neutral":
		flat = true
	set_subtitle(subtitle)


func set_subtitle(value: String) -> void:
	var localized := tr(value)
	if _subtitle_label != null:
		_subtitle_label.text = localized
	accessibility_name = tr(title) if localized.is_empty() else "%s · %s" % [tr(title), localized]


func _label(value: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if value != "»":
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_outline_color", Tokens.INK)
	label.add_theme_constant_override("outline_size", 5)
	return label
