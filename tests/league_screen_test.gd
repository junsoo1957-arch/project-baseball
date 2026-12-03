extends SceneTree
const Screen = preload("res://scripts/ui/league_screen.gd")
const Season = preload("res://scripts/domain/league_season.gd")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var season := Season.new()
	if not season.setup("UI test", {"a": "Foxes", "b": "Owls"}):
		quit(1)
		return
	var screen := Screen.new()
	screen.bind_season(season, null, "a")
	root.add_child(screen)
	for tab in range(4):
		screen._select_tab(tab)
	if not screen._next.disabled or not screen._day.disabled:
		quit(1)
		return
	print("League screen smoke: all tabs, disabled runner")
	quit(0)
