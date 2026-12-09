extends Control
## PB-DEV-001 developer character lab (debug builds only). Lists every player that data/characters/
## character_skins.json maps to a skin (its "players" table: original player id -> skin), so a character added there
## appears here with no code change, and lets a developer check one in six scenarios without owning its card:
##   auto      - automatic match, the character in the sandbox home lineup (leadoff, or starting pitcher)
##   direct    - the same sandbox match in manual batting (real swing judgement, signature meter included)
##   home_run  - manual batting where the lab swings for the character and picks a home-run seed (display check
##               of the direct batting home run, ceremony and cut-in; other batters continue automatically)
##   running   - broadcast stage: single, first to third on a double, scoring, home run trot
##   fielding  - broadcast stage: plays hit to the character's position (pitching and catching for P and C)
##   effects   - close-up of the direct batter with the skin's contact, home run (with cut-in) and whiff effects
##   pitch_bat - PB-ANIM-001 repeat check of the direct batting view (practice and live match share it): the real
##               batting field and pitch judge, pitch after pitch with the windup lead-in, alternating swings on time
##               and takes (catcher receives); the character bats when it is a batter. 1x and 1/4x.
##   broadcast - PB-ANIM-001 repeat check of the automatic match stage at the 1x routine play pace: windup, release,
##               swing, catch and the next windup; the character pitches (pitcher) or bats (batter).
## Isolation: clubs are built in memory from the catalog (TestClubLoader + create_card); the play screen's
## match_completed signal is never connected and no growth, tactics or profile store reaches this screen, so the
## player collection, GOLD, XP, season records and recruit odds cannot change. Nothing is written to user://.

signal back_requested

const Skins := preload("res://scripts/ui/characters/character_skins.gd")
const TestClubLoader := preload("res://scripts/infrastructure/test_club_loader.gd")
const PlayMatchScreen := preload("res://scenes/match/play_match_screen.tscn")
const Broadcast := preload("res://scripts/ui/match/broadcast_field.gd")
const DirectBatter := preload("res://scripts/ui/characters/direct_batter.gd")
const CutIn := preload("res://scripts/ui/match/highlight_overlay.gd")
const Palette := preload("res://scripts/ui/match/team_palette.gd")
const Clubhouse := preload("res://scripts/ui/clubhouse_theme.gd")

const SCENARIOS := ["auto", "direct", "home_run", "running", "fielding", "effects", "pitch_bat", "broadcast"]
const LABELS := {"auto": "자동 관전", "direct": "직접 타격", "home_run": "홈런 컷인 (실전)",
	"running": "주루", "fielding": "수비", "effects": "전용 이펙트 (근접)", "pitch_bat": "투구·타격 반복",
	"broadcast": "중계 투구 반복"}
## Scenarios in which the character bats.
const BATTING := ["direct", "home_run", "running", "effects"]
const LAB_CLUB := "dev-character-lab"
const LAB_NAME := "DEV LAB"
const OPPONENT := "test-silver-ridge"
## Card ids used on the stage previews (no club, no card instance is created for them).
const HERO := "lab-hero"
const MATES := ["lab-mate-1", "lab-mate-2"]
const EMPTY := ["", "", ""]
## Base running script: [caption, outcome, batter, bases before, bases after, scorers].
const RUN_PLAYS := [
	["안타 · 타자 주자 1루", "single", HERO, ["", "", ""], [HERO, "", ""], []],
	["2루타 · 1루에서 3루까지", "double", "lab-mate-1", [HERO, "", ""], ["", "lab-mate-1", HERO], []],
	["안타 · 3루에서 홈 득점", "single", "lab-mate-2", ["", "lab-mate-1", HERO], ["lab-mate-2", "", "lab-mate-1"], [HERO]],
	["홈런 · 다이아몬드 일주", "home_run", HERO, ["lab-mate-2", "", "lab-mate-1"], ["", "", ""], ["lab-mate-1", "lab-mate-2", HERO]],
]
## Fielders that chase a ball in BroadcastField._chaser(): outs, then hits.
const OUT_CHASERS := ["3B", "SS", "2B", "1B", "LF", "CF", "RF"]
const HIT_CHASERS := ["LF", "CF", "RF"]
const STAGE_FIELD := ["P", "C", "1B", "2B", "3B", "SS", "LF", "CF", "RF"]
const PLAY_SECONDS := 2.8
const PLAY_GAP := 0.7
## Close-up loop: [caption, kind, outcome] after a fixed pitch (PREPARATION then FLIGHT seconds).
const EFFECT_TAKES := [["타격 · 접촉 이펙트", "ball_in_play", "single"], ["홈런 · 세리머니와 컷인", "ball_in_play", "home_run"],
	["헛스윙 · 헛스윙 이펙트", "swinging_strike", ""]]
