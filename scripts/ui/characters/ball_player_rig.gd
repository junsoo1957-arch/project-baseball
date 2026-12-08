extends Node2D
## PB-ART-004-R1 one on-field character: Skeleton2D with Bone2D joints, one Sprite2D per body part from the skin's
## packed atlas, a kit-recolour material and an AnimationPlayer holding its view's clips. The caller drives it with
## pose(clip, seconds); nothing animates on its own, so the stage stays in step with pause, skip and speed.
## The node origin is the ground point under the character. Display only.
## PB-CHAR-002: set_skin() swaps a player's art without rebuilding the skeleton, set_expression() swaps the head,
## optional decorations and held props draw when the skin has them, and the skin's "show" rules hide a held prop
## outside its clips. Sheets come from CharacterSkins and are released when the rig changes skin or is freed.

const Library := preload("res://scripts/ui/characters/rig_library.gd")
const Skins := preload("res://scripts/ui/characters/character_skins.gd")
const RECOLOR := preload("res://scripts/ui/characters/kit_recolor.gdshader")
## Far-side limbs in the profile view sit in shade.
const FAR_TINT := Color(0.74, 0.76, 0.84)

var role := ""
var view := ""
var skin_id := ""
## "stage" for broadcast figures, "close" for direct batting and close-ups.
var tier := "stage"
## Head expression now shown ("" is the neutral head).
var expression := ""
## Full name of the clip now posed, such as "back/swing".
var clip := ""
var clip_time := 0.0

var _info: Dictionary = {}
var _bones: Dictionary = {}
var _sprites: Dictionary = {}
var _art: Dictionary = {}
var _drawn: Dictionary = {}
var _forced: Dictionary = {}
var _player: AnimationPlayer
var _material: ShaderMaterial
var _sheet: Dictionary = {}
var _sheet_key := ""
var _local: Dictionary = {}
## Per slot: the sprite's scale from atlas pixels to rig pixels.
var _part_scale: Dictionary = {}
var _kit: Dictionary = {}
## Upper-body shift added by reach(); pose() takes it off again.
var _lean := Vector2.ZERO


## Builds the character for a role ("batter", "pitcher", "catcher", "fielder", "runner", "umpire").
func setup(role_name: String, skin := "", kit := {}, tier_name := "stage") -> void:
	_release()
	for child in get_children():
		remove_child(child)
		child.free()
	_bones.clear()
	_sprites.clear()
	_art.clear()
	_drawn.clear()
	_part_scale.clear()
	_forced.clear()
	clip = ""
	expression = ""
	_info = Library.spec()["roles"][role_name]
	role = role_name
	view = _info["view"]
	tier = tier_name
	skin_id = skin if Skins.has_skin(skin) else Skins.skin_for("", role_name)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_material = ShaderMaterial.new()
	_material.shader = RECOLOR
	_build_skeleton()
	_build_parts()
	_player = AnimationPlayer.new()
	_player.name = "Animator"
	add_child(_player)
	_player.root_node = NodePath("..")
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_player.playback_default_blend_time = 0.0
	_player.add_animation_library(view, Library.library(view))
	_apply(Skins.acquire(skin_id, view, tier, role))
	set_kit(kit)
	pose(_info["idle"], 0.0)


## Dresses the character in another skin (and optionally tier), keeping its pose, kit and expression.
func set_skin(skin: String, tier_name := "") -> void:
	var next := skin if Skins.has_skin(skin) else Skins.skin_for("", role)
	tier_name = tier if tier_name.is_empty() else tier_name
	if next == skin_id and tier_name == tier:
		return
	var sheet := Skins.acquire(next, view, tier_name, role)
	_release()
	skin_id = next
	tier = tier_name
	_apply(sheet)
	_sync()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_release()


func _release() -> void:
	if not _sheet_key.is_empty():
		Skins.release(_sheet_key)
		_sheet_key = ""


func _build_skeleton() -> void:
	var skeleton := Skeleton2D.new()
	skeleton.name = "Skeleton"
	add_child(skeleton)
	var offsets := Library.rest(view)
	for bone_name in Library.bone_names():
		var bone := Bone2D.new()
		bone.name = bone_name
		bone.position = offsets[bone_name]
		bone.set_autocalculate_length_and_angle(false)
		bone.set_length(maxf(8.0, _child_length(bone_name, offsets)))
		bone.set_bone_angle(PI * 0.5)
		var parent := Library.parent_of(bone_name)
		(skeleton if parent.is_empty() else _bones[parent]).add_child(bone)
		bone.rest = bone.transform
		_bones[bone_name] = bone


