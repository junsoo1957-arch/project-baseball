extends Control
## Player career: draws the saved career state. PB-UI-006 navy-white layouts for every stage; the store, rules and
## saves are untouched and each button calls the same store method (and keeps the same node name) as before.

signal back_requested

const Store = preload("res://scripts/infrastructure/career_store.gd")
const Draft = preload("res://scripts/domain/career_draft.gd")
const LeagueArt = preload("res://scripts/ui/league_art.gd")
const Season = preload("res://scripts/domain/career_season.gd")
const CareerCatalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Pro = preload("res://scripts/domain/career_pro.gd")
const Tournament = preload("res://scripts/domain/career_tournament.gd")
const Growth = preload("res://scripts/domain/career_growth.gd")
const Setup = preload("res://scripts/services/career_setup.gd")
const Opening = preload("res://scripts/ui/career_opening.gd")
const MatchScreen = preload("res://scenes/match/play_match_screen.tscn")
const STADIUM = preload("res://assets/stadiums/outdoor_sunset.webp")
const PORTRAIT = preload("res://assets/characters/fx/encore/cut_in_portrait.jpg")
const Style = preload("res://scripts/ui/career_style.gd")
const Presentation = preload("res://scripts/ui/presentation.gd")
const StoryPlayer = preload("res://scripts/ui/career_story_player.gd")
const Report = preload("res://scripts/ui/growth_report.gd")
const PRESENTATION := "res://data/ui/career_presentation.json"
const AMATEUR_DAYS := {0: "훈련", 1: "경기", 2: "훈련", 3: "경기", 4: "훈련", 5: "훈련", 6: "경기", 7: "드래프트"}
const RESULT_NAMES := {"WIN": "승리", "LOSS": "패배", "DRAW": "무승부"}
## Height of a folded header (its top bar) and the widest a column of cards grows on unfolded or split screens.
const FOLDED := 100.0
const MAX_CONTENT := 760.0

var save_directory := Store.DEFAULT_DIRECTORY
var _store: Store
var _shell: Control
## True while a PB-UI-006 layout is on screen (every view since R2); _button follows it.
var _modern := false
var _look: Dictionary = {}
var _body: VBoxContainer
var _dock: VBoxContainer
var _status: Label
var _match_screen: Control
var _pending_result: Dictionary = {}
var _pro_story := ""
var _view_season := 0
var _story: StoryPlayer
## Screen-only state: "profile" while the player profile is open.
var _panel := ""
## Screen-only state: "closing" while the coach's last talk is open over the final tournament result.
var _scene := ""
## PB-UI-007: the folding header of the current page and the controls kept to a readable width.
var _fold := {}
var _frames: Array = []


func _ready() -> void:
	_store = Store.new(save_directory)
	_store.open()
	resized.connect(_fit_width)
	_render()


func _render() -> void:
	_clear_view()
	_fit_width.call_deferred()
	var profile := {} if _store.blocked else _store.state()
	var pending := "" if _store.blocked else _store.pending_dialogue()
	if not profile.is_empty() and _panel.is_empty() and _story_checkpoint(profile, pending):
		return
	match _view_mode(profile, pending):
		"story":
			_tournament_story(pending)
			return
		"plan":
			_plan_story(profile)
			return
		"mentor":
			_mentor_story(profile)
			return
		"home":
			_home_view(profile)
			return
		"profile":
			_profile_view(profile)
			return
	if _store.blocked:
		_page("선수 커리어", "커리어 저장본 확인", "저장본을 읽지 못했습니다.")
		return
	match profile["stage"]:
		"opening": _opening(int(profile["opening_page"]))
		"creation": _creation()
		"training_result": _training_result(profile)
		"complete": _completed(profile)
		"draft_wait": _draft_wait(profile)
		"draft_result": _draft_offer(profile)
		"draft_retry": _draft_retry(profile)
		"tryout_ready": _tryout_ready(profile)
		"contract_signed", "pro_welcome": _pro_entry(profile)
		"pro_home": _pro_home(profile)


func _clear_view() -> void:
	if is_instance_valid(_shell):
		remove_child(_shell)
		_shell.queue_free()
	_shell = null
	_story = null
	_dock = null
	_fold = {}
	_frames.clear()


## Which layout draws the current state: home, story conversation, profile, or a stage page.
func _view_mode(profile: Dictionary, pending: String) -> String:
	if profile.is_empty():
		return "page"
	if not pending.is_empty() and (pending != "closing" or _scene == "closing"):
		return "story"
	if _panel == "profile" and profile.has("athlete"):
		return "profile"
	if profile["stage"] in ["training", "match_ready"]:
		return "home"
	if profile["stage"] != "pro_home" or profile.get("pro", {}).is_empty() or profile.get("season", {}).is_empty():
		return "page"
	if _pro_story in ["workshop", "public"]:
		return "mentor"
	var year: Dictionary = profile["season"]
	if not _pro_story.is_empty() or _view_season > 0 or year["archive"].size() == year["number"]:
		return "page"
	return "plan" if profile["pro"]["plan"].is_empty() else "home"


func _open_profile() -> void:
	_panel = "profile"
	_render()


func _open_scene(scene: String) -> void:
	_scene = scene
	_render()


# --- Stage page frame ---------------------------------------------------------------------------------------------

## Navy header (back, episode, the player's badge and the page title) over a scrolling column of cards, with the
## page's actions and the status line in a white dock at the bottom. PB-UI-007: the cards scroll under the header,
## which folds into its top bar (the title moves next to the back button) as the page scrolls.
func _page(episode: String, title: String, note := "", profile := {}) -> void:
	_modern_shell(Style.PAGE)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 0)
	_shell.add_child(column)
	var area := _scroll_area(column, 32)
	var head := Control.new()
	head.name = "CareerHeader"
	head.clip_contents = true
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	area.add_child(head)
	var band := Panel.new()
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := Style.flat(Style.NAVY, 30)
	fill.corner_radius_top_left = 0
	fill.corner_radius_top_right = 0
	band.add_theme_stylebox_override("panel", fill)
	band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	head.add_child(band)
	var stack := VBoxContainer.new()
	stack.name = "HeaderStack"
	stack.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	stack.offset_top = 18
	stack.add_theme_constant_override("separation", 14)
	head.add_child(stack)
	var bar := _top_bar(stack, episode)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	stack.add_child(row)
	if profile.has("athlete"):
		var athlete: Dictionary = profile["athlete"]
		var badge := Style.portrait(row, "pitcher", "", Setup.colors(athlete["appearance"]), Vector2(124, 124))
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override("separation", 4)
	row.add_child(text)
	if profile.has("athlete"):
		Style.label(text, _identity(profile), 20, Style.ON_NAVY_MUTED)
	Style.label(text, title, 40, Style.ON_NAVY, true)
	if not note.is_empty():
		Style.label(text, note, 21, Style.ON_NAVY_MUTED)
	var compact := _compact(bar, title, profile)
	_fold_header(head, stack, [row], [compact])
	var dock := PanelContainer.new()
	dock.name = "CareerDock"
	var sheet := Style.flat(Style.CARD, 0, 24, 18)
	sheet.corner_radius_top_left = 26
	sheet.corner_radius_top_right = 26
	sheet.content_margin_bottom = 30
	dock.add_theme_stylebox_override("panel", sheet)
	column.add_child(dock)
	_dock = VBoxContainer.new()
	_dock.add_theme_constant_override("separation", 12)
	dock.add_child(_dock)
	_frames.append([dock, "content"])
	_status = Style.label(_dock, _store.status, 20, Style.INK)
	_status.name = "CareerStatus"
	_status.add_theme_stylebox_override("normal", Style.flat(Style.HOLD, 14, 18, 10))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.visible = not _store.status.is_empty()


# --- PB-UI-007: scrolling page with a folding header --------------------------------------------------------------

## The page body: a ScrollContainer filling a clipped area (the header is laid over its top), with the cards in
## `_body`. Cards keep a readable width on wide screens (unfolded phones, split screens) and sit in the middle.
func _scroll_area(parent: Control, bottom: int) -> Control:
	var area := Control.new()
	area.name = "CareerArea"
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.clip_contents = true
	parent.add_child(area)
	var scroll := ScrollContainer.new()
	scroll.name = "CareerScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	area.add_child(scroll)
	var margin := MarginContainer.new()
	margin.name = "CareerMargin"
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", bottom)
	scroll.add_child(margin)
	_frames.append([margin, "margin"])
	_body = VBoxContainer.new()
	_body.name = "CareerContent"
	_body.add_theme_constant_override("separation", 20)
	margin.add_child(_body)
	_fold = {"area": area, "scroll": scroll, "margin": margin}
	return area


## Lays `head` over the top of the page. Open, it is as tall as `stack` (and the cards start below it); scrolled,
## it shrinks with the cards down to its top bar while `wide` fades out and `narrow` (the bar's title) fades in.
func _fold_header(head: Control, stack: Control, wide: Array, narrow: Array, open := 0.0) -> void:
	_fold.merge({"head": head, "stack": stack, "wide": wide, "narrow": narrow, "open": open, "full": open})
	var scroll: ScrollContainer = _fold["scroll"]
	scroll.set_meta("touch_scroll_handles", [head])
	scroll.get_v_scroll_bar().value_changed.connect(_refold)
	_frames.append([stack, "offsets"])
	(_fold["area"] as Control).resized.connect(_measure_fold)
	stack.minimum_size_changed.connect(_measure_fold, CONNECT_DEFERRED)
	_measure_fold()


func _measure_fold() -> void:
	if _fold.is_empty() or not is_instance_valid(_fold.get("head")):
		return
	var stack: Control = _fold["stack"]
	var full: float = _fold["open"] if _fold["open"] > 0.0 else stack.offset_top + stack.get_combined_minimum_size().y + 32
	_fold["full"] = full
	(_fold["margin"] as MarginContainer).add_theme_constant_override("margin_top", int(full) + 24)
	_refold()


func _refold(_value := 0.0) -> void:
	if _fold.is_empty() or not is_instance_valid(_fold.get("head")):
		return
	var full: float = _fold["full"]
	var offset := float((_fold["scroll"] as ScrollContainer).scroll_vertical)
	var t := clampf(offset / maxf(1.0, full - FOLDED), 0.0, 1.0)
	(_fold["head"] as Control).offset_bottom = maxf(FOLDED, full - offset)
	for node in _fold["wide"]:
		_fade(node, 1.0 - smoothstep(0.0, 0.6, t))
	for node in _fold["narrow"]:
		_fade(node, smoothstep(0.55, 1.0, t))


func _fade(node: CanvasItem, alpha: float) -> void:
	if not is_instance_valid(node):
		return
	node.modulate.a = alpha
	node.visible = alpha > 0.02


## The folded title in the top bar: the player's small badge and the page title.
func _compact(bar: HBoxContainer, title: String, profile := {}) -> HBoxContainer:
	var holder: Control = bar.get_node("Gap")
	var line := HBoxContainer.new()
	line.name = "FoldedTitle"
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 12
	line.offset_right = -12
	line.add_theme_constant_override("separation", 12)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	holder.add_child(line)
	if profile.has("athlete"):
		var badge := Style.portrait(line, "pitcher", "", Setup.colors(profile["athlete"]["appearance"]), Vector2(48, 48))
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var label := Style.label(line, title, 25, Style.ON_NAVY, true)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.visible = false
	return line


## Keeps page content at a readable width in the middle of wide screens (`_frames` entries: [control, kind]).
func _fit_width() -> void:
	var width := size.x
	var inset := maxf(24.0, (width - MAX_CONTENT) * 0.5)
	for entry in _frames:
		var control: Control = entry[0]
		if not is_instance_valid(control):
			continue
		match entry[1]:
			"margin":
				control.add_theme_constant_override("margin_left", int(inset))
				control.add_theme_constant_override("margin_right", int(inset))
			"offsets":
				control.offset_left = inset + 2.0
				control.offset_right = -inset - 2.0
			"content":
				var box: StyleBoxFlat = control.get_theme_stylebox("panel")
				box.content_margin_left = inset
				box.content_margin_right = inset


func _top_bar(parent: Control, episode: String, caption := "‹  감독 모드", action := Callable(), id := "LeaveCareer") -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.name = "TopBar"
	parent.add_child(bar)
	var back := Style.button(bar, caption, action if action.is_valid() else back_requested.emit, id, "Ghost", 58)
	back.add_theme_font_size_override("font_size", 21)
	back.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var gap := Control.new()
	gap.name = "Gap"
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(gap)
	if not episode.is_empty():
		Style.chip(bar, episode).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return bar


func _identity(profile: Dictionary) -> String:
	var athlete: Dictionary = profile["athlete"]
	var team := "아마추어"
	var number := int(athlete["number"])
	if profile.get("draft", {}).has("contract"):
		team = profile["draft"]["contract"]["club_name"]
		number = int(profile["draft"]["membership"]["jersey"])
	return "#%02d %s  ·  %s  ·  %s" % [number, athlete["name"], Setup.POSITIONS[athlete["position"]], team]


## One full-width action in the dock (or a row of them with `row`).
func _act(caption: String, action: Callable, id: String, tone := "Primary", row: HBoxContainer = null) -> Button:
	var button := Style.button(row if row != null else _dock, caption, action, id, tone)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button


func _act_row() -> HBoxContainer:
	return _row(_dock)


## A quoted line; "Speaker · line" texts show the speaker above the line.
func _say(parent: Control, text: String) -> void:
	var cut := text.find(" · ")
	if cut > 0 and cut <= 12:
		_quote(parent, text.left(cut), text.substr(cut + 3))
	elif not text.is_empty():
		Style.label(parent, text, 22, Style.INK)


