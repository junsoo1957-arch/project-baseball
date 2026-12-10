extends SceneTree
## Build 30's actual direct batting route uses the linked art for ordinary
## players and preserves each signature player's existing mesh presentation.

const DirectBatter := preload("res://scripts/ui/characters/direct_batter.gd")
const Cast := preload("res://scripts/ui/characters/mesh/mesh_cast.gd")
const KIT := {"main": Color("#244770"), "accent": Color("#e4b85c")}
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var batter := DirectBatter.new()
	root.add_child(batter)
	batter.setup("test-ash", KIT)
	var crossing := Vector2(190, 460)
	batter.arrange(crossing, Vector2(47, 36), Vector2(360, 640))
	if batter._review_art == null:
		_check(false, "The ordinary player must enter the Build 30 art path")
		quit(1)
		return
	var layer := batter._review_art
	var visible := {}
	for tick in 151:
		var t := float(tick) / 60.0
		batter._show(t)
		var key: String = layer.telemetry()["art"]
		visible[key] = true
		_check(not batter.rig.visible, "The rig's second bat must stay hidden")
		var shown := 0
		for mesh: Polygon2D in layer._nodes.values():
			shown += int(mesh.visible)
			_check(mesh.texture != null and mesh.texture.get_size().x > 0, "Exported pose texture can load")
		_check(shown == 1, "Exactly one baked pose is visible")
	_check(visible.size() == 6, "Every R3 pose is reached by the player")
	for aim in [Vector2.ZERO, Vector2(-38, -25), Vector2(41, 31)]:
		batter._show(batter.driver.event("contact"), aim)
		var mesh: Polygon2D = layer._nodes["contact"]
		var painted_point := Vector2(603, 391)
		var vertex := mesh.uv.find(painted_point)
		_check(vertex >= 0, "Painted contact point is a registered mesh vertex")
		var result: Vector2 = mesh.transform * mesh.polygon[vertex]
		_check((batter._lean.transform * result).distance_to(crossing + aim) < 0.5, "Visible barrel meets the recorded contact")

	var signatures: Array = Cast.json("res://data/players/signature_players.json")["players"]
	for entry in signatures:
		var id: String = entry["player_id"]
		batter.setup(id, KIT)
		batter._show(batter.driver.event("contact"))
		_check(batter._review_art == null and batter.rig.visible and batter.mesh_skin == Cast.batter_skin(id),
			"Existing signature mesh is still used: " + id)
	_check(Cast.batter_skin("signature-crimson-blade") == "encore_r2", "Encore keeps her own skin")
	batter.setup("test-ash", KIT)
	_check(batter._review_art != null and not batter.rig.visible, "Switching back to ordinary art is safe")
	print("Build 30 batter review, six poses and %d signatures, failures=%d" % [signatures.size(), _failures])
	quit(0 if _failures == 0 else 1)


func _check(value: bool, message: String) -> void:
	if not value:
		_failures += 1
		push_error(message)
