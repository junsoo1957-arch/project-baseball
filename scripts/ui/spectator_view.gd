extends VBoxContainer
## Spectator presentation. The match coordinator supplies committed snapshots and presentation data.

const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Clubhouse := preload("res://scripts/ui/clubhouse_theme.gd")

var _highlight_play := -1
var _animation: Tween


func _ready() -> void:
	%EventBadge.add_theme_stylebox_override("panel", Tokens.panel(Tokens.INK, Tokens.BORDER, 14))
	Clubhouse.button(%LogToggle)
	%LogToggle.toggled.connect(_toggle_log)
	%PlayHighlight.add_theme_font_override("font", Tokens.title_font(%PlayHighlight.get_theme_default_font()))


func reset() -> void:
	_highlight_play = -1
	%EventBadge.hide()
	%LogToggle.set_pressed_no_signal(false)
	_toggle_log(false)
	for card in [%BatterCard, %PitcherCard]:
		card.remove_meta("card_id")


func clear_motion() -> void:
	%RunnerField.clear_motion()


func present_events(plays: String, details: String, outcome: String, appearance: int) -> void:
	%Participants.show()
	%LogToggle.show()
	%Log.text = plays
	%MatchDetails.text = details
	%EventBadge.visible = not outcome.is_empty()
	if outcome.is_empty() or _highlight_play == appearance:
		return
	_highlight_play = appearance
	%PlayHighlight.text = tr(outcome.capitalize())
	var color := Tokens.GOLD if outcome == "home_run" else Color("#ff9b9b") if outcome == "strikeout" else Color("#8fedc8")
	%PlayHighlight.add_theme_color_override("font_color", color)
	if _animation != null:
		_animation.kill()
	%EventBadge.modulate.a = .72
	_animation = create_tween()
	_animation.tween_property(%EventBadge, "modulate:a", 1.0, .16)


func _toggle_log(open: bool) -> void:
	%LogPanel.visible = open
	%LogToggle.text = tr("Hide play log" if open else "Show play log")