func _pair(parent: Control, key: String, value: String, strong := false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var caption := Style.label(row, key, 20, Style.MUTED)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var shown := Style.label(row, value, 21, Style.ACCENT if strong else Style.INK, true)
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	shown.autowrap_mode = TextServer.AUTOWRAP_OFF
	return row


func _hold_text(key: String) -> String:
	return str(_presentation().get("provisional", {}).get(key, "검수용 임시 수치"))


func _action_name(action: String) -> String:
	if action == "rest":
		return "휴식"
	if action == "balanced_training":
		return "균형 훈련"
	return Setup.SKILLS.get(action, action) + " 집중 훈련"


# --- EP.00 opening and EP.01 creation ------------------------------------------------------------------------------

func _opening(page: int) -> void:
	_modern_shell(Style.NAVY)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 0)
	_shell.add_child(column)
	var top := MarginContainer.new()
	for edge in ["left", "right"]:
		top.add_theme_constant_override("margin_" + edge, 24)
	top.add_theme_constant_override("margin_top", 18)
	top.add_theme_constant_override("margin_bottom", 18)
	column.add_child(top)
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	top.add_child(head)
	_top_bar(head, "EP.00 · 꿈의 시작")
	Style.label(head, "과거 챔피언십 결승전 · D-1", 21, Style.ON_NAVY_MUTED)
	_body = VBoxContainer.new()
	_body.name = "CareerContent"
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 0)
	column.add_child(_body)
	var caption := ""
	var score: Label
	var replay: Opening
	match page:
		0, 1:
			score = Style.label(_body, "원정 4  :  2 홈   ·   9회 말   ·   2아웃 만루", 23, Style.ON_NAVY, true)
			score.add_theme_stylebox_override("normal", Style.flat(Style.NAVY_SOFT, 0, 24, 12))
			score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			replay = Opening.new()
			replay.playing = page == 1
			replay.size_flags_vertical = Control.SIZE_EXPAND_FILL
			_body.add_child(replay)
			caption = "문시아가 타석에 들어섭니다." if page == 0 else "투수가 공을 던집니다."
		2, 3:
			var picture := TextureRect.new()
			picture.texture = PORTRAIT if page == 2 else STADIUM
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
			_body.add_child(picture)
			caption = "작은 방의 텔레비전에서 본 장면. 언젠가 저 무대에 서고 싶다는 꿈이 생겼습니다." if page == 2 else \
				"등록과 훈련에 쓸 하루가 남았습니다. 다음 날 아침, 아마추어 야구장으로 향합니다."
	var bottom := MarginContainer.new()
	for edge in ["left", "right"]:
		bottom.add_theme_constant_override("margin_" + edge, 24)
	bottom.add_theme_constant_override("margin_top", 22)
	bottom.add_theme_constant_override("margin_bottom", 30)
	column.add_child(bottom)
	var dock := VBoxContainer.new()
	dock.add_theme_constant_override("separation", 12)
	bottom.add_child(dock)
	var copy := Style.label(dock, caption, 28, Style.ON_NAVY)
	copy.add_theme_constant_override("line_spacing", 8)
	copy.custom_minimum_size.y = 76
	var next := Style.button(dock, "나의 선수 만들기" if page == 3 else "계속 보기", func(): _changed(_store.opening_step()),
		"OpeningNext", "Light")
	Style.button(dock, "오프닝 건너뛰기", func(): _changed(_store.opening_step(true)), "OpeningSkip", "Ghost", 60)
	_status = Style.label(dock, _store.status, 20, Style.ON_NAVY_MUTED)
	_status.visible = not _store.status.is_empty()
	if replay != null:
		replay.homer_shown.connect(func():
			score.text = "원정 4  :  6 홈   ·   끝내기 만루홈런"
			copy.text = "문시아의 한 번의 스윙으로 네 명이 홈을 밟았습니다.")
		if page == 1:
			next.disabled = true
			replay.homer_shown.connect(func(): next.disabled = false)


## EP.01: the player being created stands at the top and follows every choice; the form sits below.
func _creation() -> void:
	_modern_shell(Style.PAGE)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 0)
	_shell.add_child(column)
	var stage := Control.new()
	stage.name = "CreationPreview"
	stage.custom_minimum_size.y = 500
	stage.clip_contents = true
	column.add_child(stage)
	var base := ColorRect.new()
	base.color = Style.NAVY
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(base)
	Style.backdrop(stage, _background(_presentation().get("home_background", "outdoor")), Color(1, 1, 1, 0.42))
	Style.fade(stage, Color(Style.NAVY, 0.35), Color(Style.NAVY, 0.97), 0.1)
	var stand := Control.new()
	stand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stand.anchor_left = 0.44
	stand.anchor_right = 1.0
	stand.anchor_bottom = 1.0
	stand.offset_top = 92
	stand.offset_bottom = -22
	stage.add_child(stand)
	var figure := Style.figure(stand, "pitcher", "", Setup.colors("navy"), 0.97)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + edge, 26)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 30)
	stage.add_child(margin)
	var overlay := VBoxContainer.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(overlay)
	_top_bar(overlay, "EP.01 · 나의 이름")
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overlay.add_child(spacer)
	var plate := VBoxContainer.new()
	plate.custom_minimum_size.x = 330
	plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	plate.add_theme_constant_override("separation", 6)
	overlay.add_child(plate)
	Style.chip(plate, "D0 · 선수 등록", Style.ACCENT)
	var number_text := Style.label(plate, "#17", 28, Style.ON_NAVY_MUTED, true)
	var name_text := Style.label(plate, "이름 입력", 50, Color(Style.ON_NAVY, 0.45), true)
	var role_text := Style.label(plate, "", 21, Style.ON_NAVY_MUTED)
	var scroll := ScrollContainer.new()
	scroll.name = "CareerScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var inner := MarginContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for edge in ["left", "right", "top", "bottom"]:
		inner.add_theme_constant_override("margin_" + edge, 24)
	scroll.add_child(inner)
	_body = VBoxContainer.new()
	_body.name = "CareerContent"
	_body.add_theme_constant_override("separation", 20)
	inner.add_child(_body)
	var basics := _section("기본 정보")
	var line := _row(basics)
	var name_field := LineEdit.new()
	name_field.name = "AthleteName"
	name_field.placeholder_text = "한글 또는 영문 2~12자"
	name_field.max_length = 12
	Style.field(name_field)
	_field(line, "선수 이름", name_field).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var number := SpinBox.new()
	number.name = "AthleteNumber"
	number.max_value = 99
	number.value = 17
	Style.field(number)
	_field(line, "등번호", number).custom_minimum_size.x = 170
	var play := _section("포지션")
	var pair := _row(play)
	var position := _choice(pair, "포지션", Setup.POSITIONS, Setup.POSITIONS.keys(), "AthletePosition")
	var hands := _choice(pair, "투타", {"R": "우투 · 우타"}, ["R"], "AthleteHands")
	var appearance := _choice(_section("유니폼"), "유니폼 색상", Setup.APPEARANCES, Setup.APPEARANCES.keys(), "AthleteAppearance")
	var story := _section("선수 이야기")
	var talent := _choice(story, "성장 방향", Setup.TALENTS, Setup.talents(_selected(position)), "AthleteTalent")
	var background := _choice(story, "선수 배경", Setup.BACKGROUNDS, Setup.BACKGROUNDS.keys(), "AthleteBackground")
	var goal := _choice(story, "나의 목표", Setup.GOALS, Setup.GOALS.keys(), "AthleteGoal")
	Style.label(story, "이야기 설정은 능력치에 영향을 주지 않습니다.", 19, Style.MUTED)
	var describe := func():
		role_text.text = "%s  ·  %s" % [Setup.POSITIONS[_selected(position)], Setup.APPEARANCES[_selected(appearance)]]
	describe.call()
	name_field.text_changed.connect(func(text: String):
		var shown := text.strip_edges()
		name_text.text = shown if not shown.is_empty() else "이름 입력"
		name_text.add_theme_color_override("font_color", Style.ON_NAVY if not shown.is_empty() else Color(Style.ON_NAVY, 0.45)))
	number.value_changed.connect(func(value: float): number_text.text = "#%02d" % int(value))
	position.item_selected.connect(func(index: int):
		_options(talent, Setup.TALENTS, Setup.talents(_value(position, index)))
		describe.call())
	appearance.item_selected.connect(func(index: int):
		figure.set_kit(Setup.colors(_value(appearance, index)))
		describe.call())
	var dock := PanelContainer.new()
	var sheet := Style.flat(Style.CARD, 0, 24, 18)
	sheet.content_margin_bottom = 30
	dock.add_theme_stylebox_override("panel", sheet)
	column.add_child(dock)
	_dock = VBoxContainer.new()
	_dock.add_theme_constant_override("separation", 12)
	dock.add_child(_dock)
	_status = Style.label(_dock, _store.status, 20, Style.INK)
	_status.name = "CareerStatus"
	_status.add_theme_stylebox_override("normal", Style.flat(Style.HOLD, 14, 18, 10))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.visible = not _store.status.is_empty()
	_act("선수 등록 확정", func():
		number.apply()
		_changed(_store.register_athlete({"name": name_field.text, "number": int(number.value),
			"position": _selected(position), "throws": _selected(hands), "bats": _selected(hands),
			"appearance": _selected(appearance), "talent": _selected(talent), "background": _selected(background),
			"goal": _selected(goal)})), "RegisterAthlete")


func _field(parent: Control, caption: String, control: Control) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	parent.add_child(box)
	Style.label(box, caption, 19, Style.MUTED, true)
	box.add_child(control)
	return box


func _choice(parent: Control, caption: String, labels: Dictionary, keys: Array, id: String) -> OptionButton:
	var choice := OptionButton.new()
	choice.name = id
	choice.focus_mode = Control.FOCUS_NONE
	Style.field(choice)
	_options(choice, labels, keys)
	_field(parent, caption, choice).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return choice


func _options(choice: OptionButton, labels: Dictionary, keys: Array) -> void:
	choice.clear()
	for key in keys:
		choice.add_item(labels[key])
		choice.set_item_metadata(choice.item_count - 1, key)
	choice.select(0)


func _value(choice: OptionButton, index: int) -> String:
	return str(choice.get_item_metadata(index))


func _selected(choice: OptionButton) -> String:
	return _value(choice, choice.selected)


# --- Player profile -----------------------------------------------------------------------------------------------

## Profile detail: identity and the character at the top, then abilities with their change, schedule, records, the
## story so far and (as a pro) the contract.
func _profile_view(profile: Dictionary) -> void:
	_modern_shell(Style.PAGE)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 0)
	_shell.add_child(column)
	var pro: bool = profile["stage"] == "pro_home" and not profile.get("season", {}).is_empty()
	var area := _scroll_area(column, 110)
	_hero(area, profile, pro, true)
	var athlete: Dictionary = profile["athlete"]
	var skills: Dictionary = profile["pro"]["skills"] if pro else profile["skills"]
	var opening := {}
	for key in skills:
		opening[key] = int(profile["season"]["opening_skills"][key]) if pro else int(Setup.review_config()["starter_skill"])
	var ability := _section("능력", "시즌 %d 개막 대비" % profile["season"]["number"] if pro else "등록 시 대비", true)
	for key in Setup.skill_keys(athlete["position"]):
		var row := Style.meter(ability, Setup.SKILLS[key], skills[key], Style.INK, Style.TILE, Style.ACCENT)
		var delta := int(skills[key]) - int(opening[key])
		var note := Style.label(row, "%+d" % delta if delta != 0 else "—", 20, Style.GOOD if delta > 0 else Style.MUTED, true)
		note.custom_minimum_size.x = 50
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var state := _section("상태")
	if pro:
		var pro_state: Dictionary = profile["pro"]
		Style.stats(state, [["컨디션", pro_state["condition"]], ["훈련 XP", pro_state["training_xp"]],
			["시즌", profile["season"]["number"]], ["D", pro_state["day"]]])
	else:
		Style.stats(state, [["컨디션", profile["condition"]], ["훈련 XP", profile["xp"]],
			["경기 XP", profile["progress"]["match_xp"]], ["D", profile["tournament"]["day"]]])
	if pro:
		_fixtures_section(profile)
	else:
		_schedule_section(profile)
	var info := _section("선수 정보")
	_pair(info, "포지션", Setup.POSITIONS[athlete["position"]])
	_pair(info, "투타", "우투 · 우타")
	_pair(info, "유니폼", Setup.APPEARANCES[athlete["appearance"]])
	_pair(info, "성장 방향", Setup.TALENTS.get(athlete["talent"], athlete["talent"]))
	_pair(info, "선수 배경", Setup.BACKGROUNDS.get(athlete["background"], athlete["background"]))
	_pair(info, "나의 목표", Setup.GOALS.get(athlete["goal"], athlete["goal"]))
	var progress: Dictionary = profile["progress"]
	var record := _section("아마추어 기록", "%d경기" % progress["games"])
	var totals: Dictionary = progress["totals"].duplicate()
	totals["average_hits"] = progress["covered_hits"]
	Style.stats(record, _stat_items(athlete["position"], totals, progress["covered_games"] > 0))
	if pro:
		for kind in Pro.KINDS:
			var book: Dictionary = profile["pro"]["book"][kind]
			var line := _section(_competition_name(kind), "%d출전" % book["appearances"])
			Style.stats(line, _stat_items(athlete["position"], book["totals"], true))
		var signed: Dictionary = profile["season"]["contract"]
		var terms := _section("계약", "시즌 %d~%d" % [signed["from"], signed["through"]], true)
		_pair(terms, "소속", profile["draft"]["contract"]["club_name"])
		_pair(terms, "연봉", "%d점" % signed["annual"])
		_pair(terms, "계약금", "%d점" % profile["draft"]["contract"]["bonus"])
		Style.label(terms, _hold_text("contract"), 18, Style.MUTED)
	_story_log(profile)
	_toast()


