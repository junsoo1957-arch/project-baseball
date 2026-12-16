extends SceneTree
## PB-UI-006 (R1 and R2): every career screen (opening, creation, home, profile, results, draft, contract, pro entry,
## story conversations and the season report) drives the same store steps through the same button names, draws only
## flat styles, fits the 720 px portrait width, tags review-only figures and never changes the save by being drawn.

const Main = preload("res://scenes/main/main.tscn")
const Store = preload("res://scripts/infrastructure/career_store.gd")
const Setup = preload("res://scripts/services/career_setup.gd")
const PRO_V4 := "res://tests/fixtures/pb_career_004/pro_home.json"
const PRO_V5 := "res://tests/fixtures/pb_career_005/completed_debut.json"
const DRAFT_D7 := "res://tests/fixtures/pb_integration_012/draft_ready.json"
const PLAYER := {"name": "정하준", "number": 11, "position": "SS", "throws": "R", "bats": "R",
	"appearance": "navy", "talent": "balanced", "background": "unknown", "goal": "team"}
const PRESENTATION := "res://data/ui/career_presentation.json"
var _failures := 0
var _base: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(720, 1280)
	_base = "user://pb-ui-006-test-" + Crypto.new().generate_random_bytes(8).hex_encode()
	_presentation_data()
	await _amateur_flow()
	await _pitcher_home()
	await _pro_flow()
	await _mentor_flow()
	await _opening_and_creation()
	await _tournament_end()
	await _draft_and_contract()
	await _draft_retry()
	await _season_pages()
	await _compact_viewports()
	print("PB-UI-006 career home and story views: failures=%d" % _failures)
	quit(int(_failures > 0))


func _presentation_data() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PRESENTATION))
	_check(data is Dictionary, "presentation JSON parses")
	if not data is Dictionary:
		return
	for key in data["backgrounds"]:
		_check(ResourceLoader.exists(data["backgrounds"][key]), "background exists: " + key)
	_check(not str(data.get("provisional", {}).get("short", "")).is_empty()
		and not str(data["provisional"].get("contract", "")).is_empty(), "provisional tag texts")
	for scene in ["joker", "phantom", "encore", "closing", "pro_plan", "mentor", "club_staff", "pro_coach"]:
		var look: Dictionary = data["scenes"].get(scene, {})
		_check(not look.is_empty() and data["backgrounds"].has(look.get("background", "")), "scene look: " + scene)
		_check(load("res://scripts/ui/characters/character_skins.gd").has_skin(look.get("skin", "")),
			"scene skin exists: " + scene)


