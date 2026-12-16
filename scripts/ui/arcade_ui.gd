extends RefCounted

const Clubhouse := preload("res://scripts/ui/clubhouse_theme.gd")

## PB-UI-007: practice buttons use the same flat tones as the match screens (no glossy frames).
const TONES := {"blue": "Primary", "violet": "Secondary", "gold": "Reward", "navy": "Neutral"}


static func button(control: Button, tint: String, icon: Texture2D = null, stacked := false) -> void:
	Clubhouse.button(control, TONES.get(tint, "Neutral"), icon, stacked)
	control.icon = icon


static func panel(control: PanelContainer) -> void:
	control.add_theme_stylebox_override("panel", Clubhouse.Style.flat(Clubhouse.Style.NAVY, 22, 16, 12))
