extends "res://scripts/ui/characters/ball_player_rig.gd"
## PB-VISUAL-002 a broadcast figure drawn from the common player's prerendered frames (tools/visual2, rendered through
## the auto-match camera), with the BallPlayerRig API the broadcast stage drives (setup, set_skin, set_kit, place,
## pose, bone_point, set_expression). A role whose clip has frames shows them; any other clip, and every signature
## skin (a stage skin other than the default), shows the Build 35 rig parts unchanged, so signature characters keep
## their own art. Positions follow place(): frames are stored relative to the feet in standing heights.

const Frames := preload("res://scripts/ui/characters/v2/v2_frames.gd")

var frames: RefCounted
var player_id := ""
var _frame := -1
var _look: Dictionary = {}
var _sprite: Node2D


func setup(role_name: String, skin := "", kit := {}, tier_name := "stage") -> void:
	frames = Frames.broadcast_set(role_name)
	_sprite = null
	super.setup(role_name, skin, kit, tier_name)
	if frames != null:
		_sprite = Node2D.new()
		_sprite.name = "Frames"
		# The broadcast atlases carry mipmaps: a figure is drawn at a quarter of its rendered size or less.
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(_sprite)
		_sprite.material = frames.material()
		var unit := float(Library.spec()["reference_height"])
		_sprite.scale = Vector2(unit, unit)
		_sprite.draw.connect(_draw_frame)
		_tint()
		pose(_info["idle"], 0.0)


## The original player this figure plays (its skin and hair colours).
func set_player(player: String) -> void:
	if player == player_id and not _look.is_empty():
		return
	player_id = player
	_look = Frames.look(player)
	_tint()


func set_kit(kit: Dictionary) -> void:
	super.set_kit(kit)
	_tint()


func _tint() -> void:
	if _sprite != null:
		Frames.dress(_sprite.material, _kit.get("main", Color("#1d2c52")), _look)


func set_skin(skin: String, tier_name := "") -> void:
	super.set_skin(skin, tier_name)
	_update_visibility()


## True while this figure draws the common player's frames (not the rig parts).
func uses_frames() -> bool:
	return _sprite != null and skin_id == Skins.default_skin() and frames.has_clip(clip)


func pose(clip_name: String, seconds: float) -> void:
	var was := uses_frames()
	super.pose(clip_name, seconds)
	if _sprite == null:
		return
	_frame = frames.index_at(clip_time, clip) if frames.has_clip(clip) else -1
	if uses_frames() != was:
		_update_visibility()
	_sprite.queue_redraw()


func _update_visibility() -> void:
	super._update_visibility()
	if _sprite == null:
		return
	var framed := uses_frames()
	_sprite.visible = framed
	if framed:
		for slot in _sprites:
			_sprites[slot].visible = false


## A hand or the head from the frames (interpolated), else the rig's bone.
func bone_point(bone_name: String) -> Vector2:
	if uses_frames() and bone_name in ["hand_r", "hand_l", "head"]:
		var at: Vector2 = frames.anchor_at(clip_time, bone_name, clip)
		if at.is_finite():
			return transform * (at * float(Library.spec()["reference_height"]))
	return super.bone_point(bone_name)


func _draw_frame() -> void:
	if _frame < 0:
		return
	frames.draw(_sprite, _frame)