func _close_profile() -> void:
	_panel = ""
	_render()


## The answers the player gave in the story so far.
func _story_log(profile: Dictionary) -> void:
	var choices: Dictionary = profile.get("tournament", {}).get("choices", {})
	var rows := []
	var scenes: Dictionary = Tournament.settings()["scenes"]
	for scene in Tournament.SCENES:
		if choices.has(scene):
			rows.append([scenes[scene]["episode"], scenes[scene]["choices"][choices[scene]][0]])
	var pro: Dictionary = profile.get("pro", {})
	if not pro.is_empty():
		if not pro["plan"].is_empty():
			rows.append(["EP.09 · 훈련 계획", _pro_text("plan_" + pro["plan"])])
		if not pro["teamwork"].is_empty():
			rows.append(["EP.10 · 강태웅", _pro_text("choose_" + str(pro["teamwork"]["choice"]))])
	var year: Dictionary = profile.get("season", {})
	if not year.is_empty() and not year["rival_choice"].is_empty():
		rows.append(["EP.12 · 동기들", _season_text("rival_goal_" + year["rival_choice"])])
	if rows.is_empty():
		return
	var panel := _section("나의 선택")
	for row in rows:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		panel.add_child(box)
		Style.label(box, row[0], 18, Style.MUTED, true)
		Style.label(box, row[1], 22, Style.INK)


## Amateur tournament days D0-D7 as a strip.
func _schedule_section(profile: Dictionary) -> void:
	var day := int(profile["tournament"]["day"])
	var stage: String = profile["stage"]
	var settled: bool = stage in ["training_result", "complete", "draft_wait"]
	var items := []
	for number in AMATEUR_DAYS:
		var state := "next"
		if number < day or (number == day and settled):
			state = "done"
		elif number == day:
			state = "now"
		items.append(["D%d" % number, AMATEUR_DAYS[number], state])
	Style.timeline(_section("대회 일정", "D%d" % day), items)


## The club's next league fixtures.
func _fixtures_section(profile: Dictionary, count := 4) -> void:
	var year: Dictionary = profile["season"]
	var club: String = profile["draft"]["contract"]["club_id"]
	var ledger: Dictionary = year["ledger"]
	var games := 0
	for fixture in ledger["schedule"]:
		games += int(club in [fixture["home"], fixture["away"]])
	var panel := _section("구단 일정", "시즌 %d · %d경기" % [year["number"], games])
	var shown := 0
	var order := 0
	for index in ledger["schedule"].size():
		var fixture: Dictionary = ledger["schedule"][index]
		if not club in [fixture["home"], fixture["away"]]:
			continue
		order += 1
		if index < ledger["results"].size():
			continue
		var away: bool = fixture["away"] == club
		var opponent: String = fixture["home"] if away else fixture["away"]
		_pair(panel, "%d번째 경기" % order, "vs %s · %s" % [Pro.LEAGUE_CLUBS.get(opponent, opponent),
			"원정" if away else "홈"], shown == 0)
		shown += 1
		if shown == count:
			break
	if shown == 0:
		Style.label(panel, "남은 정규 일정 없음", 20, Style.MUTED)


# --- Amateur results ----------------------------------------------------------------------------------------------

func _training_result(profile: Dictionary) -> void:
	var day := int(profile["tournament"]["day"])
	var receipt: Dictionary = profile["training"]
	var action: String = receipt["action"]
	_page("D%d · 훈련 결과" % day, _action_name(action), "오늘의 준비를 마쳤습니다.", profile)
	var panel := _section("오늘의 변화", "", true)
	var items := [["획득 XP", "+%d" % receipt["xp"]], ["컨디션", "%+d" % (int(receipt["condition_after"]) -
		int(receipt["condition_before"]))]]
	if receipt["skill_delta"] > 0 and Setup.SKILLS.has(action):
		items.append([Setup.SKILLS[action], "+%d" % receipt["skill_delta"]])
	Style.stats(panel, items)
	var condition := Style.meter(panel, "컨디션", receipt["condition_after"], Style.INK, Style.TILE, Style.GOOD)
	condition.get_child(2).hide()
	Style.change(condition, receipt["condition_before"], receipt["condition_after"])
	if receipt["skill_delta"] > 0 and Setup.SKILLS.has(action):
		var skill := Style.meter(panel, Setup.SKILLS[action], profile["skills"][action], Style.INK, Style.TILE, Style.ACCENT)
		skill.get_child(2).hide()
		Style.change(skill, int(profile["skills"][action]) - int(receipt["skill_delta"]), profile["skills"][action])
	_schedule_section(profile)
	var label := "D5 준비로 이동" if day == 4 else "D%d 경기 준비" % Tournament.TRAINING_NEXT[day]
	var row := _act_row()
	_act("성장 결과", open_training_report, "TrainingReport", "Secondary", row)
	_act(label, func(): _changed(_store.prepare_match()), "PrepareMatch", "Primary", row)


func _completed(profile: Dictionary) -> void:
	var progress: Dictionary = profile["progress"]
	var schedule: Dictionary = profile["tournament"]
	var day := int(schedule["day"])
	var result: Dictionary = profile["result"]
	var position: String = profile["athlete"]["position"]
	var episode: String = {1: "EP.03 · 첫 평가", 3: "EP.04 · 서로의 기록", 6: "EP.06 · 마지막 기회"}[day]
	_page(episode, "%s  %d : %d" % [RESULT_NAMES[result["result"]], result["runs_for"], result["runs_against"]],
		"D%d · %d번째 아마추어 경기 · 홈 %d : %d 원정" % [day, Tournament.MATCH_DAYS.find(day) + 1, result["runs_for"],
		result["runs_against"]], profile)
	var mine := _section("내 경기 기록")
	Style.stats(mine, _stat_items(position, result["record"], not result["legacy"]))
	var growth := _section("성장", "", true)
	var receipt: Dictionary = profile["training"]
	if result.has("award"):
		var award: Dictionary = result["award"]
		var items := [["경기 XP", "+%d" % award["xp"]]]
		if award["skill_delta"] > 0:
			items.append([Setup.SKILLS[award["skill"]], "+%d" % award["skill_delta"]])
		items.append(["누적 경기 XP", progress["match_xp"]])
		Style.stats(growth, items)
	var training := "최근 준비 · %s · XP +%d · 컨디션 %d → %d" % [_action_name(receipt["action"]), receipt["xp"],
		receipt["condition_before"], receipt["condition_after"]]
	if receipt["skill_delta"] > 0:
		training += " · 능력 +%d" % receipt["skill_delta"]
	Style.label(growth, training, 19, Style.MUTED)
	if day == 6:
		_evaluation(profile)
		if _store.pending_dialogue() == "closing":
			_act("EP.06 · 감독과 마지막 대화", _open_scene.bind("closing"), "OpenClosing")
		else:
			_scene_response("closing", profile)
			_act("드래프트 대기 화면", func(): _changed(_store.enter_draft_wait()), "EnterDraftWait")
	else:
		_postgame_dialogue(profile, day)
		_act("다음 훈련 또는 휴식", func(): _changed(_store.next_training()), "NextCareerTraining")
	var total := _section("대회 누적 기록", "%d경기" % progress["games"])
	var totals: Dictionary = progress["totals"].duplicate()
	totals["average_hits"] = progress["covered_hits"]
	Style.stats(total, _stat_items(position, totals, progress["covered_games"] > 0))
	if progress["covered_games"] < int(progress["games"]):
		var fields := "피안타·피홈런" if position == "SP" else "타율·타수·볼넷"
		Style.label(total, "%s 상세 기록이 아직 없습니다." % fields if progress["covered_games"] == 0 else
			"%s은 상세 기록이 있는 %d경기 기준입니다." % [fields, progress["covered_games"]], 19, Style.MUTED)
	_schedule_section(profile)


func _scene_response(scene: String, profile: Dictionary) -> void:
	var choices: Dictionary = profile["tournament"]["choices"]
	if not choices.has(scene):
		return
	var spec: Dictionary = Tournament.settings()["scenes"][scene]
	_quote(_section("대화"), spec["speaker"], spec["choices"][choices[scene]][1])


func _postgame_dialogue(profile: Dictionary, day: int) -> void:
	var panel := _section("경기 후")
	for entry in _postgame_beats(profile, day):
		_quote(panel, entry["speaker"], entry["line"])
	if day == 3:
		Style.label(panel, "라이벌 성적 비교 대기", 19, Style.MUTED)


func _postgame_beats(profile: Dictionary, day: int) -> Array:
	var schedule: Dictionary = profile["tournament"]
	var result: Dictionary = schedule["matches"][str(day)]
	var tag: String = Tournament.assess({"game": result}, profile["athlete"]["position"] == "SP", false)["tag"]
	var review: Dictionary = Tournament.settings()["match_dialogue"]
	var beats := []
	if day == 1 and schedule["choices"].has("joker") and not result.get("imported", false):
		beats.append({"speaker": "카일 베넷 · 대회 공용 평가표", "line": review["first_review"][tag],
			"look": _scene_look("joker")})
	else:
		beats.append({"speaker": "감독 · 경기 기록 검토", "line": review["coach_review"][tag]})
	beats.append({"speaker": "감독", "line": review["team_review"][result["result"]]})
	if day == 3:
		beats.append({"speaker": "차도현", "line": review["phantom_neutral"], "look": _scene_look("phantom")})
	return beats


func _evaluation(profile: Dictionary) -> void:
	var schedule: Dictionary = profile["tournament"]
	var report: Dictionary = schedule["evaluation"]
	var lines := {"strong": "강점 확인", "competitive": "경쟁력 확인", "uncertain": "추가 검토",
		"insufficient": "표본 부족", "no_appearance": "출전 기록 없음"}
	var panel := _section("최종 평가", "", true)
	var tag := Style.chip(panel, lines[report["tag"]], Style.NAVY)
	tag.get_child(0).add_theme_font_size_override("font_size", 25)
	Style.label(panel, Tournament.settings()["match_dialogue"]["evaluation"][report["tag"]], 23, Style.INK)
	var pitching: bool = profile["athlete"]["position"] == "SP"
	Style.stats(panel, [["경기 기록", report["recorded_games"]], ["상대 타자" if pitching else "평가 타수",
		report["denominator"]], ["탈삼진" if pitching else "안타", report["success"]]])
	Style.label(panel, "예상 지명 순위는 산정하지 않습니다.", 19, Style.MUTED)
	var matches: Dictionary = schedule["matches"]
	var aggregate := Growth.new_progress()
	var games := _section("대회 경기")
	for day in Tournament.MATCH_DAYS:
		var game: Dictionary = matches[str(day)]
		_pair(games, "이전 경기 인계" if game.get("imported", false) else "D%d" % day, "%s · 홈 %d : %d 원정" % [
			RESULT_NAMES.get(game.get("result", ""), "기록"), game["runs_for"], game["runs_against"]])
		Growth.append_record(aggregate, game["record"], game["legacy"])
	Style.label(games, "대회 합산 개인 기록", 19, Style.MUTED, true)
	var totals: Dictionary = aggregate["totals"]
	totals["average_hits"] = aggregate["covered_hits"]
	Style.stats(games, _stat_items(profile["athlete"]["position"], totals, aggregate["covered_games"] > 0))
	if aggregate["covered_games"] < aggregate["games"]:
		Style.label(games, "일부 상세 지표는 %d경기 기록 기준입니다." % aggregate["covered_games"], 19, Style.MUTED)


# --- Draft and contract -------------------------------------------------------------------------------------------

func _draft_wait(profile: Dictionary) -> void:
	_page("D7 · 드래프트 대기", "지명 결과 발표", "아마추어 마지막 평가를 저장했습니다. 아직 지명 결과는 없습니다.", profile)
	_act("지명 결과 확인", func(): _changed(_store.resolve_draft()), "ResolveCareerDraft")
	_evaluation(profile)
	_schedule_section(profile)
	_story_log(profile)


func _draft_offer(profile: Dictionary) -> void:
	var draft: Dictionary = profile["draft"]
	var proposal: Dictionary = draft["offers"][str(int(draft["attempt"]))]
	var initial: bool = proposal["source"] == "draft"
	_page("EP.07 · " + ("운명의 드래프트" if initial else "입단 테스트 결과"), "지명 확정" if initial else "계약 제안",
		"%s에서 계약을 제안했습니다." % proposal["club_name"], profile)
	_say(Style.card(_body), _draft_text("selected" if initial else "tryout_offer"))
	_club_card(_body, proposal, profile)
	_terms_card(_body, proposal, "제안 조건")
	var window := _section("응답 기한", "D%d까지" % proposal["expires_day"])
	var span := maxi(1, int(proposal["expires_day"]) - int(proposal["issued_day"]))
	var left := int(proposal["expires_day"]) - int(draft["day"])
	Style.meter(window, "남은 기간", left, Style.INK, Style.TILE, Style.ACCENT, span).get_child(2).text = "%d일" % left
	Style.label(window, "현재 D%d · 기한이 지나면 제안이 만료됩니다." % draft["day"], 19, Style.MUTED)
	if initial:
		_assessment(_body, draft["assessment"], profile["athlete"]["position"])
	else:
		_tryout_record(profile)
	var id: String = proposal["id"]
	_act("계약 수락", _confirm_offer.bind(id, true), "AcceptCareerOffer")
	var row := _act_row()
	_act("하루 더 검토", func(): _changed(_store.wait_on_offer(id)), "WaitCareerOffer", "Secondary", row)
	_act("계약 거절", _confirm_offer.bind(id, false), "RejectCareerOffer", "Secondary", row)


