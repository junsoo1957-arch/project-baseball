extends SceneTree
## PB-ANIM-002 review tool: renders one character's motion at given times into a PNG strip.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 2400x420 \
##     --script res://prototypes/anim_002/render_strip.gd -- --who=batter|pitcher --times=0,0.3 --out=/abs.png \
##     [--before] [--cell=200] [--labels]
## --before poses the shipping clip (front/pitch, back/bat_swing) at the same times for comparison.
## --labels writes the Korean key pose name under each time (--title=... adds a heading cell).

const Rig := preload("res://scripts/ui/characters/ball_player_rig.gd")
const Palette := preload("res://scripts/ui/match/team_palette.gd")
const Motion := preload("res://prototypes/anim_002/proto_motion.gd")
const MOTIONS := "res://prototypes/anim_002/motions.json"
const FONT := preload("res://assets/fonts/diamond_sans_korean.otf")
const POSE_NAMES := {
	"set": "세트", "gather": "모으기", "leg lift": "다리 들기", "balance": "균형", "drive": "체중 이동",
	"plant / cock": "착지·코킹", "release": "릴리스", "follow-through": "팔로스루", "recover": "회복",
	"stance": "준비 자세", "load": "로드(당기기)", "stride": "스트라이드", "launch": "회전 시작",
	"contact": "임팩트", "extension": "익스텐션", "finish": "피니시", "hold finish": "피니시 유지",
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var who := "batter"
	var times: Array = []
	var out := "/tmp/strip.png"
	var before := false
	var cell := 200
	var labels := false
	var title := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--who="): who = a.trim_prefix("--who=")
		elif a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a == "--before": before = true
		elif a == "--labels": labels = true
		elif a.begins_with("--title="): title = a.trim_prefix("--title=")
		elif a.begins_with("--cell="): cell = int(a.trim_prefix("--cell="))
		elif a.begins_with("--times="):
			for v in a.trim_prefix("--times=").split(","): times.append(float(v))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MOTIONS))
	var motion := Motion.new(data[who])
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var top := 40 if title.is_empty() else 84
	var height := int(cell * 2.1) + top
	root.size = Vector2i(cell * times.size(), height)
	var bg := ColorRect.new()
	bg.color = Color("#5d8f4a")
	bg.size = Vector2(root.size)
	root.add_child(bg)
	var kit := Palette.kit(Color("#1f3f8f"), Color("#f2f2f2")) if who == "batter" else Palette.kit(Color("#b02a2a"), Color("#ffe08a"))
	for i in times.size():
		var rig := Rig.new()
		root.add_child(rig)
		if who == "batter":
			rig.setup("batter", "encore", kit, "close")
		else:
			rig.setup("pitcher", "", kit, "stage")
		rig.place(Vector2(cell * i + cell * .5, height - 24), cell * 1.55)
		Motion.prepare(rig)
		if before:
			rig.pose("back/bat_swing" if who == "batter" else "front/pitch", times[i])
		else:
			motion.apply(rig, times[i])
		var label := Label.new()
		label.text = "%.2f초" % times[i]
		if labels:
			label.text += "\n" + POSE_NAMES.get(_pose_at(data[who]["keys"], times[i]), "")
		label.add_theme_font_override("font", FONT)
		label.add_theme_font_size_override("font_size", maxi(14, cell / 11))
		label.add_theme_color_override("font_color", Color.WHITE)
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0, .8))
		label.add_theme_constant_override("outline_size", 4)
		label.position = Vector2(cell * i + 6, top - 40 + 2)
		root.add_child(label)
	if not title.is_empty():
		var heading := Label.new()
		heading.text = title
		heading.position = Vector2(10, 4)
		heading.add_theme_font_override("font", FONT)
		heading.add_theme_font_size_override("font_size", 24)
		root.add_child(heading)
	for f in 3:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("saved ", out, " ", image.get_size())
	quit()


## The key whose time is closest to t (a strip samples the keys themselves).
func _pose_at(keys: Array, t: float) -> String:
	var best := ""
	var distance := INF
	for key in keys:
		if absf(float(key["t"]) - t) < distance:
			distance = absf(float(key["t"]) - t)
			best = String(key.get("pose", ""))
	return best