func _amateur_flow() -> void:
	var directory := _base.path_join("amateur")
	var store := Store.new(directory)
	store.open()
	_check(store.opening_step(true) and store.register_athlete(PLAYER), "fresh D0 profile")
	var main := await _open(directory)
	var career: Control = main._career_screen
	var saved: Dictionary = career._store.state()
	_check(_mode(career) == "home" and _has(career, "CareerHero") and _has(career, "LeaveCareer"), "D0 opens the new home")
	for action in ["contact", "power", "discipline", "balanced_training", "rest"]:
		_check(_has(career, "Training_" + action), "training tile " + action)
	_flat_and_fitting(career, "amateur home")
	career._render()
	_check(career._store.state() == saved, "drawing the home does not change the save")
	_press(career, "OpenProfile")
	_check(_mode(career) == "profile" and _has(career, "Provisional") and career._store.state() == saved,
		"profile opens from the home and changes nothing")
	_flat_and_fitting(career, "amateur profile")
	_press(career, "CloseProfile")
	_check(_mode(career) == "home", "profile returns home")
	_press(career, "Training_contact")
	_check(career._store.state()["stage"] == "training_result" and _mode(career) == "page"
		and _has(career, "Provisional") and _has(career, "CareerDock"), "training result page with tagged changes")
	_flat_and_fitting(career, "training result")
	_press(career, "PrepareMatch")
	await process_frame
	_check(career._store.pending_dialogue() == "joker" and _mode(career) == "story", "joker conversation opens full screen")
	_check(_has(career, "Speaker") and _has(career, "StoryDock") and _has(career, "LeaveCareer"), "story frame parts")
	for id in ["friend", "rival", "effort"]:
		_check(_has(career, "Story_" + id), "story choice " + id)
	_flat_and_fitting(career, "story")
	_check(_inside(career, "StoryDock"), "dialogue dock inside the screen")
	_press(career, "Story_friend")
	_check(_has(career, "StoryContinue"), "choice feedback is shown")
	_press(career, "StoryContinue")
	await process_frame
	_check(career._store.state()["tournament"]["choices"].get("joker") == "friend", "choice saved by the store")
	_check(_mode(career) == "home" and _has(career, "LaunchCareerDirect") and _has(career, "LaunchCareerMatch"),
		"match day home offers direct and auto")
	_flat_and_fitting(career, "match day home")
	var match_ready: Dictionary = career._store.state()
	var manager_before: Dictionary = main._store.snapshot()
	_press(career, "LaunchCareerDirect")
	await process_frame
	var direct: Control = career._match_screen
	var direct_started: bool = is_instance_valid(direct) and direct._fixed_mode == "manual" and direct._game.is_active()
	_check(direct_started, "direct button launches the existing career match")
	if direct_started:
		direct.get_node("%Back").pressed.emit()
		await process_frame
		_check(career._store.state() == match_ready and _mode(career) == "home",
			"return before completion preserves the pending match and the new home")
		_press(career, "LaunchCareerMatch")
		await process_frame
		var auto: Control = career._match_screen
		var auto_started: bool = is_instance_valid(auto) and auto._fixed_mode == "auto" and auto._game.is_active()
		_check(auto_started, "auto button launches the existing career match")
		if auto_started:
			auto.get_node("%Finish").pressed.emit()
			for frame in 240:
				if not auto._finishing:
					break
				await process_frame
			auto.get_node("%Back").pressed.emit()
			await process_frame
			_check(_has(career, "StoryContinue"), "completed match opens the postgame dialogue")
			_press(career, "StoryContinue")
			var completed: Dictionary = career._store.state()
			_check(completed["stage"] == "complete" and completed["progress"]["games"] == 1
				and _has(career, "NextCareerTraining"), "auto match settles once and opens the new result screen")
			_check(main._store.snapshot() == manager_before, "career match does not alter the manager profile")
	_press(career, "LeaveCareer")
	await process_frame
	_check(main.get_node("%Lobby").is_visible_in_tree(), "back to the manager lobby")
	main.queue_free()
	await process_frame


func _pitcher_home() -> void:
	var directory := _base.path_join("pitcher")
	var store := Store.new(directory)
	store.open()
	var player := PLAYER.merged({"position": "SP"}, true)
	_check(store.opening_step(true) and store.register_athlete(player) and store.train("rest")
		and store.prepare_match() and store.choose_dialogue("joker", "rival"), "pitcher reaches D1 match day")
	var main := await _open(directory)
	var career: Control = main._career_screen
	_check(_mode(career) == "home" and _has(career, "LaunchCareerMatch") and not _has(career, "LaunchCareerDirect"),
		"starting pitcher has no direct batting")
	main.queue_free()
	await process_frame


func _pro_flow() -> void:
	var directory := _base.path_join("pro")
	_copy(PRO_V4, directory)
	var main := await _open(directory)
	var career: Control = main._career_screen
	_check(_mode(career) == "story" and _has(career, "Speaker"), "EP.09 coach talk is a story view")
	for plan in ["strength", "balance", "recover"]:
		_check(_has(career, "ProPlan_" + plan), "plan choice " + plan)
	_press(career, "ProPlan_balance")
	_press(career, "StoryContinue")
	await process_frame
	_check(career._store.state()["pro"]["plan"] == "balance" and _mode(career) == "home", "plan saved, pro home shown")
	for action in ["rest", "balanced_training", "contact", "power", "discipline"]:
		_check(_has(career, "ProTrain_" + action), "pro training tile " + action)
	_flat_and_fitting(career, "pro home")
	var day := int(career._store.state()["pro"]["day"])
	_press(career, "ProTrain_rest")
	await process_frame
	# PB-UI-009: the receipt is the separate growth result screen (was a one-line notice).
	var report: Node = career.get_node_or_null("GrowthResult")
	_check(int(career._store.state()["pro"]["day"]) == day + 1 and report != null,
		"pro training advances one day and shows the receipt")
	if report != null:
		report.close()
		await process_frame
	main.queue_free()
	await process_frame