func _draft_retry(profile: Dictionary) -> void:
	var draft: Dictionary = profile["draft"]
	var attempt := int(draft["attempt"])
	var offer: Dictionary = draft["offers"].get(str(attempt), {})
	var reason: String = offer.get("status", "undrafted" if attempt == 0 else "tryout_failed")
	var labels := {"undrafted": "미지명", "rejected": "제안 거절", "expired": "제안 만료", "tryout_failed": "입단 테스트 불합격"}
	_page("EP.07 · 다른 길", labels[reason], "입단 테스트로 다시 도전할 수 있습니다.", profile)
	_say(Style.card(_body), _draft_text(reason))
	var club := Draft.choose_club(draft["rules"], profile["athlete"]["position"], int(draft["seed"]), attempt + 1)
	var next_day := int(draft["day"]) + int(draft["rules"]["tryout_wait_days"])
	var next := _section("다음 실전 평가", "D%d" % next_day)
	_club_row(next, club, draft["rules"]["clubs"][club]["name"])
	Style.label(next, "입단 테스트 경기의 개인 기록으로 새 제안 여부를 평가합니다.", 19, Style.MUTED)
	if attempt > 0:
		_tryout_record(profile)
	else:
		_assessment(_body, draft["assessment"], profile["athlete"]["position"])
	_act("입단 테스트 일정 잡기", func(): _changed(_store.start_tryout()), "ScheduleCareerTryout")


func _tryout_ready(profile: Dictionary) -> void:
	var draft: Dictionary = profile["draft"]
	var trial: Dictionary = draft["attempts"][str(int(draft["attempt"]))]
	var club_name: String = draft["rules"]["clubs"][trial["club_id"]]["name"]
	_page("입단 테스트 · D%d" % trial["day"], "실전 평가", club_name, profile)
	_club_card(_body, {"club_id": trial["club_id"], "club_name": club_name}, profile)
	var field := Style.card(_body)
	var picture := TextureRect.new()
	picture.texture = STADIUM
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.custom_minimum_size.y = 230
	field.add_child(picture)
	Style.label(field, "이번 경기에서 남긴 개인 기록으로 계약 제안 여부를 평가합니다.", 22, Style.INK)
	var row := _act_row()
	if profile["athlete"]["position"] != "SP":
		_act("내 타석 직접 타격", _launch_match.bind(true), "LaunchCareerDirect", "Primary", row)
	_act("전체 자동 진행", _launch_match, "LaunchCareerMatch",
		"Secondary" if profile["athlete"]["position"] != "SP" else "Primary", row)


func _tryout_record(profile: Dictionary) -> void:
	var draft: Dictionary = profile["draft"]
	var trial: Dictionary = draft["attempts"][str(int(draft["attempt"]))]
	var receipt: Dictionary = trial["receipt"]
	var panel := _section("입단 테스트 기록", "홈 %d : %d 원정" % [receipt["runs_for"], receipt["runs_against"]])
	Style.stats(panel, _stat_items(profile["athlete"]["position"], receipt["record"], true))


func _assessment(parent: Control, report: Dictionary, position: String) -> void:
	var panel := _section("아마추어 대회 평가")
	Style.stats(panel, [["상대 타자" if position == "SP" else "평가 타수", report["denominator"]],
		["탈삼진" if position == "SP" else "안타", report["success"]]])


## Navy club card: crest, name and the positions the club is looking for (the player's own highlighted).
func _club_card(parent: Control, agreement: Dictionary, profile: Dictionary) -> void:
	var panel := Style.card(parent, Style.NAVY, 16)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	panel.add_child(row)
	var emblem := LeagueArt.Emblem.new(agreement["club_id"], agreement["club_name"])
	emblem.custom_minimum_size = Vector2(108, 108)
	row.add_child(emblem)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override("separation", 4)
	row.add_child(text)
	Style.label(text, "프로 구단", 19, Style.ON_NAVY_MUTED)
	Style.label(text, agreement["club_name"], 34, Style.ON_NAVY, true)
	var clubs: Dictionary = profile["draft"]["rules"]["clubs"]
	var needs: Array = clubs.get(agreement["club_id"], {}).get("needs", [])
	if needs.is_empty():
		return
	Style.label(panel, "보강 포지션", 18, Style.ON_NAVY_MUTED, true)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	panel.add_child(chips)
	var own: String = profile["athlete"]["position"]
	for position in needs:
		Style.chip(chips, Setup.POSITIONS.get(position, position), Style.ACCENT if position == own else Color(1, 1, 1, 0.14))


func _club_row(parent: Control, club_id: String, club_name: String) -> void:
	var row := _row(parent)
	var emblem := LeagueArt.Emblem.new(club_id, club_name)
	emblem.custom_minimum_size = Vector2(64, 64)
	row.add_child(emblem)
	var title := Style.label(row, club_name, 26, Style.INK, true)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL


## Contract terms as three tiles (length, salary, bonus) tagged as review values.
func _terms_card(parent: Control, agreement: Dictionary, title: String, aside := "") -> void:
	var panel := _section(title, aside, true)
	var tiles := _row(panel)
	var years := int(agreement["years"])
	for item in [["계약 기간", "%d년" % years], ["연봉", "%d점" % int(agreement["annual"])],
			["계약금", "%d점" % int(agreement["bonus"])]]:
		var tile := Style.card(tiles, Style.TILE, 6)
		tile.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Style.label(tile, item[0], 18, Style.MUTED, true)
		Style.label(tile, item[1], 34, Style.INK, true).autowrap_mode = TextServer.AUTOWRAP_OFF
		if item[0] == "계약 기간":
			var bars := HBoxContainer.new()
			bars.add_theme_constant_override("separation", 5)
			tile.add_child(bars)
			for index in maxi(years, 1):
				var bar := Style.Bar.new()
				bar.ratio = 1.0
				bar.fill = Style.ACCENT
				bar.track = Style.ACCENT
				bar.custom_minimum_size = Vector2(0, 8)
				bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				bars.add_child(bar)
	Style.label(panel, _hold_text("contract"), 18, Style.MUTED)


