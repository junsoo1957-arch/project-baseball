extends RefCounted
## Shared textures from the approved handoff. The caller owns labels and game state.

const THEME := preload("res://assets/ui/approved/approved_theme.tres")
const FRAMES := {
	"C": preload("res://assets/ui/approved/cards/c.png"),
	"B": preload("res://assets/ui/approved/cards/b.png"),
	"A": preload("res://assets/ui/approved/cards/a.png"),
	"S": preload("res://assets/ui/approved/cards/s.png"),
	"SIG": preload("res://assets/ui/approved/cards/signature.png"),
}
const XP_TRACK := preload("res://assets/ui/approved/gauges/xp_track.png")
const XP_FILL := preload("res://assets/ui/approved/gauges/xp_fill.png")
const SKILL_TRACK := preload("res://assets/ui/approved/gauges/skill_track.png")
const SKILL_FILL := preload("res://assets/ui/approved/gauges/skill_fill.png")


static func gauge(bar: TextureProgressBar, skill := false) -> void:
	bar.texture_under = SKILL_TRACK if skill else XP_TRACK
	bar.texture_progress = SKILL_FILL if skill else XP_FILL
	bar.nine_patch_stretch = true
	bar.stretch_margin_left = 16
	bar.stretch_margin_right = 16
	bar.stretch_margin_top = 2
	bar.stretch_margin_bottom = 2


static func framed_portrait(portrait: Texture2D, grade: String, height: int) -> Control:
	var view := AspectRatioContainer.new()
	view.ratio = .75
	view.custom_minimum_size.y = height
	var layer := Control.new()
	view.add_child(layer)
	var artwork := TextureRect.new()
	artwork.texture = portrait
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	artwork.anchor_left = .19
	artwork.anchor_right = .81
	artwork.anchor_top = .20
	artwork.anchor_bottom = .78
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(artwork)
	var rim := TextureRect.new()
	rim.texture = FRAMES.get(grade, FRAMES["C"])
	rim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rim.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rim)
	return view