func _mentor_flow() -> void:
	var directory := _base.path_join("mentor")
	_copy(PRO_V5, directory)
	var main := await _open(directory)
	var career: Control = main._career_screen
	var saved: Dictionary = career._store.state()
	_check(_mode(career) == "home" and _has(career, "ProDebut") and _has(career, "LaunchCareerMatch") == false,
		"pro home lists the seen debut on a training day")
	_flat_and_fitting(career, "pro home with story menu")
	_press(career, "ProDebut")
	await process_frame
	_check(_mode(career) == "page" and _has(career, "BackToProHome"), "EP.11 record page")
	_flat_and_fitting(career, "EP.11 record")
	_press(career, "BackToProHome")
	await process_frame
	_check(_mode(career) == "home", "back to the new pro home")
	# EP.10 through the same call its tile makes (this save already answered it, so the tile is not offered).
	career._open_pro_story("public")
	await process_frame
	_check(_mode(career) == "story" and _has(career, "ProMentor_team") and _has(career, "BackToProHome"),
		"EP.10 opens as a story view")
	_flat_and_fitting(career, "EP.10 story")
	_press(career, "BackToProHome")
	await process_frame
	_check(_mode(career) == "home" and career._store.state() == saved, "visiting pages changes nothing")
	main.queue_free()
	await process_frame


## EP.00 pages and EP.01 creation: the preview follows the form, registration goes through the store.
func _opening_and_creation() -> void:
	var directory := _base.path_join("opening")
	var main := await _open(directory)
	var career: Control = main._career_screen
	_check(_mode(career) == "page" and _has(career, "OpeningNext") and _has(career, "OpeningSkip"), "EP.00 opening page")
	_flat_and_fitting(career, "opening")
	_press(career, "OpeningNext")
	await process_frame
	var replay: Control
	for child in career._body.get_children():
		if child.has_signal("homer_shown"):
			replay = child
	_check(replay != null and (career._shell.find_child("OpeningNext", true, false) as Button).disabled,
		"replay page waits for the scripted homer")
	_press(career, "OpeningSkip")
	await process_frame
	_check(career._store.state()["stage"] == "creation" and _has(career, "CreationPreview"), "creation shows the preview")
	_flat_and_fitting(career, "creation")
	var preview: Node = career._shell.find_child("CreationPreview", true, false)
	var name_field := career._shell.find_child("AthleteName", true, false) as LineEdit
	name_field.text = "한서윤"
	name_field.text_changed.emit(name_field.text)
	var shown := false
	for label in preview.find_children("*", "Label", true, false):
		shown = shown or (label as Label).text == "한서윤"
	_check(shown, "typed name appears on the preview")
	var appearance := career._shell.find_child("AthleteAppearance", true, false) as OptionButton
	appearance.select(1)
	appearance.item_selected.emit(1)
	_press(career, "RegisterAthlete")
	await process_frame
	var profile: Dictionary = career._store.state()
	_check(profile["stage"] == "training" and profile["athlete"]["name"] == "한서윤"
		and profile["athlete"]["appearance"] == "burgundy" and _mode(career) == "home", "registered through the form")
	main.queue_free()
	await process_frame


