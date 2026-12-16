extends Control
## Spectator presentation. The match coordinator supplies committed snapshots and presentation data.
## PB-ART-003: the play screen's MatchDirector hands one cue per plate appearance to play_cue(); the
## outcome banner, cut-in and replay follow that cue. A tap on the stage asks to skip a running cue.
## PB-VISUAL-002-R2: the stadium fills the view; the commentary box (situation and latest play), the play log and the
## batter/pitcher cards float at the bottom, above the play screen's controls (set_bottom_inset).

signal skip_requested

const Tokens := preload("res://scripts/ui/lobby_tokens.gd")
const Clubhouse := preload("res://scripts/ui/clubhouse_theme.gd")
const Presentation := preload("res://scripts/ui/presentation.gd")
const Overlay := preload("res://scripts/ui/match/match_overlay.gd")
const BANNER_SIZES := [24, 30, 38, 50]
## Banner appears once the replayed ball has been hit (share of the motion time).
const BANNER_DELAY := 0.22
## Matches HighlightOverlay's cut-in start for home runs and walk-offs.
const CUT_IN_AT := 0.56

var _highlight_play := -1
var _animation: Tween
var _cues := false
## Seconds the ticker waits so it does not spoil a replay; set by play_cue for the next present_events.
var _ticker_delay := 0.0
var _ticker_serial := 0


func _ready() -> void:
	%EventBadge.add_theme_stylebox_override("panel", Clubhouse.badge())
	Overlay.pill(%LogToggle)
	%LogToggle.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	%Commentary.add_theme_stylebox_override("panel", Overlay.glass(18, 16, 10))
	%LogPanel.add_theme_stylebox_override("panel", Overlay.glass(16, 14, 10))
	%Situation.add_theme_font_override("font", Clubhouse.Style.bold())
	%LogToggle.toggled.connect(_toggle_log)
	%PlayHighlight.add_theme_font_override("font", Clubhouse.Style.bold())
	%EventBadge.resized.connect(func() -> void: %EventBadge.pivot_offset = %EventBadge.size * 0.5)
	$Stadium.gui_input.connect(_stage_input)
	# PB-ART-004-R1: replay moments go to the sound table; with no sound files they stay silent.
	%RunnerField.sound_event.connect(func(event: String) -> void: Presentation.current().play_event(event))
	tree_exiting.connect(_stop_loops)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			_stop_loops())


func reset() -> void:
	_highlight_play = -1
	_cues = false
	%EventBadge.hide()
	%Highlight.clear()
	%Ticker.text = ""
	%LogToggle.set_pressed_no_signal(false)
	_toggle_log(false)
	for card in [%BatterCard, %PitcherCard]:
		card.remove_meta("card_id")


func set_kits(kits: Dictionary) -> void:
	%RunnerField.set_kits(kits)
	# A match is starting: crowd bed and music, when their files are configured.
	Presentation.current().play_event("crowd_ambience")
	Presentation.current().play_event("bgm_match")


func _stop_loops() -> void:
	var presentation := Presentation.current()
	if presentation != null:
		presentation.stop_loop("ambience")
		presentation.stop_loop("bgm")


func clear_motion() -> void:
	%RunnerField.clear_motion()
	%Highlight.clear()


## Keeps the commentary and log clear of the controls the play screen draws over the bottom of the stage.
func set_bottom_inset(pixels: float) -> void:
	%Lower.offset_bottom = -maxf(pixels, 0.0)


func present_events(plays: String, details: String, outcome: String, appearance: int) -> void:
	%LogToggle.show()
	%Log.text = plays
	%MatchDetails.text = details
	_show_ticker(plays.get_slice("\n", 0).replace("   ", "  "))
	if _cues:
		return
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


func _show_ticker(line: String) -> void:
	_ticker_serial += 1
	var delay := _ticker_delay
	_ticker_delay = 0.0
	if delay <= 0.0:
		%Ticker.text = line
		return
	var serial := _ticker_serial
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		if serial == _ticker_serial:
			%Ticker.text = line)


## One cue from MatchDirector.plan(). info carries the batter's name, portrait, kit and match home runs.
func play_cue(cue: Dictionary, info: Dictionary) -> void:
	_cues = true
	var banner: Dictionary = cue.get("banner", {})
	var color := Color(str(banner.get("color", "#ffffff")))
	%PlayHighlight.text = tr(str(cue.get("outcome", "")).capitalize())
	%PlayHighlight.add_theme_color_override("font_color", color)
	%PlayHighlight.add_theme_font_size_override("font_size", BANNER_SIZES[clampi(int(banner.get("size", 0)), 0, 3)])
	%EventBadge.add_theme_stylebox_override("panel", Clubhouse.badge(color))
	%Highlight.play(cue, info)
	if _animation != null:
		_animation.kill()
	var motion := float(cue.get("motion", 0.0))
	_ticker_delay = motion * BANNER_DELAY
	%EventBadge.scale = Vector2.ONE
	if motion <= 0.0:
		%EventBadge.modulate.a = 1.0
		%EventBadge.show()
		return
	%EventBadge.hide()
	var hold := float(cue.get("hold", 0.0))
	_animation = create_tween()
	_animation.tween_interval(motion * BANNER_DELAY)
	_animation.tween_callback(_pop_banner.bind(cue))
	_animation.tween_property(%EventBadge, "scale", Vector2.ONE, 0.14).from(Vector2(1.18, 1.18))
	# A cut-in carries the headline itself, so the banner steps aside when it slides in.
	var shown := (motion * CUT_IN_AT if cue.get("cut_in", false) else hold * 0.9) - motion * BANNER_DELAY - 0.3
	_animation.tween_interval(maxf(0.0, shown))
	_animation.tween_property(%EventBadge, "modulate:a", 0.0, 0.16)


func _pop_banner(cue: Dictionary) -> void:
	%EventBadge.modulate.a = 1.0
	%EventBadge.show()
	var sound: String = {"home_run": "home_run", "strikeout": "miss", "single": "hit", "double": "hit", "triple": "hit",
		"out": "contact"}.get(cue.get("outcome", ""), "")
	if not sound.is_empty():
		Presentation.current().play(sound)
	if cue.get("kind") in ["home_run", "walk_off"]:
		# PB-INTEGRATION-007: auto matches never vibrate (haptics context "auto" is off).
		Presentation.current().haptic("homerun", "auto", "cue-%s" % str(cue.get("play", "")))


## Cuts a running cue short: the snapshot stays, only the replay, cut-in and banner timing end.
func skip_cue() -> void:
	if _animation != null:
		_animation.kill()
	_ticker_delay = 0.0
	%RunnerField.clear_motion()
	%Highlight.clear()
	%EventBadge.modulate.a = 1.0
	%EventBadge.scale = Vector2.ONE
	%EventBadge.visible = not %PlayHighlight.text.is_empty()


func _stage_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
			or (event is InputEventScreenTouch and event.pressed):
		skip_requested.emit()


func _toggle_log(open: bool) -> void:
	%LogPanel.visible = open
	# The batter and pitcher cards open with the log so the stage stays clear during play.
	%Participants.visible = open
	%LogToggle.text = tr("Hide play log" if open else "Show play log")