## Asks before an offer is accepted or turned down: a plain white sheet over a dimmed screen.
func _confirm_offer(offer_id: String, accept: bool) -> void:
	var dim := ColorRect.new()
	dim.color = Color(Style.NAVY, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shell.add_child(dim)
	var popup := ConfirmationDialog.new()
	popup.title = "계약 수락" if accept else "계약 거절"
	popup.borderless = true
	popup.transparent_bg = true
	popup.dialog_text = "%s\n\n%s" % [popup.title, "이 조건으로 계약을 확정할까요?" if accept else
		"거절하면 이 제안은 종료됩니다. 입단 테스트에서 다시 도전할 수 있습니다."]
	popup.ok_button_text = "수락" if accept else "거절"
	popup.cancel_button_text = "취소"
	popup.dialog_autowrap = true
	popup.add_theme_stylebox_override("panel", Style.flat(Style.CARD, 24, 32, 30))
	popup.add_theme_constant_override("buttons_separation", 14)
	popup.get_label().add_theme_color_override("font_color", Style.INK)
	popup.get_label().add_theme_font_size_override("font_size", 24)
	popup.get_label().horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for pair in [[popup.get_ok_button(), "Primary"], [popup.get_cancel_button(), "Secondary"]]:
		var button: Button = pair[0]
		Style.paint(button, pair[1])
		button.focus_mode = Control.FOCUS_ALL
		for state in ["normal", "hover", "pressed"]:
			var box: StyleBoxFlat = button.get_theme_stylebox(state)
			box.content_margin_left = 78
			box.content_margin_right = 78
			box.content_margin_top = 20
			box.content_margin_bottom = 20
	_shell.add_child(popup)
	popup.tree_exiting.connect(dim.queue_free)
	popup.confirmed.connect(func():
		popup.queue_free()
		_changed(_store.answer_offer(offer_id, accept)))
	popup.canceled.connect(popup.queue_free)
	popup.popup_centered(Vector2i(600, 300))


func _pro_entry(profile: Dictionary) -> void:
	var draft: Dictionary = profile["draft"]
	var agreement: Dictionary = draft["contract"]
	if profile["stage"] == "contract_signed":
		_page("EP.07 · 첫 번째 계약", "계약 완료", agreement["club_name"], profile)
		_say(Style.card(_body), _draft_text("signed"))
		_club_card(_body, agreement, profile)
		_terms_card(_body, agreement, "계약서", "D%d 서명" % agreement["signed_day"])
		_act("첫 번째 유니폼", func(): _changed(_store.begin_pro_welcome()), "BeginCareerWelcome")
		return
	var page := int(draft["welcome_page"])
	var text := _draft_text(["welcome", "uniform", "coach"][page])
	var cut := text.find(" · ")
	var speaker := text.left(cut) if cut > 0 else "구단 담당자"
	var look := _scene_look("pro_coach" if page == 2 else "club_staff")
	var narration := "%s · %d년 계약" % [agreement["club_name"], agreement["years"]]
	if page == 1:
		look = {"background": look.get("background", "wide"), "colors": Setup.colors(profile["athlete"]["appearance"])}
		narration = "등번호 %02d · %s · %s" % [draft["membership"]["jersey"], profile["athlete"]["name"],
			Setup.APPEARANCES[profile["athlete"]["appearance"]]]
	var next := ["유니폼 확인", "감독 만나기", "입단 확인"][page] as String
	var advance := func():
		var current := _store.state()
		if current["stage"] == "pro_welcome" and current["draft"]["welcome_page"] == page:
			_changed(_store.advance_pro_welcome())
	_story_frame("EP.08 · 첫 번째 유니폼", agreement["club_name"], speaker, [text], look, narration,
		{"goal": next, "tone": Color("#116e62"), "action": advance, "intro": page == 0})
	Style.button(_body, next, advance, "AdvanceCareerWelcome", "Primary", 66)


# --- Pro pages: EP.11 debut, EP.12 rivals and the season report ------------------------------------------------------

func _pro_home(profile: Dictionary) -> void:
	if profile.get("pro", {}).is_empty():
		_page("프로 커리어", "설정 확인", "프로 커리어 검수 설정을 확인해 주세요.", profile)
	elif profile["season"].is_empty():
		_page("프로 커리어", "설정 확인", "시즌 검수 설정을 확인해 주세요.", profile)
	elif _pro_story == "rivals":
		_rival_report(profile)
	elif not _pro_story.is_empty():
		_pro_story_page(profile)
	else:
		_season_report(profile)


func _show_season(number: int) -> void:
	_view_season = number
	_render()


func _season_report(profile: Dictionary) -> void:
	var year: Dictionary = profile["season"]
	var number := _view_season if _view_season > 0 else int(year["number"])
	var saved: Dictionary = year["archive"][number - 1]
	var first: Dictionary = saved["book"]["first_team"]
	var position: String = profile["athlete"]["position"]
	_page("EP.13 · 나의 가치" if number == 1 else "시즌 결산", "시즌 %d 결산" % number,
		"1군 %d출전 · 구단 평가 %d출전" % [first["appearances"], saved["book"]["evaluation"]["appearances"]], profile)
	if number == 1:
		_say(Style.card(_body), _season_text("season_unplayed" if first["appearances"] == 0 else "season_first"))
	if number == year["number"]:
		_renewal_panel(profile, year)
	else:
		_act("현재 일정", _show_season.bind(0), "SeasonCurrent")
		var trials: Dictionary = saved.get("renewal_trials", {})
		if not trials.is_empty():
			Style.label(Style.card(_body), "오프시즌 재평가 %d경기 · 공식 성적과 별도 보관" % trials.size(), 20, Style.MUTED)
		var row := _act_row()
		if number > 1:
			_act("시즌 %d 기록" % (number - 1), _show_season.bind(number - 1), "SeasonPrevious", "Secondary", row)
		if number + 1 <= year["archive"].size():
			_act("시즌 %d 기록" % (number + 1), _show_season.bind(number + 1), "SeasonNextRecord", "Secondary", row)
	for kind in Pro.KINDS:
		var line: Dictionary = saved["book"][kind]
		var panel := _section(_competition_name(kind), "%d출전" % line["appearances"])
		Style.stats(panel, _stat_items(position, line["totals"], true))
	var growth := _section("시즌 능력 변화", "개막 → 종료", true)
	for key in saved["opening_skills"]:
		var row := Style.meter(growth, Setup.SKILLS[key], saved["closing_skills"][key], Style.INK, Style.TILE, Style.ACCENT)
		row.get_child(2).hide()
		Style.change(row, saved["opening_skills"][key], saved["closing_skills"][key])
	_standings(saved, profile)
	var awards := _section("시즌 시상", "적격 신인 %d명" % saved["awards"]["rookies"].size())
	var titles := {"rookie": "신인상", "hitter": "타자상", "pitcher": "투수상"}
	for key in titles:
		var winner := _award_name(saved, key, profile)
		_pair(awards, titles[key], winner, winner == profile["athlete"]["name"])
	for rival in saved["rivals"]:
		_rival_card(rival)
	var career := _section("1군 통산", "%d출전" % profile["pro"]["book"]["first_team"]["appearances"])
	Style.stats(career, _stat_items(position, profile["pro"]["book"]["first_team"]["totals"], true))


func _standings(saved: Dictionary, profile: Dictionary) -> void:
	var panel := _section("최종 구단 순위")
	var own: String = profile["season"]["contract"]["club"]
	for row in saved["standings"]:
		var mine: bool = row.get("club_id", row.get("id", "")) == own or row["name"] == profile["draft"]["contract"]["club_name"]
		var line := PanelContainer.new()
		line.add_theme_stylebox_override("panel", Style.flat(Color("#e6eefb") if mine else Style.TILE, 12, 16, 10))
		panel.add_child(line)
		var cells := HBoxContainer.new()
		cells.add_theme_constant_override("separation", 12)
		line.add_child(cells)
		var rank := Style.label(cells, str(row["rank"]), 24, Style.ACCENT if mine else Style.INK, true)
		rank.custom_minimum_size.x = 30
		var club := Style.label(cells, row["name"], 21, Style.INK, mine)
		club.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Style.label(cells, "%d승 %d패 %d무" % [row["wins"], row["losses"], row["draws"]], 20, Style.INK, true) \
			.autowrap_mode = TextServer.AUTOWRAP_OFF
		Style.label(cells, "%d / %d" % [row["runs_for"], row["runs_against"]], 18, Style.MUTED) \
			.autowrap_mode = TextServer.AUTOWRAP_OFF
	Style.label(panel, "득점 / 실점", 17, Style.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


## Contract state, renewal offer and the next-season choices on the current season report.
func _renewal_panel(profile: Dictionary, year: Dictionary) -> void:
	var contract: Dictionary = year["contract"]
	var offer: Dictionary = year["offer"]
	var panel := _section("계약", "시즌 %d~%d" % [contract["from"], contract["through"]], true)
	if contract["through"] > year["number"]:
		Style.stats(panel, [["현재 연봉", "%d점" % contract["annual"]], ["남은 계약", "%d시즌" %
			(int(contract["through"]) - int(year["number"]))]])
		_say(panel, _season_text("contract_fixed"))
	elif offer["status"] == "open":
		_say(panel, _season_text("contract_offer"))
		Style.stats(panel, [["현재 연봉", "%d점" % contract["annual"]], ["제안 연봉", "%d점" % offer["annual"]],
			["기간", "시즌 %d~%d" % [offer["from"], offer["through"]]]])
		var delta := Style.change(panel, contract["annual"], offer["annual"])
		delta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var row := _row(panel)
		Style.button(row, "재계약 수락", func(): _changed(_store.answer_renewal(offer["id"], true)), "AcceptRenewal") \
			.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Style.button(row, "제안 거절", func(): _changed(_store.answer_renewal(offer["id"], false)), "DeclineRenewal",
			"Secondary").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	elif offer["status"] == "accepted":
		_say(panel, _season_text("contract_accepted"))
		Style.stats(panel, [["현재 연봉", "%d점" % contract["annual"]], ["다음 시즌 연봉", "%d점" % offer["annual"]]])
	else:
		_say(panel, _season_text("contract_declined"))
		var retry: Dictionary = year["retry"]
		if retry.get("ready", false):
			Style.label(panel, "오프시즌 실전 재평가 · %d차" % retry["attempt"], 21, Style.INK, true)
			Style.button(panel, "재계약 입단 테스트 시작", _launch_match, "LaunchRenewalTrial")
		else:
			if not retry.get("results", {}).is_empty():
				Style.label(panel, "직전 테스트에서 재평가 기준을 충족하지 못했습니다.", 20, Style.MUTED)
			Style.button(panel, "새 입단 테스트 일정", func(): _changed(_store.schedule_renewal_trial()),
				"ScheduleRenewalTrial", "Secondary")
	Style.label(panel, _hold_text("contract"), 18, Style.MUTED)
	if contract["through"] > year["number"] or offer.get("status") == "accepted":
		_act("다음 시즌 준비", func():
			_view_season = 0
			_changed(_store.next_pro_season(int(year["number"]))), "NextProSeason")
	var stories := []
	if not profile["pro"]["debut"].is_empty() and not profile["pro"]["debut"]["seen"]:
		stories.append(["EP.11 · 첫 공식 기록", "확인하기", _open_pro_story.bind("debut"), "ProDebut"])
	if year["number"] == 1:
		stories.append(["EP.12 · 동기 기록", "비교하기", _open_pro_story.bind("rivals"), "SeasonRivals"])
	if not stories.is_empty():
		var tiles := _row(_section("스토리"))
		for item in stories:
			Style.tile(tiles, item[0], item[1], item[2], item[3], Style.TILE, 100)
	var goals := {"debut": "1군 출전 도전", "starter": "주전 자리 도전", "record": "개인 기록 개선"}
	var target := _section("다음 시즌 목표")
	if year["goal"].is_empty():
		var tiles := _row(target)
		for goal in Season.GOALS:
			Style.tile(tiles, goals[goal], "", func(): _changed(_store.season_goal(goal)), "SeasonGoal_" + goal, Style.TILE, 96)
	else:
		Style.chip(target, goals[year["goal"]], Style.NAVY)


func _rival_report(profile: Dictionary) -> void:
	var year: Dictionary = profile["season"]
	var ledger := Season.Ledger.new()
	ledger.restore(year["ledger"])
	var rivals := Season.rival_rows(ledger.player_records(), year["rules"])
	var personal: Dictionary = Season.year_book(profile["pro"]["book"], year["opening_book"])["first_team"]
	_page("EP.12 · 동기들의 전쟁", "동기 공식 기록", "시즌 %d · 1군 공식 경기" % year["number"], profile)
	var talk := Style.card(_body)
	_say(talk, _season_text("rival_intro"))
	_say(talk, _season_text("rival_ready" if personal["appearances"] > 0 else "rival_unplayed"))
	var mine := _section(profile["athlete"]["name"], "%d출전" % personal["appearances"])
	if personal["appearances"] == 0:
		Style.label(mine, "1군 출전 기록 없음", 21, Style.MUTED)
	else:
		Style.stats(mine, _stat_items(profile["athlete"]["position"], personal["totals"], true))
	for rival in rivals:
		_rival_card(rival, Season.rival_comparison(personal["totals"], rival, profile["athlete"]["position"] == "SP",
			year["rules"]))
	var goal := _section("나의 목표")
	if year["rival_choice"].is_empty() and year["ledger"]["results"].is_empty():
		Style.label(goal, "첫 공식 경기 결과가 나오면 목표를 정할 수 있습니다.", 20, Style.MUTED)
	elif year["rival_choice"].is_empty():
		for choice in Season.RIVAL_CHOICES:
			Style.button(goal, _season_text("rival_goal_" + choice), func(): _changed(_store.season_choice(choice)),
				"RivalChoice_" + choice, "Secondary", 76)
	else:
		Style.chip(goal, _season_text("rival_goal_" + year["rival_choice"]), Style.NAVY)
	_act("시즌 화면으로", _open_pro_story.bind(""), "BackToSeason", "Secondary")


## A rival's card: their (temporary) portrait, team and official record, with the comparison line under it.
func _rival_card(rival: Dictionary, comparison := "") -> void:
	var panel := Style.card(_body)
	var head := _row(panel)
	var look := _scene_look(str(rival.get("id", "")).get_slice(":", 1))
	Style.portrait(head, "pitcher", look.get("skin", ""), _kit(look.get("kit", {})), Vector2(96, 96), 1.9, Style.TILE,
		look.get("expression", ""))
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(text)
	Style.label(text, rival["name"], 26, Style.INK, true)
	Style.label(text, Pro.LEAGUE_CLUBS[rival["club"]] + " · " + Setup.POSITIONS[rival["position"]], 20, Style.MUTED)
	if rival["record"].is_empty():
		Style.label(panel, "공식 출전 기록 없음", 21, Style.MUTED)
	else:
		Style.stats(panel, _stat_items(rival["position"], rival["record"], true))
	if not comparison.is_empty():
		Style.label(panel, _season_text(comparison), 20, Style.ACCENT, true)


func _award_name(saved: Dictionary, kind: String, profile: Dictionary) -> String:
	var match_key: String = saved["awards"][kind]
	for candidate in saved["awards"]["ranked"]:
		if candidate["key"] != match_key:
			continue
		if candidate["player_id"] == profile["athlete"]["id"]:
			return profile["athlete"]["name"]
		for rival in saved["rivals"]:
			if candidate["player_id"] == rival["id"]:
				return rival["name"]
		var catalog := CareerCatalog.new()
		if catalog.load_files():
			return catalog.find_player(candidate["player_id"]).get("name", candidate["player_id"])
	return "적격자 없음"


func _season_text(key: String) -> String:
	return Season.settings().get("dialogue", {}).get(key, "")


## PB-UI-009: the session result opens as a growth result screen instead of a one-line notice.
func _pro_train(action: String, day: int) -> void:
	if not _store.pro_train(action, day):
		_message(_store.status)
		return
	_render()
	open_training_report()


func _open_pro_story(event: String) -> void:
	_pro_story = event
	_render()


func _pro_story_page(profile: Dictionary) -> void:
	var pro: Dictionary = profile["pro"]
	var position: String = profile["athlete"]["position"]
	var game: Dictionary = pro["debut"]["game"]
	var box: Dictionary = game["record"]
	_page("EP.11 · 첫 공식 기록", "나의 첫 등판" if position == "SP" else "나의 첫 타석",
		"D%d · 1군 공식 경기 · 홈 %d : %d 원정" % [game["day"], game["runs_for"], game["runs_against"]], profile)
	Style.label(Style.card(_body), "“%s”" % _debut_line(profile), 25, Style.INK)
	var record := _section("데뷔전 기록")
	Style.stats(record, _stat_items(position, box, true))
	var extra := [["볼넷", box["walks"]], ["타수", box["at_bats"]]] if position != "SP" else \
		[["피안타", box["hits_allowed"]], ["피홈런", box["home_runs_allowed"]]]
	Style.stats(record, extra)
	if not pro["debut"]["seen"]:
		_act("첫 기록 확인", func():
			if _store.pro_ack_debut(): _open_pro_story("")
			else: _message(_store.status), "ConfirmProDebut")
	_act("프로 홈으로", _open_pro_story.bind(""), "BackToProHome", "Secondary")


func _debut_line(profile: Dictionary) -> String:
	var position: String = profile["athlete"]["position"]
	var box: Dictionary = profile["pro"]["debut"]["game"]["record"]
	var line := "debut_batter"
	if position == "SP":
		line = "debut_pitcher_no_out" if box["outs_recorded"] == 0 else (
			"debut_pitcher_strikeout" if box["strikeouts"] > 0 else "debut_pitcher")
	elif box["hits"] > 0:
		line = "debut_batter_hit"
	elif box["walks"] > 0:
		line = "debut_batter_walk"
	return _pro_text(line)


func _competition_name(kind: String) -> String:
	return "1군 공식 경기" if kind == "first_team" else "구단 평가 경기"


func _pro_text(key: String) -> String:
	return Pro.settings().get("dialogue", {}).get(key, "")


func _draft_text(key: String) -> String:
	return Draft.settings().get("dialogue", {}).get(key, "")


# --- Match launch and results (unchanged flow) -----------------------------------------------------------------------

func _launch_match(direct := false) -> void:
	if is_instance_valid(_match_screen):
		return
	if not _pending_result.is_empty():
		_retry_result()
		return
	var profile := _store.state()
	var fixture_key := _store.fixture_key()
	if fixture_key.is_empty() or (direct and profile["athlete"]["position"] == "SP"):
		return
	var fixture := Setup.fixture(profile)
	if fixture.is_empty():
		_message("선발 명단을 준비하지 못했습니다.")
		return
	var away: bool = fixture.get("career_away", false)
	if direct and away:
		return
	var card_id: String = fixture["card_id"]
	_match_screen = MatchScreen.instantiate()
	add_child(_match_screen)
	_match_screen.setup(fixture["home"], fixture["away"], fixture["catalog"])
	_match_screen.career_fixture(_store.fixture_seed(), Setup.colors(profile["athlete"]["appearance"]),
		card_id if direct else "")
	_match_screen.match_completed.connect(_match_completed.bind(card_id, fixture_key, away))
	_match_screen.back_requested.connect(func():
		_match_screen = null
		_render()
		if not _pending_result.is_empty():
			_button(_dock if is_instance_valid(_dock) else _body, "경기 결과 저장 다시 시도", _retry_result,
				"RetryCareerResult", "Primary"))
	_shell.hide()
	_match_screen.launch_mode("manual" if direct else "auto")


func _match_completed(result: Dictionary, _participants: PackedStringArray, card_id: String, fixture_key: String, away: bool) -> void:
	var record: Dictionary = _match_screen.career_record(card_id, away)
	var summary := {}
	for key in Store.RECORD_KEYS:
		summary[key] = int(record.get(key, 0))
	_pending_result = result.merged({"record": summary, "fixture": fixture_key})
	if fixture_key.contains(":pro:first_team:"):
		_pending_result["league_match"] = _match_screen.career_scorecard()
	if away:
		_pending_result["runs_for"] = result["runs_against"]
		_pending_result["runs_against"] = result["runs_for"]
		_pending_result["result"] = {"WIN": "LOSS", "LOSS": "WIN", "DRAW": "DRAW"}[result["result"]]
	_match_screen.show_career_save_status(_save_pending_result())


func _save_pending_result() -> String:
	var fixture_key: String = _pending_result["fixture"]
	if not _store.complete_match(_pending_result):
		return _store.status if not _store.status.is_empty() else "현재 일정의 확정 경기 결과를 확인할 수 없습니다."
	_pending_result.clear()
	if not _store.status.is_empty():
		return _store.status
	var profile := _store.state()
	if profile["stage"] == "complete":
		return "커리어 저장 · 경기 XP +%d" % profile["result"]["award"]["xp"]
	if fixture_key.contains(":renewal-trial:"):
		return "재계약 입단 테스트 기록 저장"
	if profile["stage"] == "pro_home":
		var saved: Dictionary = profile["pro"]["recent"].back()
		return "프로 커리어 저장 · 경기 XP +%d" % saved["award"]["xp"]
	return "입단 테스트 경기 기록 저장"


func _retry_result() -> void:
	if _pending_result.is_empty():
		return
	var message := _save_pending_result()
	if _pending_result.is_empty():
		_render()
	_message(message)


func _changed(ok: bool) -> void:
	if ok:
		_render()
	else:
		_message(_store.status)


func _message(text: String) -> void:
	_status.text = text
	_status.visible = not text.is_empty()


func _button(parent: Control, caption: String, action: Callable, id: String, tone := "Neutral") -> Button:
	return Style.button(parent, caption, action, id, "Primary" if tone == "Primary" else "Secondary")


# --- PB-UI-006 R1: home (amateur days and the pro home) and story conversations ----------------------------------

func _presentation() -> Dictionary:
	if _look.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PRESENTATION))
		_look = parsed if parsed is Dictionary else {"scenes": {}, "backgrounds": {}}
	return _look


