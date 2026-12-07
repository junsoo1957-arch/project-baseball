extends RefCounted
## PB-ART-004-R1 shared 2D bone rig for every on-field role (batter, pitcher, catcher, fielder, runner, umpire).
## data/characters/rig_spec.json holds the bones, the three camera views, the part templates and the roles;
## data/characters/rig_clips.json holds the motions as IK targets per key. This script validates both and builds
## one AnimationLibrary per view whose tracks rotate Bone2D nodes and move the root and pelvis.
## Display only: nothing here reads or changes match state.

const SPEC := "res://data/characters/rig_spec.json"
const CLIPS := "res://data/characters/rig_clips.json"
## Two-bone chains solved by IK and the key that moves their end.
const LIMBS := {
	"arm_r": ["arm_upper_r", "arm_lower_r", "hand_r"],
	"arm_l": ["arm_upper_l", "arm_lower_l", "hand_l"],
	"leg_r": ["leg_upper_r", "leg_lower_r", "foot_r"],
	"leg_l": ["leg_upper_l", "leg_lower_l", "foot_l"],
}
const KEY_FIELDS := ["t", "root", "pelvis", "spine", "head", "hand_r", "hand_l", "foot_r", "foot_l", "bat", "glove",
	"foot_r_angle", "foot_l_angle", "bend"]
const MOVED := ["root", "pelvis"]

static var _spec: Dictionary = {}
static var _clips: Dictionary = {}
static var _libraries: Dictionary = {}


static func spec() -> Dictionary:
	if _spec.is_empty():
		_spec = _read(SPEC)
	return _spec


static func clips() -> Dictionary:
	if _clips.is_empty():
		_clips = _read(CLIPS)
	return _clips


static func _read(path: String) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}


static func bone_names() -> PackedStringArray:
	var names := PackedStringArray()
	for pair in spec()["bones"]:
		names.append(pair[0])
	return names


static func parent_of(bone: String) -> String:
	for pair in spec()["bones"]:
		if pair[0] == bone:
			return pair[1]
	return ""


## Node path of each bone below the character node, for animation tracks.
static func bone_paths() -> Dictionary:
	var paths := {}
	for bone in bone_names():
		var chain := PackedStringArray([bone])
		var parent := parent_of(bone)
		while not parent.is_empty():
			chain.insert(0, parent)
			parent = parent_of(parent)
		paths[bone] = "Skeleton/" + "/".join(chain)
	return paths


## Rest offsets of each bone from its parent in one view.
static func rest(view: String) -> Dictionary:
	var offsets := {}
	var table: Dictionary = spec()["views"][view]["rest"]
	for bone in table:
		offsets[bone] = Vector2(table[bone][0], table[bone][1])
	return offsets


static func clip(name: String) -> Dictionary:
	return clips()["clips"].get(name, {})


static func event_time(name: String, event: String, fallback := 0.0) -> float:
	return float(clip(name).get("events", {}).get(event, fallback))


static func clip_length(name: String) -> float:
	return float(clip(name).get("length", 0.0))


## The art file names a view may use, paired with their part slot. Variants share the slot's template.
## PB-CHAR-002: head expressions (head_<name>) and optional parts are listed too; see is_optional().
static func art_names() -> Dictionary:
	var names := {}
	for slot in spec()["parts"]:
		var part: Dictionary = spec()["parts"][slot]
		for name in part.get("variants", [slot]):
			names[name] = slot
		for expression in part.get("expressions", []):
			names[slot + "_" + expression] = slot
	return names


## Art every skin chain must provide: the required parts and their variants, without expressions.
static func required_names() -> PackedStringArray:
	var names := PackedStringArray()
	for name in art_names():
		if not is_optional(name):
			names.append(name)
	return names


## True for optional parts (decorations, held props, ball) and expression heads: a skin may leave them out.
static func is_optional(name: String) -> bool:
	var slot: String = art_names().get(name, "")
	if slot.is_empty():
		return true
	var part: Dictionary = spec()["parts"][slot]
	return part.get("optional", false) or name != slot and not name in part.get("variants", [])


static func expressions() -> PackedStringArray:
	return PackedStringArray(spec()["parts"]["head"].get("expressions", []))


static func template(view: String, slot: String) -> Dictionary:
	var part: Dictionary = spec()["parts"][slot].duplicate()
	if view == "side":
		part.merge(spec().get("side_parts", {}).get(slot, {}), true)
	return part