func _child_length(bone_name: String, offsets: Dictionary) -> float:
	for other in Library.bone_names():
		if Library.parent_of(other) == bone_name and not other.begins_with("arm_upper") and not other.begins_with("leg_upper"):
			return offsets[other].length()
	return 0.0


## One sprite per slot of the view's drawing order; slots the skin does not draw stay hidden.
func _build_parts() -> void:
	var parts := Node2D.new()
	parts.name = "Parts"
	add_child(parts)
	var far: Array = Library.spec()["views"][view].get("far", [])
	for slot in Library.spec()["views"][view]["order"]:
		var sprite := Sprite2D.new()
		sprite.name = slot
		sprite.region_enabled = true
		sprite.centered = false
		sprite.material = _material
		if slot in far:
			sprite.self_modulate = FAR_TINT
		parts.add_child(sprite)
		_sprites[slot] = sprite


func _apply(sheet: Dictionary) -> void:
	_sheet = sheet
	_sheet_key = sheet["key"]
	_material.set_shader_parameter("mask_atlas", sheet["mask"])
	var rules: Dictionary = sheet.get("rig", {})
	# A list of slots drawn above the others, or slot: level for several layers (R2: side sleeve over the forearm,
	# the coat's epaulette over the sleeve).
	var on_top: Variant = rules.get("on_top", {}).get(view, [])
	for slot in _sprites:
		_sprites[slot].texture = sheet["texture"]
		if on_top is Dictionary:
			_sprites[slot].z_index = int(on_top.get(slot, 0))
		else:
			_sprites[slot].z_index = 1 if slot in on_top else 0
		_show_art(slot, _art_for(slot))
	_update_visibility()


## The art name a slot draws for this role and expression.
func _art_for(slot: String) -> String:
	if slot == "headwear":
		return _info["headwear"]
	if slot == "head" and not expression.is_empty() and _sheet["regions"].has("head_" + expression):
		return "head_" + expression
	return _info.get("variants", {}).get(slot, slot)


func _show_art(slot: String, art: String) -> void:
	var sprite: Sprite2D = _sprites[slot]
	_drawn[slot] = _sheet["regions"].has(art)
	_art[slot] = art if _drawn[slot] else ""
	if _drawn[slot]:
		sprite.region_rect = _sheet["regions"][art]
		sprite.offset = -_sheet["pivots"][art]
		var inverse := 1.0 / float(_sheet["scales"].get(art, _sheet["scale"]))
		_part_scale[slot] = Transform2D(0.0, Vector2(inverse, inverse), 0.0, Vector2.ZERO)


func _update_visibility() -> void:
	var props: Array = _info.get("props", [])
	var rules: Dictionary = _sheet.get("show", {})
	for slot in _sprites:
		var shown: bool = _drawn[slot]
		if slot in ["glove", "bat"]:
			shown = shown and slot in props
		elif rules.has(slot):
			shown = shown and clip in rules[slot]
		_sprites[slot].visible = _forced.get(slot, shown) and _drawn[slot]


## Club colours: {"main", "accent", "pants"} as from TeamPalette.kit(). Missing entries keep the shader defaults.
func set_kit(kit: Dictionary) -> void:
	_kit = kit
	for key in ["main", "accent", "pants"]:
		if kit.has(key):
			_material.set_shader_parameter(key + "_color", kit[key])


func kit() -> Dictionary:
	return _kit


## Forces a slot on or off over the role and skin rules (a slot the skin does not draw stays hidden).
func set_prop_visible(slot: String, shown: bool) -> void:
	if _sprites.has(slot):
		_forced[slot] = shown
		_update_visibility()


## Shows head_<name> when the skin draws it, else the neutral head. "" returns to neutral.
func set_expression(name: String) -> void:
	if name == expression:
		return
	expression = name
	if _sprites.has("head"):
		_show_art("head", _art_for("head"))


func has_expression(name: String) -> bool:
	return _sheet["regions"].has("head_" + name)


## Sizes the character so its full height is `pixels` and faces it right (1) or left (-1).
func place(at: Vector2, pixels: float, facing := 1.0) -> void:
	position = at
	var unit := pixels / float(Library.spec()["reference_height"])
	scale = Vector2(unit * signf(facing if facing != 0.0 else 1.0), unit)


