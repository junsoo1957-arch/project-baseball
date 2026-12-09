extends SceneTree
## PB-ANIM-004 (prototype only): screen height of the live 3D pitcher (scenes/batting/diamond_actors.tscn) in the
## direct batting layout, as a share of the field height, at the set and at the release; the 2.5D pitcher is drawn
## at the same share (pitch_stage.gd PITCHER_HEIGHT).
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://prototypes/anim_004/measure_3d_height.gd

const ActorStage := preload("res://scenes/batting/diamond_actors.tscn")
const Stadium := preload("res://scripts/ui/stadium_art.gd")
const Timeline := preload("res://scripts/lab/motion_timeline.gd")
const FIELD := Vector2(720, 1280)

var _actors: SubViewport
var _frame := 0
var _times := [0.0, Timeline.RELEASE]
var _index := 0


func _initialize() -> void:
	_actors = ActorStage.instantiate()
	get_root().add_child(_actors)
	_actors.show_batter(false)
	_actors.size = Vector2i(FIELD)
	_actors.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var art := Stadium.cover(FIELD, 2, 1.75)
	var plate := Stadium.point(art, Stadium.PLATES[2])
	_actors.arrange(FIELD, Stadium.point(art, Stadium.MOUNDS[2]), plate - Vector2(0, FIELD.y * 0.142))
	_actors.animate(_times[0], 0.0)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame % 4 != 0:
		return false
	var image := _actors.get_texture().get_image()
	var top := -1
	var bottom := -1
	for y in image.get_height():
		for x in range(0, image.get_width(), 2):
			if image.get_pixel(x, y).a > 0.5:
				if top < 0:
					top = y
				bottom = y
				break
	print("time=%.2f top=%d bottom=%d height_px=%d share=%.4f" % [_times[_index], top, bottom, bottom - top,
		float(bottom - top) / FIELD.y])
	_index += 1
	if _index >= _times.size():
		return true
	_actors.animate(_times[_index], 0.0)
	return false
