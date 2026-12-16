extends SceneTree
## PB-GAMEPLAY-002-R1 full-body visibility of the live direct batting field. Canvas items sort by absolute z, so a rig
## part drawn behind its body (legs, seat, far arm, back hair: negative z) went behind the stadium the field drew at
## z 0 and the lower body vanished. For the common batter, Encore, both common pitcher looks and a signature pitcher,
## at every key moment of a pitch (idle, windup, release, stride, contact, follow-through, finish, recovery), every
## drawn part of the pitcher and batter must sit above the stadium, the ball layer above the batter's body as before
## (relative order inside the field unchanged), the catcher and screen overlays (badges, effects) above the world.
const Practice := preload("res://scripts/domain/batting_practice.gd")
const Field := preload("res://scripts/ui/batting_field.gd")
const Skins := preload("res://scripts/ui/characters/character_skins.gd")

var failures := 0
var checked := 0


func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.size = Vector2i(720, 1280)
	await _case("test-ash", "test-rook", false)
	await _case("test-ash", "test-birch", true)
	await _case("test-ash", "signature-frost-ace", false)
	await _case("test-ash", "signature-frost-ace", false, true)
	print("Full-body visibility: moments=%d failures=%d" % [checked, failures])
	quit(int(failures > 0))


func _case(batter: String, pitcher: String, encore: bool, review := false) -> void:
	if encore:
		Skins.register({"players": {batter: "encore"}})
	var field := Field.new()
	field.live_framing = true
	field.size = Vector2(720, 1280)
	root.add_child(field)
	await process_frame
	var kit := {"main": Color("#1d4f91"), "accent": Color.WHITE}
	field.dress(kit, kit)
	field.set_pitcher(pitcher, kit)
	field.batter().set_review_art_enabled(review)
	field.set_batter(batter, kit)
	# A badge like the screen's own (PitchBadge, z 2) and an effect overlay (z 0) on the field.
	var badge := Control.new()
	badge.z_index = 2
	field.add_child(badge)
	var game := Practice.new()
	check(game.begin(JSON.parse_string(FileAccess.get_file_as_string(Practice.CONFIG)),
		{"batter_skills": {"contact": 60, "power": 60, "discipline": 60},
		"pitcher_skills": {"velocity": 60, "control": 60, "stamina": 60}, "seed": 7, "pitch_type": "fastball"}),
		"practice did not begin")
	game.next_pitch()
	field.begin_pitch(false)
	var prep := game.preparation()
	var flight := float(game.pitch["flight"])
	var input := prep + flight
	var moments := [0.02, prep * 0.55, prep, prep + flight - 0.2, input, input + 0.05, input + 0.15, input + 0.35,
		input + 0.9, input + 1.6]
	var elapsed := 0.0
	var swung := -1.0
	for moment: float in moments:
		while elapsed < moment - 0.0001:
			elapsed = minf(elapsed + 1.0 / 60.0, moment)
			game.advance(elapsed)
			if swung < 0.0 and elapsed >= input - 0.0001:
				game.swing(input)
				swung = input
			field.render(game, elapsed, maxf(0.0, elapsed - swung) if swung >= 0.0 else 0.0,
				(elapsed - swung) if swung >= 0.0 else -1.0)
		var label := "%s/%s t=%.2f" % [batter, pitcher, moment]
		if review:
			_check_review_body(field, label)
		_check_order(field, badge, label, review)
	field.free()
	Skins.reset()


func _check_order(field: Control, badge: Control, label: String, review: bool) -> void:
	checked += 1
	var stadium: int = field.stadium_z()
	var world: Node = field.get_node("World")
	var lowest := 4096
	var highest_body := -4096
	var parts := 0
	# PB-VISUAL-002: a common player (prerendered frames) is one drawn node, the whole body.
	var figures := 0
	for item in _items(world):
		if not item.is_visible_in_tree():
			continue
		var z := Field._absolute_z(item)
		lowest = mini(lowest, z)
		if item is Polygon2D or item is Sprite2D:
			parts += 1
			highest_body = maxi(highest_body, z)
		elif item.name == "Frames":
			figures += 1
	if figures > 0:
		check(parts >= 10 * (2 - figures), "%s: too few rig parts drawn (%d, %d common players)" % [label, parts, figures])
	elif review:
		check(parts >= 16, "%s: signature pitcher and review batter should both be drawn (%d)" % [label, parts])
	else:
		check(parts > 20, "%s: too few rig parts drawn (%d)" % [label, parts])
	check(lowest > stadium, "%s: a rig part (z %d) is at or below the stadium (z %d)" % [label, lowest, stadium])
	var front: int = Field._absolute_z(field.get_node("Front"))
	check(front > stadium, "%s: the ball layer is below the stadium" % label)
	# Order inside the field as before the fix: the ball layer, catcher and badges keep their z relative to the world.
	check(front - Field._absolute_z(world) == 0, "%s: the ball layer moved relative to the world" % label)
	check(Field._absolute_z(badge) - front == 2, "%s: badges moved relative to the ball layer" % label)
	for child in field.get_children():
		if child is Control and child.name not in ["Backdrop", "Front"] and child != badge:
			check(Field._absolute_z(child) >= front, "%s: overlay %s below the ball layer" % [label, child.name])
	check(Field._absolute_z(field) - stadium == field.LIFT, "%s: stadium not at the field's own base" % label)


func _check_review_body(field: Control, label: String) -> void:
	var batter := field.batter() as Field.DirectBatter
	if batter is Field.V2Batter:
		# The common batter has no review layer: its frames are the whole body.
		check(batter._sprite.is_visible_in_tree() and not batter.rig.is_visible_in_tree(), label + ": one batter")
		return
	var layer := batter._review_art
	if layer == null:
		check(false, label + ": review art must be active")
		return
	var pose: Polygon2D = layer._nodes[layer._active_key]
	var drawn := 0
	for mesh: Polygon2D in layer._nodes.values():
		drawn += int(mesh.is_visible_in_tree())
	check(drawn == 1 and not batter.rig.is_visible_in_tree(), label + ": one complete batter silhouette")
	var bounds := Rect2(pose.polygon[0], Vector2.ZERO)
	for vertex: Vector2 in pose.polygon:
		bounds = bounds.expand(vertex)
	check(bounds.end.y > -1.0 and bounds.size.y > 250.0, label + ": body extends from helmet to the ground")


func _items(node: Node) -> Array[CanvasItem]:
	var found: Array[CanvasItem] = []
	for child in node.get_children():
		if child is CanvasItem:
			found.append(child)
		found.append_array(_items(child))
	return found
