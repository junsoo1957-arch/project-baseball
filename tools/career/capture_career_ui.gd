extends SceneTree
## PB-UI-006: screenshots of the player-career screens in fixed states, opened through the real lobby route.
## Each state gets its own save folder built with the career store's own steps (or a checked-in test save), so the
## same command gives the same pictures before and after a UI change. Display only; nothing here changes rules.
##   godot --path . --rendering-driver opengl3 --script res://tools/career/capture_career_ui.gd -- --out=/abs/dir
##   [--size=720x1280] [--only=home_amateur,story_joker] [--scroll=400 (also the scrolled page and its end)]
## PB-UI-007 --tour: after each shot, drag the page with injected touches (finger shown as a dot) down to its last
## line and back to the top. Record it with --write-movie out.avi --fixed-fps 30 before the "--".

const Main = preload("res://scenes/main/main.tscn")
const Store = preload("res://scripts/infrastructure/career_store.gd")
const Setup = preload("res://scripts/services/career_setup.gd")
const League = preload("res://scripts/services/career_league.gd")
const Auto = preload("res://scripts/services/auto_match.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const PRO_V4 := "res://tests/fixtures/pb_career_004/pro_home.json"
const PRO_V5 := "res://tests/fixtures/pb_career_005/completed_debut.json"
const DRAFT_D7 := "res://tests/fixtures/pb_integration_012/draft_ready.json"
const PLAYER := {"name": "정하준", "number": 11, "position": "SS", "throws": "R", "bats": "R",
	"appearance": "navy", "talent": "balanced", "background": "unknown", "goal": "team"}
const STATES := ["home_amateur", "home_match_day", "home_pro_prep", "home_pro_match", "story_joker", "story_phantom",
	"story_encore", "story_closing", "story_pro_plan"]
## PB-UI-006-R2: every other career screen. Draft states start from the checked-in Build 32 D7 save so the club and
## terms are the same in every run; the pro season states play real games with the existing engine.
const R2_STATES := ["opening", "opening_story", "creation", "profile_amateur", "training_result", "result_day1",
	"result_day3", "closing_talk", "result_final", "draft_wait", "draft_offer", "draft_confirm", "draft_retry", "tryout_ready",
	"tryout_offer", "contract_signed", "welcome_club", "welcome_uniform", "welcome_coach", "profile_pro", "pro_debut",
	"pro_rivals", "season_report", "season_renewal", "report_amateur", "report_pro"]
## Screen-only steps after the career opens (no store change): method and argument on the career screen.
const VIEW_STEPS := {"profile_amateur": ["_open_profile", ""], "profile_pro": ["_open_profile", ""],
	"closing_talk": ["_open_scene", "closing"], "pro_debut": ["_open_pro_story", "debut"],
	"pro_rivals": ["_open_pro_story", "rivals"], "report_amateur": ["open_training_report", ""],
	"report_pro": ["open_training_report", ""]}

var _receipt_id := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := {}
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=", true, 1)
		args[pair[0]] = pair[1] if pair.size() > 1 else ""
	var out: String = args.get("out", "")
	if out.is_empty():
		push_error("--out=DIR is required")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	var size_text: String = args.get("size", "720x1280")
	root.size = Vector2i(int(size_text.get_slice("x", 0)), int(size_text.get_slice("x", 1)))
	var every: Array = STATES + R2_STATES
	var wanted: PackedStringArray = PackedStringArray(every) if not args.has("only") else args["only"].split(",")
	var failed := 0
	for state in wanted:
		var directory := "user://pb-ui-006-capture/" + state
		_clear(directory)
		if not _prepare(state, directory):
			push_error("Could not prepare " + state)
			failed += 1
			continue
		var main := Main.instantiate()
		main.save_directory = "user://pb-ui-006-capture/manager"
		main.career_directory = directory
		root.add_child(main)
		await _frames(45 if args.has("tour") else 8)
		(main.get_node("%Lobby").get_node("%Career") as Button).pressed.emit()
		await _frames(4)
		if state == "draft_confirm":
			main._career_screen._confirm_offer("%s:offer:0" % main._career_screen._store.state()["athlete"]["id"], true)
		var step: Array = VIEW_STEPS.get(state, [])
		if not step.is_empty() and main._career_screen.has_method(step[0]):
			if str(step[0]) in ["_open_profile", "open_training_report"]:
				main._career_screen.call(step[0])
			else:
				main._career_screen.call(step[0], step[1])
		await _frames(30)
		# PB-UI-007: let the story entrance (speaker, box, typed lines, choices) finish before the shot.
		await create_timer(2.5).timeout
		var image := root.get_texture().get_image()
		image.save_png(out.path_join(state + ".png"))
		# PB-UI-007 --scroll=N: also capture the page scrolled by N pixels (the header folds), and its last screen.
		var scroller := main._career_screen.find_child("CareerScroll", true, false) as ScrollContainer
		if args.has("scroll") and scroller != null:
			scroller.scroll_vertical = int(args["scroll"])
			await _frames(6)
			root.get_texture().get_image().save_png(out.path_join(state + "-scrolled.png"))
			scroller.scroll_vertical = int(scroller.get_v_scroll_bar().max_value)
			await _frames(6)
			root.get_texture().get_image().save_png(out.path_join(state + "-end.png"))
		# PB-UI-009: the growth result is a separate screen; also capture its last screen.
		var report: Node = main._career_screen.get_node_or_null("GrowthResult")
		if report != null:
			report.finish()
			var area := report.find_child("Scroll", true, false) as ScrollContainer
			area.scroll_vertical = int(area.get_v_scroll_bar().max_value)
			await _frames(6)
			root.get_texture().get_image().save_png(out.path_join(state + "-end.png"))
		if args.has("tour"):
			await _touch_tour(main._career_screen.find_child("CareerScroll", true, false) as ScrollContainer)
		print("CAPTURED ", state, " stage=", main._career_screen._store.state().get("stage"),
			" pending=", main._career_screen._store.pending_dialogue())
		main.queue_free()
		await _frames(4)
	quit(failed)


func _prepare(state: String, directory: String) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	if state in R2_STATES:
		return _prepare_r2(state, directory)
	if state.begins_with("home_pro") or state == "story_pro_plan":
		var source := PRO_V5 if state == "home_pro_match" else PRO_V4
		var file := FileAccess.open(directory.path_join(Store.FILE), FileAccess.WRITE)
		file.store_string(FileAccess.get_file_as_string(source))
		file.close()
		var saved := Store.new(directory)
		saved.open()
		return saved.state().get("stage") == "pro_home" and (state != "home_pro_prep" or saved.pro_plan("balance"))
	var store := Store.new(directory)
	store.open()
	if not (store.opening_step(true) and store.register_athlete(PLAYER)):
		return false
	if state == "home_amateur":
		return true
	if not (store.train("contact") and store.prepare_match()):
		return false
	if state == "story_joker":
		return true
	if state == "home_match_day":
		return store.choose_dialogue("joker", "friend")
	if not (store.choose_dialogue("joker", "friend") and store.complete_match(_receipt(store, 4, 2))
			and store.next_training() and store.train("rest") and store.prepare_match()):
		return false
	if state == "story_phantom":
		return true
	if not (store.choose_dialogue("phantom", "respect") and store.complete_match(_receipt(store, 4, 1))
			and store.next_training()):
		return false
	if state == "story_encore":
		return true
	return store.choose_dialogue("encore", "identity") and store.train("rest") and store.prepare_match() \
		and store.train("power") and store.prepare_match() and store.complete_match(_receipt(store, 4, 2))


func _prepare_r2(state: String, directory: String) -> bool:
	if state == "report_pro":
		# PB-UI-009: the Build 32 pro save, plan chosen, then two real preparation days.
		var pro_store := _copy(PRO_V4, directory)
		if not pro_store.pro_plan("balance"):
			return false
		var day := int(pro_store.state()["pro"]["day"])
		return pro_store.pro_train("contact", day) and pro_store.pro_train("power", day + 1)
	if state in ["draft_wait", "draft_offer", "draft_confirm", "draft_retry", "tryout_ready", "tryout_offer", "contract_signed",
			"welcome_club", "welcome_uniform", "welcome_coach", "season_renewal"]:
		var draft := _copy(DRAFT_D7, directory)
		if state == "draft_wait":
			return true
		if not draft.resolve_draft():
			return false
		var offer_id := "%s:offer:0" % draft.state()["athlete"]["id"]
		if state in ["draft_offer", "draft_confirm"]:
			return true
		if state in ["draft_retry", "tryout_ready", "tryout_offer"]:
			if not draft.answer_offer(offer_id, false):
				return false
			if state == "draft_retry":
				return true
			if not draft.start_tryout():
				return false
			return state == "tryout_ready" or draft.complete_match(_receipt(draft, 4, 2))
		if not draft.answer_offer(offer_id, true):
			return false
		if state == "contract_signed":
			return true
		if not draft.begin_pro_welcome():
			return false
		if state == "welcome_club":
			return true
		if not draft.advance_pro_welcome():
			return false
		if state == "welcome_uniform":
			return true
		if not draft.advance_pro_welcome():
			return false
		if state == "welcome_coach":
			return true
		if not (draft.advance_pro_welcome() and draft.pro_plan("recover")):
			return false
		for year in 2:
			for game in 8:
				var day := int(draft.state()["pro"]["day"])
				if not (draft.pro_train("rest", day) and draft.pro_train("rest", day + 1)
						and draft.complete_match(_receipt(draft, 4, 0))):
					return false
			if year == 0 and not (draft.season_goal("debut") and draft.next_pro_season(1)):
				return false
		return draft.state()["season"]["offer"].get("status") == "open"
	if state in ["profile_pro", "pro_debut", "pro_rivals", "season_report"]:
		var pro := _copy(PRO_V5, directory)
		var rounds := {"profile_pro": 2, "pro_debut": 0, "pro_rivals": 2, "season_report": 8}[state] as int
		for round_index in rounds:
			var day := int(pro.state()["pro"]["day"])
			if not (pro.pro_train("rest", day) and pro.pro_train("rest", day + 1)):
				return false
			var row := _real_receipt(pro)
			if row.is_empty() or not pro.complete_match(row):
				return false
		return pro.state()["season"]["archive"].size() == 1 if state == "season_report" else true
	var store := Store.new(directory)
	store.open()
	if state == "opening":
		return true
	if state == "opening_story":
		return store.opening_step() and store.opening_step()
	if not store.opening_step(true):
		return false
	if state == "creation":
		return true
	if not store.register_athlete(PLAYER):
		return false
	if state == "profile_amateur":
		return store.train("power") and store.prepare_match() and store.choose_dialogue("joker", "friend")
	if not store.train("contact"):
		return false
	if state == "training_result":
		return true
	if state == "report_amateur":
		# D0 contact, D2 rest, D4 power: three saved training days for the graph.
		return store.prepare_match() and store.choose_dialogue("joker", "friend") \
			and store.complete_match(_receipt(store, 4, 2)) and store.next_training() and store.train("rest") \
			and store.prepare_match() and store.choose_dialogue("phantom", "respect") \
			and store.complete_match(_receipt(store, 4, 1)) and store.next_training() \
			and store.choose_dialogue("encore", "identity") and store.train("power")
	if not (store.prepare_match() and store.choose_dialogue("joker", "friend")
			and store.complete_match(_receipt(store, 4, 2))):
		return false
	if state == "result_day1":
		return true
	if not (store.next_training() and store.train("rest") and store.prepare_match()
			and store.choose_dialogue("phantom", "respect") and store.complete_match(_receipt(store, 4, 1))):
		return false
	if state == "result_day3":
		return true
	if not (store.next_training() and store.choose_dialogue("encore", "identity") and store.train("rest")
			and store.prepare_match() and store.train("power") and store.prepare_match()
			and store.complete_match(_receipt(store, 4, 2))):
		return false
	if state == "closing_talk":
		return true
	return store.choose_dialogue("closing", "hope")


func _copy(source: String, directory: String) -> Store:
	var file := FileAccess.open(directory.path_join(Store.FILE), FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(source))
	file.close()
	var store := Store.new(directory)
	store.open()
	return store


## One scheduled pro game played to the end by the existing auto engine (same route as career_season_test).
func _real_receipt(store: Store) -> Dictionary:
	var fixture := Setup.fixture(store.state())
	if fixture.is_empty():
		return {}
	var away: bool = fixture.get("career_away", false)
	var game := Auto.new()
	if not game.start_match(fixture["home"], fixture["away"], fixture["catalog"], _json("res://data/config/match_config.json"),
			_json("res://data/config/plate_appearance_config.json"), _json(Catalog.TEST_SCHEMA), store.fixture_seed(), "auto",
			_json("res://data/config/match_intervention_config.json"), ""):
		return {}
	if not game.finish_match():
		return {}
	var side := Match.TeamSide.AWAY if away else Match.TeamSide.HOME
	var other := Match.TeamSide.HOME if away else Match.TeamSide.AWAY
	var for_runs := game.score(side)
	var against := game.score(other)
	var line: Dictionary = game.team_state(side)["records"][fixture["card_id"]]
	var record := {}
	for key in Store.RECORD_KEYS:
		record[key] = int(line.get(key, 0))
	return {"fixture": store.fixture_key(), "match_id": game.state()["match_id"], "away": away, "runs_for": for_runs,
		"runs_against": against, "record": record, "league_match": League.snapshot(game),
		"result": "WIN" if for_runs > against else ("LOSS" if for_runs < against else "DRAW")}


func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _receipt(store: Store, sample: int, success: int) -> Dictionary:
	_receipt_id += 1
	var record := {}
	for key in Store.RECORD_KEYS:
		record[key] = 0
	record.merge({"plate_appearances": sample, "at_bats": sample, "hits": success, "runs_batted_in": 1}, true)
	return {"fixture": store.fixture_key(), "match_id": "%032d" % _receipt_id, "result": "WIN",
		"runs_for": 5, "runs_against": 3, "record": record}


func _clear(directory: String) -> void:
	var path := ProjectSettings.globalize_path(directory)
	if not DirAccess.dir_exists_absolute(path):
		return
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))