const PREPARATION := 0.7
const FLIGHT := 0.45
const BattingField := preload("res://scripts/ui/batting_field.gd")
const Practice := preload("res://scripts/domain/batting_practice.gd")
## Pitch loop: swing on time or take, in turn; the next pitch follows after the practice delay (BattingScreen).
const PITCH_LOOP := ["swing", "take", "swing", "swing", "take"]
const NEXT_PITCH := 1.25
const LIVE_STADIUM := 2
const LIVE_ZOOM := 1.75
## Broadcast loop at the 1x routine pace of data/ui/match_presentation.json: motion seconds and play interval.
const LOOP_MOTION := 0.574
const LOOP_CYCLE := 0.7
const LOOP_OUTCOMES := ["strikeout", "out", "strikeout", "out"]

var catalog: Object
var scenario := ""
var selected := ""
var speed := 1.0
var _characters: Array = []
var _layout: VBoxContainer
var _picker: OptionButton
var _info: Label
var _status: Label
var _buttons: Dictionary = {}
var _stage: Control
var _screen: Control
var _field: Control
var _batter: Node2D
var _cut_in: Control
var _hero_card := ""
var _now := 0
var _hooked: Object
var _home_runs := 0
var _clock := 0.0
var _step := 0
var _loops := 0
var _match := ""
var _cut_in_played := false
var _pitching: Practice
var _elapsed := 0.0
var _resolved := -1.0


## Debug builds only; false (and nothing built) otherwise.
func setup(source: Object) -> bool:
	if not OS.is_debug_build() or source == null:
		return false
	catalog = source
	_characters = characters(catalog)
	_build()
	for entry in _characters:
		_picker.add_item("%s · %s (%s)" % [entry["name"], entry["skin"], entry["position"]])
	if not _characters.is_empty():
		select_character(_characters[0]["player_id"])
	return true


## Every player mapped to a skin in the manifest, with its catalog entry (signature players included).
static func characters(source: Object) -> Array:
	var manifest := Skins.manifest()
	var players: Dictionary = manifest.get("players", {})
	var ids: Array = players.keys()
	ids.sort()
	var result: Array = []
	for id in ids:
		var player: Dictionary = source.find_player(id)
		var skin: String = players[id]
		var art: Dictionary = manifest.get("skins", {}).get(skin, {})
		result.append({"player_id": id, "skin": skin, "final": bool(art.get("final", false)),
			"in_catalog": not player.is_empty(), "name": str(player.get("name", id)), "role": str(player.get("role", "")),
			"position": str(player.get("position", "")), "signature": str(player.get("signature", {}).get("name", ""))})
	return result


## In-memory sandbox clubs: the test club with the character's new card as leadoff (batter) or starting pitcher,
## against the usual test opponent. {home, away, card_id} or {error}.
static func sandbox(source: Object, player_id: String) -> Dictionary:
	var player: Dictionary = source.find_player(player_id)
	if player.is_empty():
		return {"error": "카탈로그에 없는 선수 ID: %s" % player_id}
	var home: Object = TestClubLoader.load_club(source)
	var away: Object = TestClubLoader.load_club(source)
	if home == null or away == null:
		return {"error": "테스트 구단을 불러오지 못했습니다."}
	home.club_id = LAB_CLUB
	home.club_name = LAB_NAME
	away.club_id = OPPONENT
	away.club_name = "Silver Ridge Owls"
	var card: Object = source.create_card(player_id)
	if not home.register_card(card, player):
		return {"error": "체험 카드를 만들지 못했습니다."}
	var position: String = player["position"]
	if player["role"] == "pitcher":
		home.pitcher_position = position
	var refused: String = home.assign_starter(position, card.card_instance_id)
	if not refused.is_empty():
		return {"error": refused}
	var order: PackedStringArray = home.batting_order()
	if position in order:
		home.move_batter(order.find(position), 0)
	return {"home": home, "away": away, "card_id": card.card_instance_id}