## D6 opens the coach's last talk before the result page and draft wait.
func _tournament_end() -> void:
	var directory := _base.path_join("final")
	var store := Store.new(directory)
	store.open()
	var ok := store.opening_step(true) and store.register_athlete(PLAYER) and store.train("contact") \
		and store.prepare_match() and store.choose_dialogue("joker", "friend") and store.complete_match(_receipt(store, 2)) \
		and store.next_training() and store.train("rest") and store.prepare_match() \
		and store.choose_dialogue("phantom", "respect") and store.complete_match(_receipt(store, 1)) \
		and store.next_training() and store.choose_dialogue("encore", "identity") and store.train("rest") \
		and store.prepare_match() and store.train("power") and store.prepare_match() \
		and store.complete_match(_receipt(store, 2))
	_check(ok, "tournament played to D6")
	_check(store.state()["stage"] == "complete" and store.pending_dialogue() == "closing", "D6 played, closing pending")
	var main := await _open(directory)
	var career: Control = main._career_screen
	_check(_mode(career) == "story" and _has(career, "Story_hope"), "final result opens the closing talk")
	_press(career, "Story_hope")
	_press(career, "StoryContinue")
	await process_frame
	_flat_and_fitting(career, "final result")
	_check(career._store.state()["tournament"]["choices"].get("closing") == "hope" and _mode(career) == "page"
		and _has(career, "EnterDraftWait") and career._scene.is_empty(), "answer saved, back to the result page")
	_press(career, "EnterDraftWait")
	await process_frame
	_check(career._store.state()["stage"] == "draft_wait" and _has(career, "ResolveCareerDraft"), "draft wait page")
	_flat_and_fitting(career, "draft wait")
	main.queue_free()
	await process_frame


## EP.07 offer with the club card and tagged terms, the confirm sheet, the contract and the EP.08 welcome talks.
func _draft_and_contract() -> void:
	var directory := _base.path_join("draft")
	_copy(DRAFT_D7, directory)
	var main := await _open(directory)
	var career: Control = main._career_screen
	_press(career, "ResolveCareerDraft")
	await process_frame
	_check(career._store.state()["stage"] == "draft_result" and _mode(career) == "page", "offer page")
	_check(_has(career, "AcceptCareerOffer") and _has(career, "WaitCareerOffer") and _has(career, "RejectCareerOffer")
		and _has(career, "Provisional"), "offer actions and tagged terms")
	_flat_and_fitting(career, "draft offer")
	var saved: Dictionary = career._store.state()
	_press(career, "AcceptCareerOffer")
	await process_frame
	var popup: ConfirmationDialog = career.find_children("*", "ConfirmationDialog", true, false).front()
	_check(popup != null and career._store.state() == saved, "accepting asks first")
	popup.get_ok_button().pressed.emit()
	await process_frame
	_check(career._store.state()["stage"] == "contract_signed" and _has(career, "BeginCareerWelcome")
		and _has(career, "Provisional"), "contract page")
	_flat_and_fitting(career, "contract")
	_press(career, "BeginCareerWelcome")
	for page in 3:
		await process_frame
		_check(_mode(career) == "story" and _has(career, "AdvanceCareerWelcome"), "EP.08 welcome talk %d" % page)
		_flat_and_fitting(career, "welcome %d" % page)
		_press(career, "AdvanceCareerWelcome")
	await process_frame
	_check(career._store.state()["stage"] == "pro_home" and _mode(career) == "story" and _has(career, "ProPlan_balance"),
		"pro entry ends on the EP.09 coach talk")
	main.queue_free()
	await process_frame


func _draft_retry() -> void:
	var directory := _base.path_join("retry")
	_copy(DRAFT_D7, directory)
	var store := Store.new(directory)
	store.open()
	_check(store.resolve_draft() and store.answer_offer("%s:offer:0" % store.state()["athlete"]["id"], false),
		"offer turned down")
	var main := await _open(directory)
	var career: Control = main._career_screen
	_check(_mode(career) == "page" and _has(career, "ScheduleCareerTryout"), "retry page")
	_flat_and_fitting(career, "draft retry")
	_press(career, "ScheduleCareerTryout")
	await process_frame
	_check(career._store.state()["stage"] == "tryout_ready" and _has(career, "LaunchCareerDirect")
		and _has(career, "LaunchCareerMatch"), "tryout page offers direct and auto")
	_flat_and_fitting(career, "tryout")
	main.queue_free()
	await process_frame