## Drags the page up with a finger until its last line shows, rests there, then drags it back to the top.
func _touch_tour(scroller: ScrollContainer) -> void:
	if scroller == null:
		return
	var finger := Finger.new()
	var layer := CanvasLayer.new()
	layer.layer = 128
	layer.add_child(finger)
	root.add_child(layer)
	var screen := root.get_visible_rect().size
	var low := Vector2(screen.x * 0.62, screen.y * 0.78)
	var high := Vector2(screen.x * 0.62, screen.y * 0.36)
	var bottom := func() -> bool: return scroller.scroll_vertical >= int(scroller.get_v_scroll_bar().max_value - scroller.size.y) - 1
	for pass_index in 12:
		if bottom.call():
			break
		await _finger_drag(finger, low, high, 26, 8)
		await _frames(12)
	print("TOUR bottom reached=", bottom.call(), " scroll=", scroller.scroll_vertical)
	await _frames(60)
	for pass_index in 12:
		if scroller.scroll_vertical <= 0:
			break
		await _finger_drag(finger, high, low, 20, 6)
		await _frames(8)
	await _frames(45)
	layer.queue_free()


func _finger_drag(finger: Finger, from: Vector2, to: Vector2, steps: int, hold: int) -> void:
	finger.at = from
	_finger_event(from, true)
	await process_frame
	for step in range(1, steps + 1):
		var event := InputEventScreenDrag.new()
		event.index = 0
		event.position = root.get_final_transform() * from.lerp(to, float(step) / steps)
		event.relative = root.get_final_transform().basis_xform((to - from) / steps)
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		finger.at = from.lerp(to, float(step) / steps)
		await process_frame
	await _frames(hold)
	_finger_event(to, false)
	finger.at = Vector2(-200, -200)
	await process_frame


func _finger_event(point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = root.get_final_transform() * point
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## A translucent dot where the injected finger is, so a recording shows the touch.
class Finger extends Control:
	var at := Vector2(-200, -200):
		set(value):
			at = value
			queue_redraw()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_circle(at, 30.0, Color(1, 1, 1, 0.45))
		draw_circle(at, 30.0, Color(0.06, 0.13, 0.25, 0.8), false, 3.0, true)


func _frames(count: int) -> void:
	for i in count:
		await process_frame