func entry() -> Dictionary:
	for item in _characters:
		if item["player_id"] == selected:
			return item
	return {}


## Scenarios the selected character can be checked in.
func available(id: String) -> bool:
	var item := entry()
	if item.is_empty() or not item["in_catalog"]:
		return false
	if id in BATTING:
		return item["role"] == "batter"
	if id == "fielding":
		return _stage_position(item) in STAGE_FIELD
	return true


func select_character(player_id: String) -> void:
	close_scenario()
	selected = player_id
	var item := entry()
	for index in _characters.size():
		if _characters[index]["player_id"] == player_id:
			_picker.select(index)
	if item.is_empty():
		_info.text = "선택한 캐릭터가 없습니다."
	else:
		_info.text = "원본 ID  %s\n스킨  %s%s · %s %s%s\n보유 여부와 무관하게 체험 (임시 카드는 메모리에만 생성)" % [
			item["player_id"], item["skin"], " (최종 아트)" if item["final"] else " (임시)", item["role"], item["position"],
			"" if item["signature"].is_empty() else " · 필살기 " + item["signature"]]
		if not item["in_catalog"]:
			_info.text += "\n주의: 카탈로그에 없는 ID라서 체험할 수 없습니다."
	for id in SCENARIOS:
		_buttons[id].disabled = not available(id)
	_status.text = "검수할 항목을 고르세요."


func open_scenario(id: String) -> bool:
	if not available(id):
		_status.text = "%s: 이 캐릭터에는 해당하지 않는 항목입니다." % LABELS.get(id, id)
		return false
	close_scenario()
	scenario = id
	_clock = 0.0
	_step = 0
	_loops = 0
	match id:
		"auto", "direct", "home_run":
			return _open_match(id)
		"running", "fielding":
			_open_field(id)
		"effects":
			_open_effects()
		"pitch_bat":
			_open_pitch_loop()
		"broadcast":
			_open_field(id)
	_status.text = LABELS[id]
	set_process(true)
	return true


func close_scenario() -> void:
	set_process(false)
	scenario = ""
	_hooked = null
	_hero_card = ""
	if is_instance_valid(_screen):
		_screen.queue_free()
	_screen = null
	for node in [_field, _batter, _cut_in]:
		if is_instance_valid(node):
			node.queue_free()
	_field = null
	_batter = null
	_cut_in = null
	_pitching = null
	if _layout != null:
		_layout.show()


func set_speed(value: float) -> void:
	speed = value
	_clock = 0.0
	_step = 0
	if scenario in ["running", "fielding", "broadcast"]:
		_open_field(scenario)


## The play screen of the auto, direct and home-run scenarios (tests).
func match_screen() -> Control:
	return _screen


func stage_field() -> Control:
	return _field


func close_up() -> Node2D:
	return _batter


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color("#0b1626")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var margins := MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 14)
	add_child(margins)
	_layout = VBoxContainer.new()
	_layout.add_theme_constant_override("separation", 8)
	margins.add_child(_layout)
	_layout.add_child(_label("DEV · 캐릭터 체험·검수", 28))
	_layout.add_child(_label("체험 전용: 저장 데이터와 분리되어 보관함·GOLD·XP·시즌 기록·영입 확률이 바뀌지 않습니다.", 17,
		Color("#9fc3e6")))
	_picker = OptionButton.new()
	_picker.custom_minimum_size.y = 56
	_picker.item_selected.connect(func(index: int) -> void: select_character(_characters[index]["player_id"]))
	_layout.add_child(_picker)
	_info = _label("", 18)
	_layout.add_child(_info)
	var grid := GridContainer.new()
	grid.columns = 3
	_layout.add_child(grid)
	for id in SCENARIOS:
		var button := Button.new()
		button.text = LABELS[id]
		button.custom_minimum_size = Vector2(0, 58)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		Clubhouse.button(button)
		button.pressed.connect(open_scenario.bind(id))
		grid.add_child(button)
		_buttons[id] = button
	_stage = Control.new()
	_stage.name = "Stage"
	_stage.clip_contents = true
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.draw.connect(_draw_stage)
	_layout.add_child(_stage)
	_status = _label("", 19, Color("#ffdc81"))
	_layout.add_child(_status)
	var controls := HBoxContainer.new()
	_layout.add_child(controls)
	for value in [1.0, 0.25]:
		var button := Button.new()
		button.text = "속도 1×" if value == 1.0 else "속도 ¼×"
		button.custom_minimum_size.y = 56
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Clubhouse.button(button)
		button.pressed.connect(set_speed.bind(value))
		controls.add_child(button)
	var back := Button.new()
	back.text = "개발자 메뉴로"
	back.custom_minimum_size.y = 56
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Clubhouse.button(back)
	back.pressed.connect(_back)
	controls.add_child(back)