## EP.12 rivals and the season report with an open renewal (two no-debut seasons on the Build 32 D7 save).
func _season_pages() -> void:
	var directory := _base.path_join("rivals")
	_copy(PRO_V5, directory)
	var main := await _open(directory)
	var career: Control = main._career_screen
	career._open_pro_story("rivals")
	await process_frame
	_check(_mode(career) == "page" and not _has(career, "RivalChoice_self") and _has(career, "BackToSeason"),
		"EP.12 page offers no goal before the first official result")
	_flat_and_fitting(career, "rivals")
	main.queue_free()
	await process_frame
	directory = _base.path_join("season")
	_copy(DRAFT_D7, directory)
	var store := Store.new(directory)
	store.open()
	var id: String = store.state()["athlete"]["id"]
	var ok := store.resolve_draft() and store.answer_offer(id + ":offer:0", true) and store.begin_pro_welcome() \
		and store.advance_pro_welcome() and store.advance_pro_welcome() and store.advance_pro_welcome() \
		and store.pro_plan("recover")
	for year in 2:
		for game in 8:
			var day := int(store.state()["pro"]["day"])
			ok = ok and store.pro_train("rest", day) and store.pro_train("rest", day + 1) \
				and store.complete_match(_receipt(store, 0))
		if year == 0:
			main = await _open(directory)
			career = main._career_screen
			_press(career, "StoryContinue")
			_check(_mode(career) == "page" and _has(career, "NextProSeason") and _has(career, "SeasonGoal_debut")
				and _has(career, "SeasonRivals"), "season 1 report with fixed contract")
			_flat_and_fitting(career, "season report")
			_press(career, "SeasonRivals")
			await process_frame
			_press(career, "StoryContinue")
			_press(career, "RivalChoice_self")
			await process_frame
			_check(career._store.state()["season"]["rival_choice"] == "self" and _has(career, "BackToSeason"),
				"rival goal saved from the EP.12 page")
			_press(career, "BackToSeason")
			await process_frame
			main.queue_free()
			await process_frame
			store.open()
			ok = ok and store.season_goal("debut") and store.next_pro_season(1)
	_check(ok and store.state()["season"]["offer"].get("status") == "open", "two seasons played, renewal open")
	main = await _open(directory)
	career = main._career_screen
	_press(career, "StoryContinue")
	_check(_has(career, "AcceptRenewal") and _has(career, "DeclineRenewal") and _has(career, "Provisional"),
		"renewal offer with tagged terms")
	_flat_and_fitting(career, "renewal")
	_press(career, "AcceptRenewal")
	await process_frame
	_check(career._store.state()["season"]["offer"]["status"] == "accepted" and _has(career, "NextProSeason"),
		"renewal accepted through the store")
	main.queue_free()
	await process_frame


func _compact_viewports() -> void:
	var original_size := root.size
	for viewport_size: Vector2i in [Vector2i(360, 800), Vector2i(400, 580)]:
		root.size = viewport_size
		await process_frame
		var directory := _base.path_join("compact-profile-" + str(viewport_size.x))
		_copy(PRO_V5, directory)
		var main := await _open(directory)
		var manager_before: Dictionary = main._store.snapshot()
		var career: Control = main._career_screen
		var player_before: Dictionary = career._store.state()
		_check(_inside(career, "LeaveCareer"), "manager back stays inside compact home")
		_press(career, "OpenProfile")
		await process_frame
		var scroller := career._shell.find_child("CareerScroll", true, false) as ScrollContainer
		var bar := scroller.get_v_scroll_bar()
		_check(bar.max_value > bar.page, "compact profile has scrollable records")
		scroller.scroll_vertical = int(bar.max_value)
		await process_frame
		var content := career._body as VBoxContainer
		var scroll_bounds := scroller.get_global_rect()
		_check(scroller.scroll_vertical > 0 and content.get_global_rect().end.y <= scroll_bounds.end.y + 1.0,
			"compact profile scroll reaches the end of the records")
		_check(_inside(career, "CloseProfile"), "profile back stays available after scrolling")
		_check(career._store.state() == player_before and main._store.snapshot() == manager_before,
			"viewing and scrolling the new UI leaves both saves intact")
		_press(career, "CloseProfile")
		_press(career, "LeaveCareer")
		await process_frame
		_check(main.get_node("%Lobby").is_visible_in_tree(), "compact profile route returns to manager")
		main.queue_free()
		await process_frame

		directory = _base.path_join("compact-draft-" + str(viewport_size.x))
		_copy(DRAFT_D7, directory)
		main = await _open(directory)
		career = main._career_screen
		_press(career, "ResolveCareerDraft")
		await process_frame
		_check(_inside(career, "CareerDock") and _inside(career, "AcceptCareerOffer")
			and _inside(career, "RejectCareerOffer"), "compact contract dock fits inside viewport")
		_flat_and_fitting(career, "compact contract")
		var profile: Dictionary = career._store.state()
		_press(career, "AcceptCareerOffer")
		await process_frame
		var dialogs := career.find_children("*", "ConfirmationDialog", true, false)
		if not dialogs.is_empty():
			var dialog: ConfirmationDialog = dialogs.front()
			var dialog_rect := Rect2(Vector2(dialog.position), Vector2(dialog.size))
			_check(root.get_visible_rect().grow(1.0).encloses(dialog_rect), "compact pop-up stays inside viewport")
			_check(dialog.get_cancel_button().focus_mode == Control.FOCUS_ALL, "contract confirmation supports cancel focus")
			dialog.get_cancel_button().pressed.emit()
			await process_frame
			_check(career._store.state() == profile, "cancelling a compact offer leaves the saved offer unchanged")
		else:
			_check(false, "compact offer opens a confirmation dialog")
		main.queue_free()
		await process_frame
	root.size = original_size


