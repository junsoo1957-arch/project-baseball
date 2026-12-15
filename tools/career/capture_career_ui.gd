extends SceneTree
## PB-UI-006: screenshots of the player-career screens in fixed states, opened through the real lobby route.
## Each state gets its own save folder built with the career store's own steps (or a checked-in test save), so the
## same command gives the same pictures before and after a UI change. Display only; nothing here changes rules.
##   godot --path . --rendering-driver opengl3 --script res://tools/career/capture_career_ui.gd -- --out=/abs/dir
##   [--size=720x1280] [--only=home_amateur,story_joker]

const Main = preload("res://scenes/main/main.tscn")
const Store = preload("res://scripts/infrastructure/career_store.gd")
const PRO_V4 := "res://tests/fixtures/pb_career_004/pro_home.json"
const PRO_V5 := "res://tests/fixtures/pb_career_005/completed_debut.json"
const PLAYER := {"name": "정하준", "number": 11, "position": "SS", "throws": "R", "bats": "R",
	"appearance": "navy", "talent": "balanced", "background": "unknown", "goal": "team"}
const STATES := ["home_amateur", "home_match_day", "home_pro_prep", "home_pro_match", "story_joker", "story_phantom",
	"story_encore", "story_closing", "story_pro_plan"]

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
	var wanted: PackedStringArray = STATES if not args.has("only") else args["only"].split(",")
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
		await _frames(8)
		(main.get_node("%Lobby").get_node("%Career") as Button).pressed.emit()
		await _frames(30)
		var image := root.get_texture().get_image()
		image.save_png(out.path_join(state + ".png"))
		print("CAPTURED ", state, " stage=", main._career_screen._store.state().get("stage"),
			" pending=", main._career_screen._store.pending_dialogue())
		main.queue_free()
		await _frames(4)
	quit(failed)


func _prepare(state: String, directory: String) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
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


func _frames(count: int) -> void:
	for i in count:
		await process_frame
