extends Node2D
## PB-ART-004-R1 one on-field character: Skeleton2D with Bone2D joints, one Sprite2D per body part from the skin's
## packed atlas, a kit-recolour material and an AnimationPlayer holding its view's clips. The caller drives it with
## pose(clip, seconds); nothing animates on its own, so the stage stays in step with pause, skip and speed.
## The node origin is the ground point under the character. Display only.

const Library := preload("res://scripts/ui/characters/rig_library.gd")
const Skins := preload("res://scripts/ui/characters/character_skins.gd")
const RECOLOR := preload("res://scripts/ui/characters/kit_recolor.gdshader")
## Far-side limbs in the profile view sit in shade.
const FAR_TINT := Color(0.74, 0.76, 0.84)

var role := ""
var view := ""
var skin_id := ""
## Full name of the clip now posed, such as "back/swing".
var clip := ""
var clip_time := 0.0

var _bones: Dictionary = {}
var _sprites: Dictionary = {}
var _art: Dictionary = {}
var _player: AnimationPlayer
var _material: ShaderMaterial
var _sheet: Dictionary = {}
var _local: Dictionary = {}
var _kit: Dictionary = {}


## Builds the character for a role ("batter", "pitcher", "catcher", "fielder", "runner", "umpire").
func setup(role_name: String, skin := "", kit := {}) -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	_bones.clear()
	_sprites.clear()
	_art.clear()
	clip = ""
	var info: Dictionary = Library.spec()["roles"][role_name]
	role = role_name
	view = info["view"]
	skin_id = skin if Skins.has_skin(skin) else Skins.skin_for("", role_name)
	_sheet = Skins.sheet(skin_id, view)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_material = ShaderMaterial.new()
	_material.shader = RECOLOR
	_material.set_shader_parameter("mask_atlas", _sheet["mask"])
	_build_skeleton()
	_build_parts(info)
	_player = AnimationPlayer.new()
	_player.name = "Animator"
	add_child(_player)
	_player.root_node = NodePath("..")
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_player.playback_default_blend_time = 0.0
	_player.add_animation_library(view, Library.library(view))
	set_kit(kit)
	pose(info["idle"], 0.0)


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


func _build_parts(info: Dictionary) -> void:
	var parts := Node2D.new()
	parts.name = "Parts"
	add_child(parts)
	var variants: Dictionary = info.get("variants", {})
	var far: Array = Library.spec()["views"][view].get("far", [])
	for slot in Library.spec()["views"][view]["order"]:
		var art: String = variants.get(slot, slot)
		if slot == "headwear":
			art = info["headwear"]
		if not _sheet["regions"].has(art):
			continue
		var sprite := Sprite2D.new()
		sprite.name = slot
		sprite.texture = _sheet["texture"]
		sprite.region_enabled = true
		sprite.region_rect = _sheet["regions"][art]
		sprite.centered = false
		sprite.offset = -_sheet["pivots"][art]
		sprite.material = _material
		if slot in far:
			sprite.self_modulate = FAR_TINT
		sprite.visible = not slot in ["glove", "bat"] or slot in info.get("props", [])
		parts.add_child(sprite)
		_sprites[slot] = sprite
		_art[slot] = art


## Club colours: {"main", "accent", "pants"} as from TeamPalette.kit(). Missing entries keep the shader defaults.
func set_kit(kit: Dictionary) -> void:
	_kit = kit
	for key in ["main", "accent", "pants"]:
		if kit.has(key):
			_material.set_shader_parameter(key + "_color", kit[key])


func kit() -> Dictionary:
	return _kit


func set_prop_visible(slot: String, shown: bool) -> void:
	if _sprites.has(slot):
		_sprites[slot].visible = shown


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
	var animation := _player.get_animation(full)
	var time := fposmod(seconds, animation.length) if animation.loop_mode != Animation.LOOP_NONE \
		else clampf(seconds, 0.0, animation.length)
	if full != clip:
		_player.play(full)
		clip = full
	_player.seek(time, true)
	clip_time = time
	_sync()


func has_clip(clip_name: String) -> bool:
	return _player.has_animation(clip_name if clip_name.contains("/") else view + "/" + clip_name)


## Moves every part sprite onto its bone. Bones are walked parent first, so one pass covers the chain.
func _sync() -> void:
	for bone_name in Library.bone_names():
		var parent := Library.parent_of(bone_name)
		var local: Transform2D = _bones[bone_name].transform
		_local[bone_name] = local if parent.is_empty() else _local[parent] * local
	var inverse := 1.0 / float(_sheet["scale"])
	var parts_scale := Transform2D(0.0, Vector2(inverse, inverse), 0.0, Vector2.ZERO)
	for slot in _sprites:
		var bone: String = Library.spec()["parts"][slot]["bone"]
		_sprites[slot].transform = _local[bone] * parts_scale


## A bone's position in the parent canvas (after place()).
func bone_point(bone_name: String) -> Vector2:
	return transform * (_local[bone_name] as Transform2D).origin


## The bat's barrel end in the parent canvas.
func bat_tip() -> Vector2:
	var part: Dictionary = Library.spec()["parts"]["bat"]
	var length := float(part["pivot"][1]) - float(part["tip"][1])
	return transform * ((_local["hand_r"] as Transform2D) * Vector2(0, -length))


func sprite(slot: String) -> Sprite2D:
	return _sprites.get(slot)


func art_name(slot: String) -> String:
	return _art.get(slot, "")
