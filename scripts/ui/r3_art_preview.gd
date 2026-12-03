extends MarginContainer
## Development-only sprite viewer. It never creates a batting session.

signal back_requested

const Motion = preload("res://scripts/ui/motion_track.gd")

var _time := 0.0
var _speed := 1.0
var _tracks: Array[Array] = []
var _images: Array[TextureRect] = []
var _frames: Array[Label] = []


func _ready() -> void:
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		add_theme_constant_override("margin_" + ["left", "top", "right", "bottom"][side], 14)
	var layout := VBoxContainer.new()
	add_child(layout)
	var title := _caption(tr("R3 motion comparison"), 30)
	layout.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	content.add_child(_caption(tr("R3 prototype note"), 19))
	var pair := HBoxContainer.new()
	content.add_child(pair)
	_add_track(pair, tr("Current batter"), Motion.get_track("batter"))
	_add_track(pair, tr("Candidate batter"), _candidate_track("batter"))
	_add_track(content, tr("Pitcher poses only"), _candidate_track("pitcher"))
	var controls := HBoxContainer.new()
	layout.add_child(controls)
	for speed in [1.0, 0.25]:
		var button := Button.new()
		button.text = "1×" if speed == 1.0 else "¼×"
		button.pressed.connect(_restart.bind(speed))
		button.custom_minimum_size.y = 62
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		controls.add_child(button)
	var back := Button.new()
	back.text = tr("BACK TO MAIN")
	back.custom_minimum_size.y = 62
	back.pressed.connect(_back)
	layout.add_child(back)
	_process(0.0)


func _back() -> void:
	back_requested.emit()
	queue_free()


func _restart(speed: float) -> void:
	_speed = speed
	_time = 0.0


func _candidate_track(role: String) -> Array:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/ui/r3_%s_preview.json" % role))
	var frames: Array = []
	for record in data["frames"]:
		var image := load("res://assets/characters/r3/%s/%s" % [role, record["texture"]]) as Texture2D
		var anchor: Array = record["ground_anchor"]
		frames.append({"image": image, "duration_ms": record["duration_ms"], "origin": Vector2(anchor[0], anchor[1])})
	return frames


func _add_track(parent: Container, title: String, track: Array) -> void:
	var panel := VBoxContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	panel.add_child(_caption(title, 21))
	var board := Control.new()
	board.custom_minimum_size.y = 245
	board.clip_contents = true
	panel.add_child(board)
	var guide := ColorRect.new()
	guide.color = Color("#6886aa")
	guide.anchor_top = .84
	guide.anchor_bottom = .84
	guide.anchor_right = 1.0
	guide.offset_bottom = 1.0
	board.add_child(guide)
	var image := TextureRect.new()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	board.add_child(image)
	_images.append(image)
	var caption := _caption("", 17)
	panel.add_child(caption)
	_frames.append(caption)
	_tracks.append(track)


func _process(delta: float) -> void:
	_time += delta * _speed
	for index in _tracks.size():
		var track := _tracks[index]
		if track.is_empty():
			continue
		var duration := Motion.duration(track, 0, track.size())
		# Pitcher candidates are displayed as successive pose cards, not a pitching motion.
		var frame := Motion.frame_at(track, 0, track.size() - 1, fmod(_time, duration + .4)) if index < 2 else int(_time / .7) % track.size()
		var record: Dictionary = track[frame]
		var picture := _images[index]
		var board := picture.get_parent() as Control
		picture.texture = record["image"]
		var source := picture.texture.get_size()
		var scale := minf(board.size.x * .9 / source.x, board.size.y * .9 / source.y)
		picture.size = source * scale
		picture.position = board.size * Vector2(.50, .84) - record["origin"] * scale
		_frames[index].text = "%d / %d" % [frame + 1, track.size()]


func _caption(value: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	return label