func _label(text: String, font_size: int, colour := Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label


func _back() -> void:
	close_scenario()
	back_requested.emit()
	queue_free()


# --- Match scenarios ---------------------------------------------------------------------------------------------

func _open_match(id: String) -> bool:
	var clubs := sandbox(catalog, selected)
	if clubs.has("error"):
		_status.text = clubs["error"]
		scenario = ""
		return false
	_hero_card = clubs["card_id"]
	_screen = PlayMatchScreen.instantiate()
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_screen)
	# No match_completed connection, growth or tactics: the result goes nowhere.
	_screen.setup(clubs["home"], clubs["away"], catalog)
	_screen.back_requested.connect(_match_closed)
	_layout.hide()
	_screen.launch_mode("auto" if id == "auto" else "manual")
	if id == "home_run":
		# The away half plays at 4× until the character's first at-bat.
		_screen._set_speed(2)
	_status.text = LABELS[id]
	set_process(id == "home_run")
	return true


func _match_closed() -> void:
	_screen = null
	close_scenario()


## Home-run scenario: on each direct at-bat the character swings at the first strike when the ball reaches the
## plate, after the lab has picked the swing's random seed so that the engine's own judgement gives a home run
## (as tests/direct_batting_capture.gd does). Other batters continue automatically. Sandbox only.
func _drive_home_run() -> void:
	if not is_instance_valid(_screen):
		return
	var batting: Control = _screen._batting_screen
	if not is_instance_valid(batting) or not batting.is_visible_in_tree() or batting._leaving:
		return
	if _hooked != batting:
		_hooked = batting
		batting.clock = func() -> int: return _now
	var game: Object = batting._game
	if game == null:
		return
	if batting.batter_card_id() != _hero_card:
		batting._auto_continue()
		return
	if game.phase != game.Phase.FLIGHT or batting._recorded or game.pitch.is_empty():
		return
	var elapsed := float(_now - batting._pitch_start) / 1000000.0
	if not game.in_zone(game.pitch["target"]) or elapsed - game.preparation() < float(game.pitch["flight"]):
		return
	seek_home_run(game, elapsed)
	batting._swing()
	if game.last.get("outcome", "") == "home_run":
		_home_runs += 1
		_status.text = "홈런 · 직접 타격 세리머니와 컷인 재생 중 (체험 경기, 저장 안 함)"


## Picks the swing's random seed so that swing(elapsed) gives a home run, leaving the at-bat state unchanged.
static func seek_home_run(game: Object, elapsed: float) -> bool:
	var keys := ["phase", "balls", "strikes", "last", "_outcome", "_timing", "_pitches"]
	var saved := {}
	for key in keys:
		var value: Variant = game.get(key)
		saved[key] = value.duplicate(true) if value is Dictionary else value
	for trial in range(1, 5000):
		game._rng.seed = trial
		game.swing(elapsed)
		var found: bool = game.last.get("outcome", "") == "home_run"
		for key in keys:
			game.set(key, saved[key].duplicate(true) if saved[key] is Dictionary else saved[key])
		if found:
			game._rng.seed = trial
			return true
	return false


# --- Broadcast stage scenarios ------------------------------------------------------------------------------------