func _receipt(store: Store, hits: int) -> Dictionary:
	var record := {}
	for key in Store.RECORD_KEYS:
		record[key] = 0
	record.merge({"plate_appearances": 4, "at_bats": 4, "hits": mini(hits, 4)}, true)
	return {"fixture": store.fixture_key(), "match_id": Crypto.new().generate_random_bytes(16).hex_encode(),
		"result": "WIN" if hits > 0 else "LOSS", "runs_for": 4, "runs_against": 2 if hits > 0 else 5, "record": record}


func _open(directory: String) -> Node:
	var main := Main.instantiate()
	main.save_directory = _base.path_join("manager")
	main.career_directory = directory
	root.add_child(main)
	await process_frame
	(main.get_node("%Lobby").get_node("%Career") as Button).pressed.emit()
	for frame in 3:
		await process_frame
	return main


func _mode(career: Control) -> String:
	if not career._modern:
		return "classic"
	for pair in [["Speaker", "story"], ["CloseProfile", "profile"], ["CareerHero", "home"]]:
		if career._shell.find_child(pair[0], true, false) != null:
			return pair[1]
	return "page"


func _has(career: Control, id: String) -> bool:
	return is_instance_valid(career._shell) and career._shell.find_child(id, true, false) != null


func _press(career: Control, id: String) -> void:
	var button := career._shell.find_child(id, true, false) as Button
	_check(button != null, "button " + id)
	if button != null:
		for tap in 8:
			if button.is_visible_in_tree() or not is_instance_valid(career._story):
				break
			career._story.advance()
		_check(button.is_visible_in_tree(), "visible action " + id)
		button.pressed.emit()


func _inside(career: Control, id: String) -> bool:
	var node := career._shell.find_child(id, true, false) as Control
	var screen := root.get_visible_rect()
	return node != null and screen.grow(1.0).encloses(node.get_global_rect())


## No textured (glossy) styles, touch targets at least 58 px, nothing wider than the screen.
func _flat_and_fitting(career: Control, where: String) -> void:
	var textured := 0
	var small := 0
	var wide := 0
	for node in _all(career._shell):
		var control := node as Control
		if control == null or not control.is_visible_in_tree():
			continue
		for name in ["panel", "normal", "hover", "pressed"]:
			if control.has_theme_stylebox_override(name) and control.get_theme_stylebox(name) is StyleBoxTexture:
				textured += 1
		if control is Button and control.size.y < 58.0:
			small += 1
		if control.get_global_rect().end.x > root.get_visible_rect().end.x + 1.0 and not control is TextureRect \
				and control.get_parent() != career._shell:
			wide += 1
	_check(textured == 0, where + ": flat styles only (%d textured)" % textured)
	_check(small == 0, where + ": buttons at least 58 px tall (%d smaller)" % small)
	_check(wide == 0, where + ": nothing wider than the viewport (%d)" % wide)


func _all(node: Node) -> Array:
	var found := [node]
	for child in node.get_children():
		found.append_array(_all(child))
	return found


func _copy(source: String, directory: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var file := FileAccess.open(directory.path_join(Store.FILE), FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(source))
	file.close()


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: " + message)
		_failures += 1