func _background(key: String) -> Texture2D:
	var path: String = _presentation().get("backgrounds", {}).get(key, "")
	return load(path) as Texture2D if not path.is_empty() and ResourceLoader.exists(path) else STADIUM


func _kit(raw: Dictionary) -> Dictionary:
	var kit := {}
	for key in raw:
		kit[key] = Color(str(raw[key]))
	return kit


func _modern_shell(page: Color) -> void:
	_modern = true
	_shell = Control.new()
	_shell.name = "CareerShell"
	_shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_shell)
	var fill := ColorRect.new()
	fill.color = page
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shell.add_child(fill)


func _toast() -> void:
	_status = Style.label(_shell, _store.status, 21, Style.ON_NAVY)
	_status.name = "CareerStatus"
	_status.add_theme_stylebox_override("normal", Style.flat(Color(Style.NAVY, 0.94), 16, 22, 14))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_status.offset_left = 28
	_status.offset_right = -28
	_status.offset_top = -34
	_status.offset_bottom = -34
	_status.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_status.visible = not _store.status.is_empty()


func _home_view(profile: Dictionary) -> void:
	_modern_shell(Style.PAGE)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 0)
	_shell.add_child(column)
	var pro: bool = profile["stage"] == "pro_home"
	var area := _scroll_area(column, 110)
	_hero(area, profile, pro)
	if pro:
		_pro_today(profile)
	else:
		_amateur_today(profile)
	_toast()


## Navy header with the player standing on the right and identity, abilities and condition on the left. With
## `detail` (the profile page) the abilities move into the page body and the back button returns home.
func _hero(parent: Control, profile: Dictionary, pro: bool, detail := false) -> void:
	var athlete: Dictionary = profile["athlete"]
	var hero := Control.new()
	hero.name = "CareerHero"
	hero.clip_contents = true
	hero.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	parent.add_child(hero)
	var base := ColorRect.new()
	base.color = Style.NAVY
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hero.add_child(base)
	var place: String = _presentation().get("pro_background" if pro else "home_background", "outdoor")
	Style.backdrop(hero, _background(place), Color(1, 1, 1, 0.5))
	Style.fade(hero, Color(Style.NAVY, 0.2), Color(Style.NAVY, 0.97), 0.05)
	# Folded, the photograph gives way to a plain navy bar.
	var cover := ColorRect.new()
	cover.color = Style.NAVY
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hero.add_child(cover)
	var stand := Control.new()
	stand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stand.anchor_left = 0.5
	stand.anchor_right = 1.0
	stand.anchor_bottom = 1.0
	stand.offset_top = 96
	stand.offset_bottom = -26
	hero.add_child(stand)
	Style.figure(stand, "pitcher", "", Setup.colors(athlete["appearance"]), 0.97)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + edge, 26)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 30)
	hero.add_child(margin)
	_frames.append([margin, "margin"])
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)
	var bar: HBoxContainer
	if detail:
		bar = _top_bar(column, "선수 프로필", "‹  홈", _close_profile, "CloseProfile")
	else:
		bar = _top_bar(column, _episode(profile))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	var info := VBoxContainer.new()
	info.custom_minimum_size.x = 380
	info.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	info.add_theme_constant_override("separation", 6)
	column.add_child(info)
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", 8)
	info.add_child(tags)
	var pro_state: Dictionary = profile.get("pro", {})
	if pro:
		var roster := {"development": "육성 선수", "reserve": "1군 후보", "regular": "1군 선발"}
		Style.chip(tags, "시즌 %d · D%d" % [profile["season"]["number"], pro_state["day"]], Style.ACCENT)
		Style.chip(tags, roster[pro_state["roster"]])
	else:
		Style.chip(tags, "D%d" % profile["tournament"]["day"], Style.ACCENT)
		Style.chip(tags, "경기일" if profile["stage"] == "match_ready" else "훈련일")
	var number := int(profile["draft"]["membership"]["jersey"]) if pro else int(athlete["number"])
	Style.label(info, "#%02d" % number, 26, Style.ON_NAVY_MUTED, true).add_theme_constant_override("line_spacing", 0)
	Style.label(info, athlete["name"], 54, Style.ON_NAVY, true)
	var team: String = profile["draft"]["contract"]["club_name"] if pro else "아마추어"
	Style.label(info, "%s  ·  %s  ·  우투 우타" % [team, Setup.POSITIONS[athlete["position"]]], 21, Style.ON_NAVY_MUTED)
	var compact := _compact(bar, "#%02d  %s" % [number, athlete["name"]], profile)
	_fold_header(hero, column, [stand, info], [compact, cover], 470.0 if detail else 590.0)
	if detail:
		return
	var gap2 := Control.new()
	gap2.custom_minimum_size.y = 12
	info.add_child(gap2)
	var skills: Dictionary = pro_state["skills"] if pro else profile["skills"]
	for skill in Setup.skill_keys(athlete["position"]):
		Style.meter(info, Setup.SKILLS[skill], skills[skill])
	Style.meter(info, "컨디션", pro_state["condition"] if pro else profile["condition"], Style.ON_NAVY,
		Color(1, 1, 1, 0.16), Style.GOOD)
	var xp := "훈련 XP %d  ·  연봉 %d점" % [pro_state["training_xp"], profile["season"]["contract"]["annual"]] if pro \
		else "훈련 XP %d  ·  경기 XP %d" % [profile["xp"], profile["progress"]["match_xp"]]
	Style.label(info, xp, 19, Style.ON_NAVY_MUTED)
	var more := Style.button(info, "프로필 · 기록 상세  ›", _open_profile, "OpenProfile", "Ghost", 58)
	more.add_theme_font_size_override("font_size", 20)
	more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


func _episode(profile: Dictionary) -> String:
	if profile["stage"] == "pro_home":
		return "프로 커리어"
	var day := int(profile["tournament"]["day"])
	if profile["stage"] == "match_ready":
		var scene: String = {1: "joker", 3: "phantom", 6: "closing"}.get(day, "")
		return Tournament.settings()["scenes"][scene]["episode"] if not scene.is_empty() else "아마추어 대회"
	return {0: "EP.02 · 마지막 여름", 2: "EP.03 · 다음 기회를 준비하며", 4: "EP.05 · 프로의 무대",
		5: "EP.05 · 마지막 경기 준비"}.get(day, "아마추어 대회")


## A white card with a bold title and an optional note on the right; returns its column. `provisional` tags the
## card's figures as review values that are not final.
func _section(title: String, aside := "", provisional := false) -> VBoxContainer:
	var panel := Style.card(_body)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	panel.add_child(head)
	var heading := Style.label(head, title, 27, Style.INK, true)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if provisional:
		Style.provisional(head, _hold_text("short")).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not aside.is_empty():
		var note := Style.label(head, aside, 20, Style.MUTED)
		note.autowrap_mode = TextServer.AUTOWRAP_OFF
		note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return panel


func _quote(parent: Control, speaker: String, line: String) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	parent.add_child(box)
	Style.label(box, speaker, 19, Style.MUTED, true)
	Style.label(box, "“%s”" % line, 23, Style.INK)


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	return row


func _amateur_today(profile: Dictionary) -> void:
	var day := int(profile["tournament"]["day"])
	var position: String = profile["athlete"]["position"]
	var choices: Dictionary = profile["tournament"]["choices"]
	var scenes: Dictionary = Tournament.settings()["scenes"]
	if profile["stage"] == "training":
		var panel := _section("오늘의 훈련", "D%d" % day, true)
		var config: Dictionary = Setup.review_config()
		var focused := _row(panel)
		for skill in profile["skills"]:
			_amateur_tile(focused, config, skill, Setup.SKILLS[skill] + " 집중", "focused_training")
		var other := _row(panel)
		_amateur_tile(other, config, "balanced_training", "균형 훈련", "balanced_training")
		_amateur_tile(other, config, "rest", "휴식", "rest")
		if day == 4 and choices.has("encore"):
			_quote(panel, scenes["encore"]["speaker"], scenes["encore"]["choices"][choices["encore"]][1])
	else:
		var order := Tournament.MATCH_DAYS.find(day) + 1
		var panel := _section("%d번째 아마추어 경기" % order, "D%d" % day)
		var scene: String = {1: "joker", 3: "phantom"}.get(day, "")
		if not scene.is_empty() and choices.has(scene):
			_quote(panel, scenes[scene]["speaker"], scenes[scene]["choices"][choices[scene]][1])
		else:
			_quote(panel, "감독", Tournament.settings()["match_dialogue"]["last_intro"])
		var actions := _row(panel)
		if position == "SP":
			Style.label(panel, "선발 자동 등판 · 경기 후 투구 기록을 확인합니다.", 20, Style.MUTED)
			Style.button(actions, "전체 자동 진행", _launch_match, "LaunchCareerMatch").size_flags_horizontal = \
				Control.SIZE_EXPAND_FILL
		else:
			Style.button(actions, "내 타석 직접 타격", _launch_match.bind(true), "LaunchCareerDirect") \
				.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			Style.button(actions, "전체 자동 진행", _launch_match, "LaunchCareerMatch", "Secondary") \
				.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Style.label(panel, "경기 도중 나가면 이번 경기 시작 전부터 이어집니다.", 18, Style.MUTED)
	var progress: Dictionary = profile["progress"]
	if int(progress["games"]) > 0:
		var record := _section("대회 기록", "%d경기" % progress["games"])
		var totals: Dictionary = progress["totals"].duplicate()
		totals["average_hits"] = progress["covered_hits"]
		Style.stats(record, _stat_items(position, totals, progress["covered_games"] > 0))


func _amateur_tile(parent: Control, config: Dictionary, action: String, title: String, rule: String) -> void:
	var values: Dictionary = config[rule]
	var detail := "컨디션 %+d" % values["condition_delta"] if action == "rest" else \
		"XP +%d · 컨디션 %+d" % [values["xp"], values["condition_delta"]]
	# PB-UI-009: a focused session shows the skill it moves, from the saved value and the configured gain.
	var profile := _store.state()
	if rule == "focused_training" and profile.get("skills", {}).has(action):
		var now := int(profile["skills"][action])
		detail = "%d → %d · %s" % [now, mini(100, now + int(values["skill_gain"])), detail]
	Style.tile(parent, title, detail, _train_amateur.bind(action), "Training_" + action,
		Color("#e9f5ef") if action == "rest" else Style.TILE)


## PB-UI-009: trains, then opens the growth result over the saved training-result page.
func _train_amateur(action: String) -> void:
	if not _store.train(action):
		_message(_store.status)
		return
	_render()
	open_training_report()


## Opens the growth result of the latest saved session (amateur or pro); false when there is none.
func open_training_report() -> bool:
	var profile := _store.state()
	var data := _pro_report(profile) if not profile.get("pro", {}).is_empty() else _amateur_report(profile)
	if data.is_empty():
		return false
	Report.open(self, data)
	return true


func _amateur_report(profile: Dictionary) -> Dictionary:
	var receipt: Dictionary = profile.get("training", {})
	if receipt.is_empty() or not profile.has("tournament"):
		return {}
	var action: String = receipt["action"]
	var skills := []
	var gains := ""
	for key in Setup.skill_keys(profile["athlete"]["position"]):
		var delta := int(receipt["skill_delta"]) if key == action else 0
		skills.append([Setup.SKILLS[key], int(profile["skills"][key]) - delta, int(profile["skills"][key])])
		if delta > 0:
			gains = "%s +%d" % [Setup.SKILLS[key], delta]
	var days: Dictionary = profile["tournament"]["training_days"]
	var order := days.keys()
	order.sort_custom(func(a, b) -> bool: return int(a) < int(b))
	var total := 0
	var xp_line := []
	var condition_line := []
	var labels := []
	var marks := []
	for day in order:
		var entry: Dictionary = days[day]
		total += int(entry["xp"])
		xp_line.append(total)
		condition_line.append(int(entry["condition_after"]))
		labels.append("D%d" % int(day))
		marks.append("%s +%d" % [Setup.SKILLS.get(entry["action"], ""), entry["skill_delta"]] if int(entry["skill_delta"]) > 0 else "")
	var day := int(profile["tournament"]["day"])
	return {
		"title": "훈련 결과",
		"name": profile["athlete"]["name"],
		"subtitle": "D%d · %s" % [day, _action_name(action)],
		"xp": {"gain": receipt["xp"], "total_before": int(profile["xp"]) - int(receipt["xp"]), "total": profile["xp"],
			"caption": "누적 XP"},
		"condition": {"before": receipt["condition_before"], "after": receipt["condition_after"]},
		"skills": skills,
		"graph": {"title": "대회 훈련 기록", "hint": "저장된 훈련일 %d일" % order.size(), "labels": labels, "marks": marks,
			"series": [{"name": "누적 훈련 XP", "values": xp_line, "color": Style.ACCENT},
				{"name": "컨디션", "values": condition_line, "color": Style.GOOD}]},
		"rival": {"title": "주전 경쟁", "note": "프로 입단 후 포지션 주전과 능력을 비교합니다."},
		"facts": {"action": action, "xp": receipt["xp"], "condition": receipt["condition_after"],
			"condition_before": receipt["condition_before"], "gains": gains, "skill_delta": receipt["skill_delta"]},
	}