func _stage_position(item: Dictionary) -> String:
	return "P" if item.get("role", "") == "pitcher" else str(item.get("position", ""))


func _open_field(id: String) -> void:
	if is_instance_valid(_field):
		_field.queue_free()
	var item := entry()
	var side := "home"
	_field = Broadcast.new()
	_field.name = "LabField"
	_field.stadium_view = true
	_field.immersive = true
	_field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.add_child(_field)
	_field.set_kits(Palette.match_kits(LAB_CLUB, true, OPPONENT, false))
	var positions := {_stage_position(item): HERO}
	_field.set_roster({side: {"players": {HERO: selected}, "positions": positions}, "away": {"players": {}, "positions": {}}})
	_field.batting_half = 1 if id == "running" or (id == "broadcast" and item.get("role", "") == "batter") else 0
	if id == "broadcast":
		# The stage winds the pitcher up ahead of the next play, as the play screen's timer lets it.
		_field.next_play_in = func() -> float: return _clock if scenario == "broadcast" else -1.0
	_loops += 1
	_match = "lab-%s-%s-%d" % [id, selected, _loops]
	_step = 0
	_field.show_snapshot(_match, 0, PackedStringArray(EMPTY), _labels())
	_clock = PLAY_GAP


func _labels() -> Dictionary:
	var labels := {HERO: entry().get("name", "")}
	for index in MATES.size():
		labels[MATES[index]] = "동료 %d" % (index + 1)
	return labels


func _next_play() -> void:
	if scenario == "broadcast":
		var batting: bool = entry().get("role", "") == "batter"
		var outcome: String = LOOP_OUTCOMES[_step % LOOP_OUTCOMES.size()]
		_step += 1
		_status.text = "중계 투구 반복 %d · %s · %s" % [_step, {"strikeout": "삼진 (포구)", "out": "타구 아웃"}[outcome],
			"타격" if batting else "투구"]
		_show_play(_field._play + 1, outcome, HERO if batting else "lab-batter", "lab-pitcher" if batting else HERO,
			EMPTY, EMPTY, [], LOOP_MOTION / speed)
		_clock = LOOP_CYCLE / speed
		return
	if scenario == "running":
		if _step >= RUN_PLAYS.size():
			_open_field("running")
			return
		var play: Array = RUN_PLAYS[_step]
		_step += 1
		_status.text = "주루 %d/%d · %s" % [_step, RUN_PLAYS.size(), play[0]]
		_show_play(_field._play + 1, play[1], play[2], "lab-pitcher", play[3], play[4], play[5])
		return
	# Fielding: skip (without motion) to the next play number whose replay sends the ball to the character.
	var position := _stage_position(entry())
	var outcome := "out"
	if position in ["P", "C"]:
		outcome = "strikeout"
	elif position in HIT_CHASERS and _step % 2 == 1:
		outcome = "single"
	var play: int = _field._play + 1
	if outcome != "strikeout":
		var chasers: Array = OUT_CHASERS if outcome == "out" else HIT_CHASERS
		# Same choice as BroadcastField._chaser() (tests/character_lab_test.gd checks they agree).
		while chasers[absi(hash("%s:%d" % [_match, play])) % chasers.size()] != position and play < _field._play + 200:
			_field.show_snapshot(_match, play, PackedStringArray(EMPTY), _labels())
			play += 1
	_step += 1
	var caption: String = {"out": "타구 처리 · 아웃", "single": "외야 안타 · 타구 쫓기", "strikeout": "투구·포구 · 삼진"}[outcome]
	_status.text = "수비 %d · %s (%s)" % [_step, caption, position]
	_show_play(play, outcome, "lab-batter-%d" % _step, HERO if position == "P" else "lab-pitcher", EMPTY,
		[("lab-batter-%d" % _step) if outcome == "single" else "", "", ""], [])


func _show_play(play: int, outcome: String, batter: String, pitcher: String, before: Array, after: Array,
		scorers: Array, seconds := PLAY_SECONDS / speed) -> void:
	var event := {"outcome": outcome, "half": _field.batting_half, "batter_id": batter, "pitcher_id": pitcher,
		"bases_before": PackedStringArray(before), "bases_after": PackedStringArray(after),
		"scorers": PackedStringArray(scorers), "half_ended": false}
	_field.set_matchup(batter, pitcher)
	_field.show_snapshot(_match, play, PackedStringArray(after), _labels(), event, seconds)
	_clock = seconds + PLAY_GAP