## Poses the character at `seconds` into a clip. A bare name ("swing") uses this character's view.
## Looping clips wrap; others hold their first or last frame outside their length.
func pose(clip_name: String, seconds: float) -> void:
	var full := clip_name if clip_name.contains("/") else view + "/" + clip_name
	if not _player.has_animation(full):
		return
	if _lean != Vector2.ZERO:
		_bones["spine"].position -= _lean
		_lean = Vector2.ZERO
	var animation := _player.get_animation(full)
	var time := fposmod(seconds, animation.length) if animation.loop_mode != Animation.LOOP_NONE \
		else clampf(seconds, 0.0, animation.length)
	if full != clip:
		_player.play(full)
		clip = full
		if not _sheet.get("show", {}).is_empty():
			_update_visibility()
	_player.seek(time, true)
	clip_time = time
	_sync()


func has_clip(clip_name: String) -> bool:
	return _player.has_animation(clip_name if clip_name.contains("/") else view + "/" + clip_name)


## PB-CHAR-ASSET-002: after pose(), moves the hands by `offset` (rig pixels, the character's own space) with the
## arms re-solved by two-bone IK, turns the bat by `bat_turn` radians about the right hand (the left hand turns with
## it, so both stay on the handle) and shifts the upper body by `lean`. Shoulder joints, elbow sides and the feet
## stay as posed. The next pose() starts from the clip again.
func reach(offset: Vector2, bat_turn := 0.0, lean := Vector2.ZERO) -> void:
	if offset == Vector2.ZERO and is_zero_approx(bat_turn) and lean == Vector2.ZERO:
		return
	_chain()
	var right: Vector2 = (_local["hand_r"] as Transform2D).origin
	var left: Vector2 = (_local["hand_l"] as Transform2D).origin
	var targets := {"arm_r": right + offset, "arm_l": right + offset + (left - right).rotated(bat_turn)}
	if lean != Vector2.ZERO:
		_bones["spine"].position += lean
		_lean += lean
		_chain()
	var offsets := Library.rest(view)
	for limb in ["arm_r", "arm_l"]:
		var chain: Array = Library.LIMBS[limb]
		var upper: Transform2D = _local[chain[0]]
		var hand: Transform2D = _local[chain[2]]
		var parent_angle: float = (_local[Library.parent_of(chain[0])] as Transform2D).get_rotation()
		var lengths := Vector2(offsets[chain[1]].length(), offsets[chain[2]].length())
		var elbow: Vector2 = (_local[chain[1]] as Transform2D).origin
		var side := signf((elbow - upper.origin).cross(hand.origin - upper.origin))
		var angles := Library.two_bone(upper.origin, targets[limb], lengths.x, lengths.y, side if side != 0.0 else 1.0)
		var grip := hand.get_rotation() + bat_turn
		_bones[chain[0]].rotation = angles.x - parent_angle
		_bones[chain[1]].rotation = angles.y - angles.x
		_bones[chain[2]].rotation = grip - angles.y
	_sync()


func _chain() -> void:
	for bone_name in Library.bone_names():
		var parent := Library.parent_of(bone_name)
		var local: Transform2D = _bones[bone_name].transform
		_local[bone_name] = local if parent.is_empty() else _local[parent] * local


## Moves every part sprite onto its bone. Bones are walked parent first, so one pass covers the chain.
func _sync() -> void:
	_chain()
	for slot in _sprites:
		if _drawn[slot]:
			var bone: String = Library.spec()["parts"][slot]["bone"]
			_sprites[slot].transform = _local[bone] * _part_scale[slot]


## A bone's position in the parent canvas (after place()).
func bone_point(bone_name: String) -> Vector2:
	return transform * (_local[bone_name] as Transform2D).origin


## The bat's barrel end in the parent canvas: the skin's tip for its bat art, else the template's.
func bat_tip() -> Vector2:
	var art: String = _art.get("bat", "")
	var offset: Vector2
	if not art.is_empty() and _sheet["tips"].has(art):
		offset = (_sheet["tips"][art] - _sheet["pivots"][art]) / float(_sheet["scales"].get(art, _sheet["scale"]))
	else:
		var part: Dictionary = Library.spec()["parts"]["bat"]
		offset = Vector2(0, float(part["tip"][1]) - float(part["pivot"][1]))
	return transform * ((_local["hand_r"] as Transform2D) * offset)


## The skin's thrown-ball art: {texture, region} in the sheet atlas, or empty for the plain ball.
func ball_art() -> Dictionary:
	if not _sheet["regions"].has("ball"):
		return {}
	return {"texture": _sheet["texture"], "region": _sheet["regions"]["ball"]}


func sprite(slot: String) -> Sprite2D:
	return _sprites.get(slot)


func art_name(slot: String) -> String:
	return _art.get(slot, "")


## The sheet the rig draws from (shared with other rigs of the same skin, view, tier and art set).
func sheet() -> Dictionary:
	return _sheet