func _pro_report(profile: Dictionary) -> Dictionary:
	var pro: Dictionary = profile["pro"]
	var training: Dictionary = pro.get("training", {})
	if training.is_empty():
		return {}
	var skills := []
	var parts := PackedStringArray()
	var gained := 0
	var before_skills := {}
	for key in pro["skills"]:
		var delta := int(training["skills"].get(key, 0))
		before_skills[key] = int(pro["skills"][key]) - delta
		skills.append([Setup.SKILLS[key], before_skills[key], int(pro["skills"][key])])
		gained += delta
		if delta > 0:
			parts.append("%s +%d" % [Setup.SKILLS[key], delta])
	var mean_before := Pro.skill_mean(before_skills)
	var mean := Pro.skill_mean(pro["skills"])
	var labels := []
	var means := []
	var conditions := []
	for entry in pro.get("log", []):
		labels.append("D%d" % int(entry["day"]))
		means.append(int(entry["mean"]))
		conditions.append(int(entry["condition"]))
	var data := {
		"title": "훈련 결과",
		"name": profile["athlete"]["name"],
		"subtitle": "D%d · %s" % [int(training["day"]), _action_name(training["action"])],
		"xp": {"gain": training["xp"], "total_before": int(pro["training_xp"]) - int(training["xp"]),
			"total": pro["training_xp"], "caption": "프로 훈련 누적 XP"},
		"condition": {"before": training["condition_before"], "after": training["condition_after"]},
		"skills": skills,
		"ovr": [mean_before, mean],
		"ovr_label": "능력 평균",
		"graph": {"title": "프로 훈련 기록", "hint": "능력 평균 · 컨디션 · 최근 %d일" % means.size(), "labels": labels,
			"series": [{"name": "능력 평균", "values": means, "color": Style.ACCENT},
				{"name": "컨디션", "values": conditions, "color": Style.GOOD}]},
		"facts": {"action": training["action"], "xp": training["xp"], "condition": training["condition_after"],
			"condition_before": training["condition_before"], "gains": " · ".join(parts), "skill_delta": gained},
	}
	if means.is_empty():
		data.erase("graph")
	var contender := Setup.league_slot_contender(profile) if not profile.get("season", {}).is_empty() else {}
	if contender.is_empty():
		data["rival"] = {"title": "주전 경쟁", "note": "비교할 주전 기록이 아직 없습니다."}
	else:
		var rows := [["능력 평균", mean, int(contender["level"])]]
		for key in pro["skills"]:
			if contender.get("skills", {}).has(key):
				rows.append([Setup.SKILLS[key], int(pro["skills"][key]), int(contender["skills"][key])])
		var rival_name := tr(str(contender["name"]))
		data["rival"] = {"title": "주전 경쟁", "hint": Setup.POSITIONS[profile["athlete"]["position"]] + " 주전",
			"name": rival_name, "rows": rows}
		data["facts"].merge({"rival": rival_name, "mine": mean, "theirs": int(contender["level"])})
	return data


func _pro_today(profile: Dictionary) -> void:
	var pro: Dictionary = profile["pro"]
	var year: Dictionary = profile["season"]
	var athlete: Dictionary = profile["athlete"]
	var signed: Dictionary = profile["draft"]["contract"]
	if not pro["debut"].is_empty() and not pro["debut"]["seen"]:
		Style.button(_body, "EP.11 · 첫 공식 기록 확인", _open_pro_story.bind("debut"), "ProDebut")
	var game_day := int(pro["day"] + pro["rules"]["prep_days"] - pro["prep"])
	var competition := Pro.kind(pro)
	var fixture := Season.upcoming(year, signed["club_id"])
	var away: bool = fixture["away"] == signed["club_id"]
	var opponent: String = fixture["home"] if away else fixture["away"]
	var plan := _section("D%d · %s" % [game_day, _competition_name(competition)], "원정" if away else "홈",
		not Pro.ready(pro))
	Style.label(plan, "vs  " + Pro.LEAGUE_CLUBS[opponent], 24, Style.INK)
	if competition == "evaluation":
		Style.label(plan, "구단 공식 경기와 별도로 본인 평가 경기를 진행합니다.", 19, Style.MUTED)
	if Pro.ready(pro):
		if competition == "first_team" and pro["debut"].is_empty():
			Style.label(plan, "첫 1군 선발 출전 예정", 21, Style.ACCENT, true)
		var actions := _row(plan)
		var direct: bool = athlete["position"] != "SP" and not (away and competition == "first_team")
		if athlete["position"] == "SP":
			Style.label(plan, "선발 자동 등판", 20, Style.MUTED)
		elif not direct:
			Style.label(plan, "원정 공식 경기 · 자동 진행", 20, Style.MUTED)
		if direct:
			Style.button(actions, "내 타석 직접 타격", _launch_match.bind(true), "LaunchCareerDirect") \
				.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Style.button(actions, "전체 자동 진행", _launch_match, "LaunchCareerMatch", "Secondary" if direct else "Primary") \
			.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		Style.label(plan, "준비일 · " + _pro_text("plan_" + pro["plan"]), 19, Style.MUTED)
		var rules: Dictionary = pro["rules"]["training"]
		var day := int(pro["day"])
		var focused := _row(plan)
		# PB-UI-009: each choice shows the saved value it moves and the result of the configured rule.
		var condition := int(pro["condition"])
		var after := func(key: String) -> int: return clampi(condition + int(rules[key]["condition"]), 0, 100)
		for skill in Setup.skill_keys(athlete["position"]):
			var now := int(pro["skills"][skill])
			Style.tile(focused, Setup.SKILLS[skill] + " 집중", "%d → %d · 컨디션 %d → %d" % [now,
				mini(100, now + int(rules["focused"]["skill"])), condition, after.call("focused")],
				_pro_train.bind(skill, day), "ProTrain_" + skill)
		var other := _row(plan)
		Style.tile(other, "균형 훈련", "전 능력 +%d · 컨디션 %d → %d" % [rules["balanced_training"]["skill"], condition,
			after.call("balanced_training")], _pro_train.bind("balanced_training", day), "ProTrain_balanced_training")
		Style.tile(other, "휴식", "컨디션 %d → %d" % [condition, after.call("rest")], _pro_train.bind("rest", day),
			"ProTrain_rest", Color("#e9f5ef"))
	if pro["cycle"] > 0:
		var latest: Dictionary = pro["recent"].back()
		Style.label(plan, "최근 경기 · %s · 홈 %d : %d 원정" % [_competition_name(latest["competition"]),
			latest["runs_for"], latest["runs_against"]], 19, Style.MUTED)
	_competition_section(profile)
	_fixtures_section(profile, 3)
	var this_year := Season.year_book(pro["book"], year["opening_book"])
	var season := _section("시즌 %d 기록" % year["number"])
	for kind in Pro.KINDS:
		var line: Dictionary = this_year[kind]
		Style.label(season, "%s · %d출전" % [_competition_name(kind), line["appearances"]], 20, Style.MUTED, true)
		Style.stats(season, _stat_items(athlete["position"], line["totals"], true))
	_story_menu(profile)
	var career := _section("통산 기록")
	var progress: Dictionary = profile["progress"]
	var totals: Dictionary = progress["totals"].duplicate()
	totals["average_hits"] = progress["covered_hits"]
	var trials: Dictionary = profile["draft"]["attempts"]
	var amateur := "아마추어 · %d경기" % progress["games"]
	if not trials.is_empty():
		amateur += " · 입단 테스트 %d경기 별도" % trials.size()
	Style.label(career, amateur, 20, Style.MUTED, true)
	Style.stats(career, _stat_items(athlete["position"], totals, progress["covered_games"] > 0))
	for kind in Pro.KINDS:
		var book: Dictionary = pro["book"][kind]
		Style.label(career, "%s · %d경기 / %d출전" % [_competition_name(kind), book["games"], book["appearances"]], 20,
			Style.MUTED, true)
		Style.stats(career, _stat_items(athlete["position"], book["totals"], true))


func _competition_section(profile: Dictionary) -> void:
	var pro: Dictionary = profile["pro"]
	var contender := Setup.league_slot_contender(profile)
	var panel := _section("포지션 경쟁", Setup.POSITIONS[profile["athlete"]["position"]])
	if not contender.is_empty():
		Style.meter(panel, "나", Pro.skill_mean(pro["skills"]), Style.INK, Style.TILE, Style.ACCENT)
		Style.meter(panel, "주전", contender["level"], Style.INK, Style.TILE, Color("#9aa8bd"))
		Style.label(panel, "기존 선발 %s · 평균 능력 비교" % tr(str(contender["name"])), 19, Style.MUTED)
	var report: Dictionary = pro["review"]
	if report.is_empty():
		Style.label(panel, "첫 실전 기록을 바탕으로 출전 자격을 평가합니다.", 20, Style.INK)
		return
	var reasons := {"sample": "실전 기회 부족", "results": "등록 기준 미충족", "condition": "컨디션 회복 필요",
		"competition": "포지션 경쟁 기준 미충족", "registered": "1군 후보 등록", "starter": "1군 선발 결정",
		"retained": "1군 선발 유지", "warning": "최근 공식 기록 재검토", "reassigned": "육성 재배치"}
	var detail := "상대 타자 %d · 탈삼진 %d" if profile["athlete"]["position"] == "SP" else "타석 %d · 안타+볼넷 %d"
	Style.label(panel, "D%d 평가 · %s" % [report["day"], reasons[report["reason"]]], 22, Style.INK, true)
	Style.label(panel, detail % [report["sample"], report["success"]], 19, Style.MUTED)


## Story events and earlier records as tiles; only the entries the old home offered at this point.
func _story_menu(profile: Dictionary) -> void:
	var pro: Dictionary = profile["pro"]
	var year: Dictionary = profile["season"]
	var items := []
	if year["number"] == 1 and not year["ledger"]["results"].is_empty():
		items.append(["EP.12 · 동기들의 전쟁", "동기 공식 기록", _open_pro_story.bind("rivals"), "SeasonRivals"])
	if pro["cycle"] > 0 and pro["teamwork"].is_empty():
		items.append(["EP.10 · 강태웅 공개 자료", "믿음이라는 것", _open_pro_story.bind("public"), "ProTeamwork"])
	if pro["cycle"] > 0 and pro["encounter"].is_empty() and not Pro.ready(pro):
		items.append(["리그 신인 교육", "D%d 참석" % pro["day"], _open_pro_story.bind("workshop"), "ProWorkshop"])
	if pro["cycle"] > 0 and not pro["debut"].is_empty() and pro["debut"]["seen"]:
		items.append(["EP.11 · 첫 공식 기록", "다시 보기", _open_pro_story.bind("debut"), "ProDebut"])
	if not year["archive"].is_empty():
		items.append(["이전 시즌 기록", "시즌 %d" % (int(year["number"]) - 1),
			_show_season.bind(int(year["number"]) - 1), "SeasonHistory"])
	if items.is_empty() and pro["encounter"].is_empty():
		return
	var panel := _section("스토리 · 기록")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	panel.add_child(grid)
	for item in items:
		Style.tile(grid, item[0], item[1], item[2], item[3], Style.TILE, 100)
	if not pro["encounter"].is_empty():
		Style.label(panel, "D%d · 신인 교육에서 강태웅과 대화" % pro["encounter"]["day"], 19, Style.MUTED)


func _stat_items(position: String, box: Dictionary, full: bool) -> Array:
	if position == "SP":
		return [["이닝", Growth.innings(int(box["outs_recorded"]))], ["상대 타자", int(box["batters_faced"])],
			["탈삼진", int(box["strikeouts"])], ["실점", int(box["runs_allowed"])]]
	var avg := Growth.average(int(box.get("average_hits", box["hits"])), int(box.get("at_bats", 0))) if full else "—"
	return [["타율", avg], ["타석", int(box["plate_appearances"])], ["안타", int(box["hits"])],
		["홈런", int(box["home_runs"])], ["타점", int(box["runs_batted_in"])]]