# --- Pitch and swing loop (direct batting view) ------------------------------------------------------------------

func _open_pitch_loop() -> void:
	var kits := Palette.match_kits(LAB_CLUB, true, OPPONENT, false)
	_field = BattingField.new()
	_field.name = "LabBattingField"
	_field.live_framing = true
	_field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.add_child(_field)
	_field.set_venue(LIVE_STADIUM, LIVE_ZOOM)
	_field.dress(kits["home"], kits["away"])
	if entry().get("role", "") == "batter":
		_field.set_batter(selected, kits["home"])
	elif entry().get("role", "") == "pitcher":
		# PB-INTEGRATION-007: a pitcher is checked on the 2.5D pitcher (its look and signature motion).
		_field.set_pitcher(selected, kits["away"])
	_step = 0
	_loops += 1
	_new_pitch(false)


## Starts the next pitch of the loop; a finished at-bat starts a fresh one (in memory only).
func _new_pitch(lead: bool) -> void:
	if _pitching == null or _pitching.phase == Practice.Phase.COMPLETE:
		_pitching = Practice.new()
		var config: Variant = JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG))
		var type: String = Practice.PITCH_TYPES[_loops % Practice.PITCH_TYPES.size()]
		_loops += 1
		_pitching.begin(config, {"seed": 7 + _loops, "pitch_type": type, "card_id": "lab-card",
			"batter_skills": {"contact": 60, "power": 60, "discipline": 60},
			"pitcher_skills": {"velocity": 60, "control": 60, "stamina": 60},
			"match_state": {"outs": 0, "bases": ["", "", ""]}, "tactic": "contact"})
	if not _pitching.next_pitch():
		_pitching = null
		return
	_field.begin_pitch(lead)
	_elapsed = 0.0
	_resolved = -1.0


func _update_pitch_loop(delta: float) -> void:
	if _pitching == null:
		_new_pitch(false)
		if _pitching == null:
			return
	_elapsed += delta * speed
	_pitching.advance(_elapsed)
	var mode: String = PITCH_LOOP[_step % PITCH_LOOP.size()]
	var flight := float(_pitching.pitch["flight"])
	if mode == "swing" and _pitching.phase == Practice.Phase.FLIGHT and _pitching.last.is_empty() \
			and _elapsed - _pitching.preparation() >= flight:
		_pitching.swing(_elapsed)
	if _resolved < 0.0 and not _pitching.last.is_empty():
		_resolved = _elapsed
	var feedback := _elapsed - _resolved if _resolved >= 0.0 else 0.0
	_field.next_pitch_in = maxf(0.0, NEXT_PITCH - feedback) if _resolved >= 0.0 else -1.0
	var swung: bool = _resolved >= 0.0 and not str(_pitching.last.get("timing", "")).is_empty()
	_field.render(_pitching, _elapsed, feedback, feedback if swung else -1.0)
	var kind: String = _pitching.last.get("kind", "")
	_status.text = "투구·타격 반복 %d구 · %s · %s%s" % [_step + 1, tr(_pitching.pitch["type"].to_upper()),
		"제때 스윙" if mode == "swing" else "지켜보기", "" if kind.is_empty() else " → " + kind]
	if _resolved >= 0.0 and feedback >= NEXT_PITCH:
		_step += 1
		_new_pitch(true)


# --- Close-up effects -------------------------------------------------------------------------------------------

func _open_effects() -> void:
	_batter = DirectBatter.new()
	_batter.name = "LabBatter"
	_stage.add_child(_batter)
	_batter.setup(selected, Palette.match_kits(LAB_CLUB, true, OPPONENT, false)["home"])
	_cut_in = CutIn.new()
	_cut_in.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.add_child(_cut_in)
	_arrange_close_up()
	_clock = 0.0
	_step = 0
	_cut_in_played = false


func _arrange_close_up() -> void:
	if _batter == null or _stage.size.y < 2.0:
		return
	_batter.arrange(_crossing(), Vector2(0.102, 0.077) * _stage.size.y, _stage.size)


