extends SceneTree
## Measures the wall-clock length of real automatic matches through the play screen's own timer.
## Each seed plays one full match at the requested speed; the outcome sequence is printed as a digest
## so runs with and without presentation can be compared.
## Usage: godot --headless --path . --script res://tests/match_timing.gd -- --speed=1 --seeds=11,12,13

const Play := preload("res://scenes/match/play_match_screen.tscn")
const Catalog := preload("res://scripts/infrastructure/player_catalog.gd")
const Loader := preload("res://scripts/infrastructure/test_club_loader.gd")
const SPEEDS := [1, 2, 4]

var _speed := 1
var _seeds := PackedInt64Array([11, 12, 13])


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--speed="):
			_speed = int(argument.trim_prefix("--speed="))
		elif argument.begins_with("--seeds="):
			_seeds.clear()
			for value in argument.trim_prefix("--seeds=").split(","):
				_seeds.append(int(value))
	TranslationServer.set_locale("ko")
	var catalog := Catalog.new()
	if not catalog.load_files():
		quit(1)
		return
	var total := 0.0
	for seed in _seeds:
		var home = Loader.load_club(catalog)
		var away = Loader.load_club(catalog)
		away.club_id = "test-silver-ridge"
		away.club_name = "Silver Ridge Owls"
		var play: Control = Play.instantiate()
		root.add_child(play)
		play.setup(home, away, catalog)
		play.launch_mode("auto")
		play._game._rng.seed = seed
		play._set_speed(SPEEDS.find(_speed))
		var started := Time.get_ticks_usec()
		while play._game.is_active():
			await process_frame
		var seconds := (Time.get_ticks_usec() - started) / 1000000.0
		total += seconds
		var outcomes := PackedStringArray()
		for side in [0, 1]:
			outcomes.append(str(play._game.score(side)))
		print("seed=%d speed=%dx pa=%d score=%s seconds=%.1f digest=%s" % [seed, _speed,
			play._game.plate_appearances, ":".join(outcomes), seconds, _digest(play)])
		play.queue_free()
		await process_frame
	print("average_seconds=%.1f" % (total / _seeds.size()))
	quit()


## The rolling event history is short, so the digest covers the final records of both clubs. Card instance
## ids are random per club load, so records are keyed by batting order and the pitcher slot.
func _digest(play: Control) -> String:
	var parts := PackedStringArray()
	for side in [0, 1]:
		var team: Dictionary = play._game.team_state(side)
		for card_id in team["batting_order"]:
			parts.append(JSON.stringify(team["records"][card_id], "", true))
		parts.append(JSON.stringify(team["records"][team["pitcher_id"]], "", true))
		parts.append(JSON.stringify(team["inning_runs"], "", true))
	return "\n".join(parts).sha256_text().left(16)