## Full-screen conversation: the place behind, the speaker standing in front, the line and the choices at the bottom.
func _story_frame(episode: String, setting: String, speaker: String, lines: Array, look: Dictionary,
		narration := "", scene := {}) -> void:
	_modern_shell(Style.NAVY)
	var background := Style.backdrop(_shell, _background(look.get("background", "outdoor")))
	Style.fade(_shell, Color(Style.NAVY, 0.1), Color(Style.NAVY, 0.96), 0.32)
	var shade := Style.fade(_shell, Color(Style.NAVY, 0.88), Color(Style.NAVY, 0.0))
	shade.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	shade.offset_bottom = 220
	var tap_surface := Control.new()
	tap_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shell.add_child(tap_surface)
	var stand := Control.new()
	stand.name = "Speaker"
	stand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stand.anchor_left = 0.05
	stand.anchor_right = 0.95
	stand.anchor_top = 0.135
	stand.anchor_bottom = 0.8
	_shell.add_child(stand)
	var top := MarginContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	for edge in ["left", "right"]:
		top.add_theme_constant_override("margin_" + edge, 24)
	top.add_theme_constant_override("margin_top", 18)
	_shell.add_child(top)
	var holder := VBoxContainer.new()
	top.add_child(holder)
	_top_bar(holder, "")
	var bar: HBoxContainer = holder.get_child(0)
	var heading := VBoxContainer.new()
	heading.add_theme_constant_override("separation", 6)
	bar.add_child(heading)
	Style.chip(heading, episode).size_flags_horizontal = Control.SIZE_SHRINK_END
	var place := Style.label(heading, setting, 19, Style.ON_NAVY_MUTED)
	place.autowrap_mode = TextServer.AUTOWRAP_OFF
	place.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var dock := VBoxContainer.new()
	dock.name = "StoryDock"
	dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	dock.offset_left = 24
	dock.offset_right = -24
	dock.offset_top = -28
	dock.offset_bottom = -28
	dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock.add_theme_constant_override("separation", 16)
	_shell.add_child(dock)
	# PB-UI-007: on wide (unfolded or split) screens the dialogue keeps a readable column width.
	_frames.append([dock, "offsets"])
	_fit_width.call_deferred()
	# The name plate sits on the dialogue box's top edge; bigger text, line spacing and roomier padding.
	var talk := VBoxContainer.new()
	talk.name = "StoryTalk"
	talk.add_theme_constant_override("separation", -18)
	dock.add_child(talk)
	var indent := MarginContainer.new()
	indent.add_theme_constant_override("margin_left", 22)
	indent.z_index = 1
	talk.add_child(indent)
	var tone: Color = scene.get("tone", Style.ACCENT)
	var plate := Style.chip(indent, speaker, tone)
	plate.name = "SpeakerPlate"
	plate.add_theme_stylebox_override("panel", Style.flat(tone, 14, 20, 7))
	plate.get_child(0).add_theme_font_size_override("font_size", 24)
	var box := Style.card(talk, Color(1, 1, 1, 0.97), 12)
	var frame := box.get_parent() as PanelContainer
	frame.name = "StoryBox"
	var paper := Style.flat(Color(1, 1, 1, 0.97), 22, 30, 26)
	paper.content_margin_top = 36
	frame.add_theme_stylebox_override("panel", paper)
	if not narration.is_empty():
		var note := Style.label(box, narration, 22, Style.MUTED)
		note.add_theme_constant_override("line_spacing", 6)
	var said := Style.label(box, "", 30, Style.INK)
	said.name = "StoryLine"
	said.add_theme_constant_override("line_spacing", 8)
	var goal := str(scene.get("goal", ""))
	var progress := Style.label(box, "", 18, Style.MUTED)
	progress.name = "StoryProgress"
	var hint := Style.label(box, "", 18, tone, true)
	hint.name = "StoryHint"
	_body = VBoxContainer.new()
	_body.name = "CareerContent"
	_body.add_theme_constant_override("separation", 12)
	dock.add_child(_body)
	_toast()
	_story = StoryPlayer.new()
	_shell.add_child(_story)
	_story.intro = _story_title(episode, setting, goal, tone)
	_story.line = said
	_story.hint = hint
	_story.choices = _body
	_story.continue_action = scene.get("action", Callable())
	var track := str(scene.get("track", ""))
	var scene_id := str(scene.get("id", ""))
	var resume := 0
	if not track.is_empty():
		resume = int(_store.story_position(track, scene_id).get("beat", 0))
		_story.save_beat = func(index: int) -> bool:
			if _store.remember_story(track, scene_id, index, false):
				return true
			_message(_store.status)
			return false
	var presentation := Presentation.current()
	var effects := presentation == null or bool(presentation.options.get("effects", true))
	_story.paint_beat = func(index: int):
		var entry: Variant = lines[index]
		var name_now := str(entry.get("speaker", speaker)) if entry is Dictionary else speaker
		var look_now: Dictionary = entry.get("look", look) if entry is Dictionary else look
		var text := str(entry["line"]) if entry is Dictionary else str(entry)
		plate.get_child(0).text = name_now
		said.text = text.trim_prefix(name_now + " · ")
		progress.text = "%d / %d" % [index + 1, lines.size()]
		if not goal.is_empty():
			progress.text += "  ·  다음 " + goal
		if stand.get_meta("story_look", {}) != look_now or stand.get_child_count() == 0:
			for child in stand.get_children():
				stand.remove_child(child)
				child.queue_free()
			stand.set_meta("story_look", look_now.duplicate(true))
			background.texture = _background(look_now.get("background", "outdoor"))
			var kit: Dictionary = look_now["colors"] if look_now.has("colors") else _kit(look_now.get("kit", {}))
			Style.figure(stand, "pitcher", look_now.get("skin", ""), kit, 0.98, look_now.get("expression", ""))
			if effects:
				stand.modulate.a = 0.12
				stand.create_tween().tween_property(stand, "modulate:a", 1.0, 0.28)
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	frame.gui_input.connect(_story.on_touch)
	tap_surface.gui_input.connect(_story.on_touch)
	_story.start(lines.size(), resume, effects, scene.get("intro", true))


func _story_title(episode: String, setting: String, goal: String, tone: Color) -> Control:
	var title := MarginContainer.new()
	title.name = "StoryTitleCard"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.anchor_top = 0.24
	title.anchor_bottom = 0.24
	_frames.append([title, "margin"])
	_shell.add_child(title)
	var contents := Style.card(title, Color(Style.NAVY, 0.96), 10)
	(contents.get_parent() as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Style.label(contents, setting, 20, Style.ON_NAVY_MUTED)
	Style.label(contents, episode, 36, Color.WHITE, true)
	if not goal.is_empty():
		Style.label(contents, "다음 " + goal, 22, Color.WHITE)
	var rule := ColorRect.new()
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.color = tone
	rule.custom_minimum_size.y = 4
	contents.add_child(rule)
	title.hide()
	return title


## Keep authored milestones in the existing career flow, using only committed match/season records.
func _story_checkpoint(profile: Dictionary, pending: String) -> bool:
	var stage: String = profile["stage"]
	if stage == "complete":
		var receipt: Dictionary = profile["result"]
		var day := int(profile["tournament"]["day"])
		if pending == "closing" and not receipt.get("legacy", false):
			_tournament_story(pending)
			return true
		if day in [1, 3] and not receipt.get("legacy", false) and not receipt.get("imported", false):
			var id: String = receipt["match_id"]
			if not _story_seen("postgame", id):
				_review_story("EP.03 · 첫 평가" if day == 1 else "EP.04 · 서로의 기록",
					"아마추어 대회 · D%d" % day, _postgame_beats(profile, day), _scene_look("closing"),
					_score_line(receipt), "경기 기록", "postgame", id, Color("#31578c"), _render)
				return true
		return false
	if stage != "pro_home" or profile.get("season", {}).is_empty():
		return false
	var pro: Dictionary = profile["pro"]
	var season: Dictionary = profile["season"]
	var club: String = profile["draft"]["contract"]["club_name"]
	var look := _scene_look("pro_coach")
	if _pro_story == "rivals" and not season["ledger"]["results"].is_empty():
		var id := str(int(season["number"]))
		if not _story_seen("rivals", id):
			var personal: Dictionary = Season.year_book(pro["book"], season["opening_book"])["first_team"]
			_review_story("EP.12 · 동기들의 전쟁", "시즌 %d · 1군 공식 경기" % season["number"],
				[_season_text("rival_intro"), _season_text("rival_ready" if personal["appearances"] > 0 else "rival_unplayed")],
				_scene_look("pro_plan"), "동기 공식 기록", "동기 기록 비교", "rivals", id, Color("#695192"), _render)
			return true
	if not _pro_story.is_empty() or _view_season > 0:
		return false
	var debut: Dictionary = pro["debut"]
	if not debut.is_empty() and not debut["seen"]:
		var game: Dictionary = debut["game"]
		var id: String = game["match_id"]
		if not _story_seen("debut", id):
			var player_look := look.merged({"speaker": profile["athlete"]["name"],
				"colors": Setup.colors(profile["athlete"]["appearance"])}, true)
			_review_story("EP.11 · 첫 공식 기록", "%s · 1군 공식 경기" % club,
				[_debut_line(profile)], player_look, _score_line(game), "데뷔전 기록", "debut", id,
				Color("#116e62"), _open_pro_story.bind("debut"))
			return true
	if season["archive"].size() == season["number"]:
		var number := int(season["number"])
		var id := str(number)
		if not _story_seen("season", id):
			var saved: Dictionary = season["archive"].back()
			var first: Dictionary = saved["book"]["first_team"]
			var summary := "1군 %d출전 · 구단 평가 %d출전" % [first["appearances"],
				saved["book"]["evaluation"]["appearances"]]
			var line := _season_text("season_unplayed" if first["appearances"] == 0 else "season_first") if number == 1 else summary
			var report_look := look.merged({"speaker": "감독" if number == 1 else "시즌 기록"}, true)
			_review_story("시즌 %d 결산" % number, club, [line], report_look, summary if number == 1 else "",
				"시즌 결산 및 계약", "season", id, Color("#99632a"), _render)
			return true
	return false


func _story_seen(track: String, id: String) -> bool:
	return _store.story_position(track, id).get("seen", false)


func _score_line(result: Dictionary) -> String:
	return "%s  %d : %d" % [RESULT_NAMES[result["result"]], result["runs_for"], result["runs_against"]]


func _review_story(episode: String, setting: String, lines: Array, look: Dictionary, narration: String,
		goal: String, track: String, id: String, tone: Color, next: Callable) -> void:
	var finish := func():
		if _store.remember_story(track, id, lines.size() - 1, true):
			next.call()
		else:
			_message(_store.status)
	_story_frame(episode, setting, look.get("speaker", "감독"), lines, look, narration,
		{"goal": goal, "tone": tone, "track": track, "id": id, "action": finish})
	Style.button(_body, goal + " 보기", finish, "StoryContinue", "Primary", 66)


func _scene_look(key: String) -> Dictionary:
	return _presentation().get("scenes", {}).get(key, {})


func _tournament_story(scene: String) -> void:
	var spec: Dictionary = Tournament.settings()["scenes"][scene]
	var look := _scene_look(scene)
	var goal := "대회 최종 평가" if scene == "closing" else "대회 일정"
	var tone := Color("#695192") if scene == "phantom" else Style.ACCENT
	var narration := _score_line(_store.state()["result"]) if scene == "closing" else ""
	_story_frame(spec["episode"], spec["setting"], spec["speaker"], [spec["line"]], look, narration,
		{"goal": goal, "tone": tone})
	var choices: Dictionary = spec["choices"]
	for id in choices:
		Style.button(_body, choices[id][0], func():
			if _store.choose_dialogue(scene, id):
				_scene = ""
				_choice_feedback(spec["episode"], spec["setting"], spec["speaker"], choices[id][0],
					choices[id][1], look, goal, tone, _render)
			else:
				_message(_store.status), "Story_" + id, "Primary", 70)


## EP.09: the coach's first talk; the answer is the pro training plan.
func _plan_story(profile: Dictionary) -> void:
	var look := _scene_look("pro_plan")
	var pitching: bool = profile["athlete"]["position"] == "SP"
	var episode := "EP.09 · 프로는 다르다"
	var setting := "%s · 시즌 %d" % [profile["draft"]["contract"]["club_name"], profile["season"]["number"]]
	var speaker := str(look.get("speaker", "코치"))
	_story_frame(episode, setting, speaker,
		[_pro_text("coach_intro"), _pro_text("pitcher_intro" if pitching else "batter_intro")], look, "",
		{"goal": "프로 훈련 계획 선택", "track": "conversation", "id": "pro-plan"})
	for plan in Pro.PLANS:
		var title := _pro_text("plan_" + plan)
		Style.button(_body, title, func():
			if _store.pro_plan(plan):
				_choice_feedback(episode, setting, speaker, title, "", look, "프로 훈련 일정", Style.ACCENT, _render)
			else:
				_message(_store.status), "ProPlan_" + plan, "Primary", 70)


## EP.10: Kang Taewoong's public material or the league rookie workshop.
func _mentor_story(profile: Dictionary) -> void:
	var pro: Dictionary = profile["pro"]
	var look := _scene_look("mentor")
	var workshop := _pro_story == "workshop"
	var lines := [_pro_text("mentor_quote")]
	if workshop:
		lines.append(_pro_text("mentor_pitcher" if profile["athlete"]["position"] == "SP" else "mentor_batter"))
	var episode := "EP.10 · 믿음이라는 것"
	var setting := "리그 신인 교육 · D%d" % pro["day"] if workshop else "신인 교육 자료"
	var speaker := str(look.get("speaker", "강태웅 · 빅베어"))
	_story_frame(episode, setting, speaker, lines, look, "" if workshop else _pro_text("mentor_public"),
		{"goal": "프로 일정", "track": "conversation", "id": "workshop" if workshop else "mentor-public"})
	for choice in Pro.RESPONSES:
		var title := _pro_text("choose_" + choice)
		Style.button(_body, title, func():
			if _store.pro_teamwork(choice, workshop):
				_pro_story = ""
				_choice_feedback(episode, setting, speaker, title, _pro_text("mentor_" + choice) if workshop else "",
					look, "프로 일정", Style.ACCENT, _render)
			else:
				_message(_store.status), "ProMentor_" + choice, "Primary", 70)
	Style.button(_body, "프로 홈으로", _open_pro_story.bind(""), "BackToProHome", "Ghost", 60)


func _choice_feedback(episode: String, setting: String, speaker: String, choice: String, response: String,
		look: Dictionary, goal: String, tone: Color, next: Callable) -> void:
	var caption := "선택 저장 · " + choice
	_clear_view()
	_story_frame(episode, setting, speaker, [response if not response.is_empty() else choice], look, caption,
		{"goal": goal, "tone": tone, "action": next, "intro": false})
	Style.button(_body, "계속", next, "StoryContinue", "Primary", 66)