func _crossing() -> Vector2:
	return Vector2(_stage.size.x * 0.5, _stage.size.y * 0.66)


func _take_length(take: Array) -> float:
	var after := 1.4
	if take[2] == "home_run":
		after = maxf(_batter.ceremony_seconds(), 3.0) + 0.4
	elif take[1] == "swinging_strike":
		after = 1.2
	return PREPARATION + FLIGHT + after


## State for DirectBatter.update() at `time` seconds into a take: a fixed pitch, the swing on time.
func effect_state(take: Array, time: float) -> Dictionary:
	var state := {"elapsed": time, "preparation": PREPARATION, "flight": FLIGHT, "idle": time, "target": Vector2.ZERO,
		"contact": _crossing()}
	var playback := time - PREPARATION - FLIGHT
	if playback >= 0.0:
		state.merge({"playback": playback, "kind": take[1], "outcome": take[2], "input_time": FLIGHT,
			"feedback": playback})
	return state


func _update_effects(delta: float) -> void:
	if _batter.rig == null:
		return
	_arrange_close_up()
	var take: Array = EFFECT_TAKES[_step % EFFECT_TAKES.size()]
	_clock += delta * speed
	if _clock >= _take_length(take):
		_clock = 0.0
		_step += 1
		_cut_in_played = false
		take = EFFECT_TAKES[_step % EFFECT_TAKES.size()]
	_status.text = "전용 이펙트 · %s" % take[0]
	_batter.effects_enabled = true
	_batter.update(effect_state(take, _clock))
	if take[2] == "home_run" and not _cut_in_played and _clock >= PREPARATION + FLIGHT:
		_cut_in_played = true
		var item := entry()
		_cut_in.play({"kind": "home_run", "outcome": "home_run", "cut_in": true, "motion": 1.6, "hold": 2.8, "runs": 1,
			"half": 1}, {"name": item.get("name", ""), "kit": Palette.match_kits(LAB_CLUB, true, OPPONENT, false)["home"],
			"home_runs": 1, "inning": 1, "bottom": true, "cut_in_art": _batter.cut_in_art()})
		_cut_in.set_process(false)
	if _cut_in.is_processing() == false and not _cut_in._cue.is_empty():
		_cut_in._process(delta * speed)
	_stage.queue_redraw()


func _draw_stage() -> void:
	if scenario != "effects" or _batter == null:
		return
	var rect := Rect2(Vector2.ZERO, _stage.size)
	_stage.draw_rect(rect, Color("#1d3b2a"))
	_stage.draw_rect(Rect2(0, 0, rect.size.x, rect.size.y * 0.45), Color("#13243a"))
	# The ball: in from the pitcher, then away after contact (display only).
	var take: Array = EFFECT_TAKES[_step % EFFECT_TAKES.size()]
	var since := _clock - PREPARATION
	var crossing := _crossing()
	var release := Vector2(rect.size.x * 0.5, rect.size.y * 0.3)
	var radius := rect.size.y * 0.012
	if since >= 0.0 and since < FLIGHT:
		var share := since / FLIGHT
		_stage.draw_circle(release.lerp(crossing, share), radius * lerpf(0.5, 1.0, share), Color.WHITE)
	elif since >= FLIGHT and take[1] == "ball_in_play" and since < FLIGHT + 1.0:
		var away := (since - FLIGHT) / 1.0
		_stage.draw_circle(crossing.lerp(Vector2(rect.size.x * 0.62, -radius * 4), away), radius * lerpf(1.0, 0.3, away), Color.WHITE)


# --- Frame loop ----------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_now = Time.get_ticks_usec()
	match scenario:
		"home_run":
			_drive_home_run()
		"pitch_bat":
			if is_instance_valid(_field) and _field.size.y >= 2.0:
				_update_pitch_loop(delta)
		"running", "fielding", "broadcast":
			if not is_instance_valid(_field) or _field.size.y < 2.0:
				return
			_clock -= delta
			if _clock <= 0.0 and not _field.is_replaying():
				_next_play()
		"effects":
			if is_instance_valid(_batter):
				_update_effects(delta)