## Errors in the spec and clip files. An empty result means both are usable.
static func validate(spec_data: Dictionary, clip_data: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	if int(spec_data.get("schema_version", 0)) != 1 or int(clip_data.get("schema_version", 0)) != 1:
		errors.append("schema_version must be 1")
		return errors
	var bones := {}
	for pair in spec_data.get("bones", []):
		if not pair is Array or pair.size() != 2 or (pair[1] != "" and not bones.has(pair[1])):
			errors.append("bone %s needs a parent listed before it" % [pair])
			continue
		bones[pair[0]] = pair[1]
	for limb in LIMBS:
		for bone in LIMBS[limb]:
			if not bones.has(bone):
				errors.append("missing bone " + bone)
	var parts: Dictionary = spec_data.get("parts", {})
	for slot in parts:
		var part: Dictionary = parts[slot]
		if not bones.has(part.get("bone", "")):
			errors.append("part %s is on an unknown bone" % slot)
		for key in ["canvas", "pivot"]:
			if not part.get(key) is Array or part[key].size() != 2:
				errors.append("part %s needs %s [x, y]" % [slot, key])
		if part.get("detached", false) and not part.get("optional", false):
			errors.append("detached part %s must be optional" % slot)
		for expression in part.get("expressions", []):
			if not expression is String or not expression.is_valid_identifier():
				errors.append("part %s expression %s must be a lower-case name" % [slot, expression])
	for view in spec_data.get("views", {}):
		var data: Dictionary = spec_data["views"][view]
		for bone in bones:
			if not data.get("rest", {}).has(bone):
				errors.append("%s rest has no %s" % [view, bone])
		for slot in data.get("order", []):
			if not parts.has(slot):
				errors.append("%s order names unknown part %s" % [view, slot])
			elif parts[slot].get("detached", false):
				errors.append("%s order draws detached part %s" % [view, slot])
		for limb in LIMBS:
			if absf(float(data.get("bend", {}).get(limb, 0))) != 1.0:
				errors.append("%s bend %s must be 1 or -1" % [view, limb])
	for role in spec_data.get("roles", {}):
		var info: Dictionary = spec_data["roles"][role]
		if not spec_data["views"].has(info.get("view", "")):
			errors.append("role %s has an unknown view" % role)
		if not clip_data.get("clips", {}).has(info.get("idle", "")):
			errors.append("role %s idle clip is missing" % role)
		if not info.get("headwear", "") in parts.get("headwear", {}).get("variants", []):
			errors.append("role %s headwear is not a headwear variant" % role)
		for prop in info.get("props", []):
			if not parts.has(prop):
				errors.append("role %s prop %s is not a part" % [role, prop])
	for name in clip_data.get("clips", {}):
		errors.append_array(_validate_clip(name, clip_data["clips"][name], spec_data))
	return errors


static func _validate_clip(name: String, data: Dictionary, spec_data: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	if name.get_slice_count("/") != 2 or not spec_data["views"].has(name.get_slice("/", 0)):
		errors.append("clip %s must be named view/motion" % name)
		return errors
	var length := float(data.get("length", 0.0))
	var keys: Array = data.get("keys", [])
	if length <= 0.0 or keys.is_empty():
		errors.append("clip %s needs a length and keys" % name)
		return errors
	if not is_zero_approx(float(keys[0].get("t", -1))) or not is_equal_approx(float(keys[-1].get("t", -1)), length):
		errors.append("clip %s keys must start at 0 and end at its length" % name)
	var last := -1.0
	for key in keys:
		var t := float(key.get("t", -1))
		if t <= last:
			errors.append("clip %s keys are not in time order" % name)
		last = t
		for field in key:
			if not field in KEY_FIELDS:
				errors.append("clip %s has unknown key field %s" % [name, field])
			elif field in ["root", "pelvis", "hand_r", "hand_l", "foot_r", "foot_l"] \
					and (not key[field] is Array or key[field].size() != 2):
				errors.append("clip %s field %s must be [x, y]" % [name, field])
	for event in data.get("events", {}):
		if float(data["events"][event]) < 0.0 or float(data["events"][event]) > length:
			errors.append("clip %s event %s is outside the clip" % [name, event])
	return errors


## Elbow or knee angles that put the chain's end on target. Returns (upper, lower) on-screen bone rotations,
## where rotation 0 points the limb straight down. bend picks the side the joint bends toward.
static func two_bone(origin: Vector2, target: Vector2, upper: float, lower: float, bend: float) -> Vector2:
	var delta := target - origin
	var distance := clampf(delta.length(), absf(upper - lower) + 0.01, upper + lower - 0.01)
	var aim := delta.angle()
	var inner := acos(clampf((upper * upper + distance * distance - lower * lower) / (2.0 * upper * distance), -1.0, 1.0))
	var first := aim - bend * inner
	var joint := origin + Vector2.from_angle(first) * upper
	var second := (target - joint).angle() if (target - joint).length() > 0.01 else first
	return Vector2(first - PI * 0.5, second - PI * 0.5)


## The pose at rest: hands and feet hang straight below their joints.
static func rest_state(view: String) -> Dictionary:
	var offsets := rest(view)
	var waist: Vector2 = offsets["pelvis"] + offsets["spine"]
	var state := {"root": [0, 0], "pelvis": [0, 0], "spine": 0.0, "head": 0.0, "bend": {}}
	for limb in LIMBS:
		var chain: Array = LIMBS[limb]
		var joint: Vector2 = (waist if limb.begins_with("arm") else offsets["pelvis"]) + offsets[chain[0]]
		var reach: float = offsets[chain[1]].length() + offsets[chain[2]].length()
		var end := joint + Vector2(0, reach)
		state[chain[2]] = [end.x, end.y]
	return state


## Local bone rotations and the root and pelvis positions for one key state.
static func solve(view: String, state: Dictionary) -> Dictionary:
	var offsets := rest(view)
	var bends: Dictionary = spec()["views"][view]["bend"].duplicate()
	bends.merge(state.get("bend", {}), true)
	var pelvis: Vector2 = offsets["pelvis"] + _vec(state.get("pelvis", [0, 0]))
	var spine := deg_to_rad(float(state.get("spine", 0.0)))
	var waist: Vector2 = pelvis + offsets["spine"]
	var rotations := {"root": 0.0, "pelvis": 0.0, "spine": spine, "head": deg_to_rad(float(state.get("head", 0.0)))}
	for limb in LIMBS:
		var chain: Array = LIMBS[limb]
		var is_arm: bool = limb.begins_with("arm")
		var joint: Vector2 = waist + offsets[chain[0]].rotated(spine) if is_arm else pelvis + offsets[chain[0]]
		var parent := spine if is_arm else 0.0
		var angles := two_bone(joint, _vec(state[chain[2]]), offsets[chain[1]].length(), offsets[chain[2]].length(),
			float(bends[limb]))
		rotations[chain[0]] = angles.x - parent
		rotations[chain[1]] = angles.y - angles.x
		var end_rotation := angles.y
		if chain[2] == "hand_r" and state.has("bat"):
			end_rotation = deg_to_rad(float(state["bat"]))
		elif chain[2] == "hand_l" and state.has("glove"):
			end_rotation = deg_to_rad(float(state["glove"]))
		elif chain[2].begins_with("foot"):
			end_rotation = deg_to_rad(float(state.get(chain[2] + "_angle", 0.0)))
		rotations[chain[2]] = end_rotation - angles.y
	return {"rotation": rotations, "position": {"root": offsets["root"] + _vec(state.get("root", [0, 0])), "pelvis": pelvis}}


## Where the chain's end lands for a solved pose, in the character's space. Used to check authored targets.
static func reach(view: String, solved: Dictionary, limb: String) -> Vector2:
	var offsets := rest(view)
	var chain: Array = LIMBS[limb]
	var r: Dictionary = solved["rotation"]
	var pelvis: Vector2 = solved["position"]["pelvis"]
	var spine: float = r["spine"]
	var is_arm := limb.begins_with("arm")
	var base := spine if is_arm else 0.0
	var at: Vector2 = pelvis + offsets["spine"] + offsets[chain[0]].rotated(spine) if is_arm else pelvis + offsets[chain[0]]
	var first: float = base + r[chain[0]]
	at += offsets[chain[1]].rotated(first)
	return at + offsets[chain[2]].rotated(first + r[chain[1]])


static func _vec(value: Variant) -> Vector2:
	return Vector2(float(value[0]), float(value[1])) if value is Array else Vector2.ZERO


## The key states of a clip after carrying values forward, with their times.
static func key_states(name: String) -> Array:
	var view := name.get_slice("/", 0)
	var state := rest_state(view)
	var states := []
	for key in clip(name).get("keys", []):
		var bends: Dictionary = state["bend"].duplicate()
		bends.merge(key.get("bend", {}), true)
		state.merge(key, true)
		state["bend"] = bends
		states.append(state.duplicate(true))
	return states


static func library(view: String) -> AnimationLibrary:
	if _libraries.has(view):
		return _libraries[view]
	var library := AnimationLibrary.new()
	var paths := bone_paths()
	for name in clips()["clips"]:
		if name.get_slice("/", 0) == view:
			library.add_animation(name.get_slice("/", 1), _build(name, paths))
	_libraries[view] = library
	return library


static func _build(name: String, paths: Dictionary) -> Animation:
	var data := clip(name)
	var view := name.get_slice("/", 0)
	var animation := Animation.new()
	animation.length = float(data["length"])
	animation.loop_mode = Animation.LOOP_LINEAR if data.get("loop", false) else Animation.LOOP_NONE
	var tracks := {}
	for bone in bone_names():
		var property := "position" if bone in MOVED else "rotation"
		var track := animation.add_track(Animation.TYPE_VALUE)
		animation.track_set_path(track, NodePath("%s:%s" % [paths[bone], property]))
		animation.track_set_interpolation_type(track, Animation.INTERPOLATION_CUBIC)
		animation.track_set_interpolation_loop_wrap(track, data.get("loop", false))
		tracks[bone] = track
	var previous := {}
	var keys: Array = data["keys"]
	var states := key_states(name)
	for index in keys.size():
		var solved := solve(view, states[index])
		var time := float(keys[index]["t"])
		for bone in bone_names():
			var value: Variant
			if bone in MOVED:
				value = solved["position"][bone]
			else:
				var angle: float = solved["rotation"][bone]
				# Keep each joint on its shortest path between keys so a swing never spins the wrong way.
				if previous.has(bone):
					angle = previous[bone] + wrapf(angle - previous[bone], -PI, PI)
				previous[bone] = angle
				value = angle
			animation.track_insert_key(tracks[bone], time, value)
	return animation
