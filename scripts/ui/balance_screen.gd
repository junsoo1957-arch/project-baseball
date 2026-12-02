extends MarginContainer

signal back_requested

const Growth = preload("res://scripts/domain/player_growth.gd")
const Batch = preload("res://scripts/services/balance_batch.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Club = preload("res://scripts/domain/club.gd")
const FRAME_BUDGET_USEC := 4000
const FIRST_SEED := 91000

var _growth: Growth
var _inputs: Array
var _batch: Batch
var _last_rendered := 0


func setup(home: Club, away: Club, catalog: Catalog, growth: Growth = null) -> void:
	_growth = growth
	_inputs = [home, away, catalog, _json("res://data/config/match_config.json"),
		_json("res://data/config/plate_appearance_config.json"), _json(Catalog.TEST_SCHEMA)]


func _ready() -> void:
	%Run100.pressed.connect(_run.bind(100))
	%Run1000.pressed.connect(_run.bind(1000))
	set_process(false)


func _run(count: int) -> void:
	if is_processing():
		return
	var rules: Variant = _inputs[3]
	if rules is not Dictionary or rules.get("requirements") is not Dictionary \
			or not rules["requirements"].has("regulation_innings"):
		%Status.text = "Invalid match configuration."
		return
	_batch = Batch.new(_inputs, count, FIRST_SEED, _growth)
	%Progress.max_value = count
	%Results.text = ""
	_set_running(true)
	_render("Running")


func _process(_delta: float) -> void:
	var deadline := Time.get_ticks_usec() + FRAME_BUDGET_USEC
	while _batch.completed < _batch.target and Time.get_ticks_usec() < deadline:
		_batch.step()
	var done := _batch.completed == _batch.target
	# Refresh partial statistics periodically; keep the progress bar responsive.
	if done or _batch.completed - _last_rendered >= 10:
		_render("Complete" if done else "Running")
	else:
		%Progress.value = _batch.completed
	if done:
		_set_running(false)


func _cancel() -> void:
	if not is_processing():
		return
	_set_running(false)
	_render("Canceled")


func _set_running(running: bool) -> void:
	set_process(running)
	%Run100.disabled = running
	%Run1000.disabled = running
	%Cancel.disabled = not running


func _render(phase: String) -> void:
	_last_rendered = _batch.completed
	var stats := _batch.summary()
	var overall: Dictionary = stats["overall"]
	%Progress.value = _batch.completed
	%Status.text = "%s · %d / %d · %.2f s" % [
		phase, _batch.completed, _batch.target, stats["elapsed_ms"] / 1000.0
	]
	%Results.text = (
		"HOME WINS  %.1f%%   /   AWAY WINS  %.1f%%\n"
		+ "DRAWS  %.1f%%   /   ERRORS  %d\n\n"
		+ "AVG  %.3f   /   OBP  %.3f\n"
		+ "RUNS / GAME  %.2f   /   HR / GAME  %.2f"
	) % [stats["home_win_rate"] * 100.0, stats["away_win_rate"] * 100.0,
		stats["draw_rate"] * 100.0, stats["abnormal"], overall["avg"], overall["obp"],
		overall["avg_runs"], overall["avg_hr"]]
	if not stats["errors"].is_empty():
		var error: Dictionary = stats["errors"].back()
		%Results.text += "\n\nSeed %d · %s" % [error["seed"], error["reason"]]


func _back() -> void:
	_set_running(false)
	hide()
	back_requested.emit()
	queue_free()


func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
