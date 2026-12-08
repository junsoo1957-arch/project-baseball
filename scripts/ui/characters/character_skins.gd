extends RefCounted
## PB-ART-004-R1 / PB-CHAR-002 character art sets ("skins"). A skin is a folder <root>/<view>/<part>.png with an
## optional <part>_mask.png kit mask, laid out on the templates in data/characters/rig_spec.json. New characters are
## added with files and data/characters/character_skins.json only; no code changes.
##
## Lookup for each art name walks the skin chain: the skin, its "base" skins, then the default skin. In each skin a
## stage-tier "stage" folder (if any) comes before the main folder, and a left limb may reuse its right counterpart
## (mirrored in front and back views). Optional parts (decorations, held props, the ball, expression heads) are
## simply left out when no skin in the chain draws them. Per-folder skin.json may set pivots, tips (bat barrel end)
## and "show" rules (the clips in which a held prop is visible).
##
## Two tiers: "stage" (small broadcast figures, default scale 0.5) and "close" (direct batting, cut-ins: the skin's
## full scale). Each sheet packs only the art one role draws in one view, trimmed of transparent margins, into one
## colour atlas and one RGB mask atlas, so a character draws with a single texture and material. Sheets are cached
## and reference counted by the rigs that use them; unused sheets stay in a small LRU list and are evicted past the
## memory budget in the manifest's "stage" policy. A root may also be a user:// folder of plain PNG files, to preview
## new art on a device without re-importing the project.

const Library := preload("res://scripts/ui/characters/rig_library.gd")
const MANIFEST := "res://data/characters/character_skins.json"
## Space around each packed part so mipmaps do not bleed into neighbours.
const PADDING := 6
const TIERS := ["stage", "close"]
const POLICY := {"individual": ["batter", "pitcher", "catcher", "runner"], "stage_scale": 0.5, "budget_mb": 48.0,
	"keep_unused": 8}
## Decoded source images kept between sheet builds (bytes).
const SOURCE_CACHE := 24 * 1048576

static var _manifest: Dictionary = {}
static var _sheets: Dictionary = {}
static var _refs: Dictionary = {}
static var _unused: Array[String] = []
static var _meta: Dictionary = {}
static var _needed: Dictionary = {}
static var _found: Dictionary = {}
static var _policy: Dictionary = {}
static var _sources: Dictionary = {}
static var _source_order: Array[String] = []
static var _source_bytes := 0
## Sheets built since start (or reset), for tests and measurements.
static var builds := 0


static func manifest() -> Dictionary:
	if _manifest.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
		_manifest = data if data is Dictionary else {}
	return _manifest


## Adds skins and player or role mappings, and overrides stage policy entries, at run time (art previews, tests).
## Existing entries are replaced.
static func register(data: Dictionary) -> void:
	var target := manifest()
	if data.has("stage"):
		if not target.has("stage"):
			target["stage"] = {}
		target["stage"].merge(data["stage"], true)
	for table in ["skins", "players", "roles"]:
		if not target.has(table):
			target[table] = {}
		for key in data.get(table, {}):
			target[table][key] = data[table][key]
			if table == "skins":
				_forget(key)
	_needed.clear()
	_found.clear()
	_policy = {}


## Drops the manifest and every cache so the next call reads the files again.
static func reset() -> void:
	_manifest = {}
	_sheets.clear()
	_refs.clear()
	_unused.clear()
	_meta.clear()
	_needed.clear()
	_found.clear()
	_policy = {}
	_sources.clear()
	_source_order.clear()
	_source_bytes = 0
	builds = 0


static func default_skin() -> String:
	return manifest().get("default_skin", "")


static func has_skin(skin_id: String) -> bool:
	return manifest().get("skins", {}).has(skin_id)


static func policy() -> Dictionary:
	if _policy.is_empty():
		_policy = POLICY.duplicate(true)
		_policy.merge(manifest().get("stage", {}), true)
	return _policy


## The skin for a player (by original player id) or a rig role, else the default.
static func skin_for(player_id := "", role := "") -> String:
	var data := manifest()
	for pair in [[data.get("players", {}), player_id], [data.get("roles", {}), role]]:
		var skin: String = pair[0].get(pair[1], "")
		if not skin.is_empty() and has_skin(skin):
			return skin
	return default_skin()


## The skin a broadcast figure wears: the player's own for the roles in the stage policy, the role's otherwise.
static func stage_skin(player_id: String, role: String) -> String:
	return skin_for(player_id if role in policy()["individual"] else "", role)


static func validate(data: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	if int(data.get("schema_version", 0)) != 1:
		errors.append("schema_version must be 1")
	var skins: Dictionary = data.get("skins", {})
	if not skins.has(data.get("default_skin", "")):
		errors.append("default_skin is not a listed skin")
	for skin in skins:
		var entry: Dictionary = skins[skin]
		var scale := float(entry.get("scale", 0.0))
		if scale <= 0.0 or scale > 2.0:
			errors.append("skin %s scale must be in (0, 2]" % skin)
		for root in [entry.get("root", ""), entry.get("stage", {}).get("root", "res://")]:
			if not String(root).begins_with("res://") and not String(root).begins_with("user://"):
				errors.append("skin %s root must be a res:// or user:// folder" % skin)
		if entry.has("fallback") and not entry["fallback"] is bool:
			errors.append("skin %s fallback must be true or false" % skin)
		if entry.has("stage_scale") and (float(entry["stage_scale"]) <= 0.0 or float(entry["stage_scale"]) > scale):
			errors.append("skin %s stage_scale must be in (0, scale]" % skin)
		if entry.has("stage") and (float(entry["stage"].get("scale", 0.0)) <= 0.0 or float(entry["stage"]["scale"]) > scale):
			errors.append("skin %s stage folder scale must be in (0, scale]" % skin)
		var seen := {skin: true}
		var base: String = entry.get("base", "")
		while not base.is_empty():
			if not skins.has(base) or seen.has(base):
				errors.append("skin %s base chain is broken or circular at %s" % [skin, base])
				break
			seen[base] = true
			base = skins[base].get("base", "")
	for table in ["players", "roles"]:
		for key in data.get(table, {}):
			if not skins.has(data[table][key]):
				errors.append("%s.%s names an unknown skin" % [table, key])
	var stage: Dictionary = data.get("stage", {})
	for role in stage.get("individual", []):
		if not Library.spec()["roles"].has(role):
			errors.append("stage.individual names unknown role %s" % role)
	if stage.has("budget_mb") and float(stage["budget_mb"]) <= 0.0:
		errors.append("stage.budget_mb must be positive")
	return errors


## The skin and its bases, then the default skin. A skin with "fallback": false (finished character art) stops the
## chain at its last base instead, so a part it lacks is left out rather than drawn in the temporary style.
static func chain(skin_id: String) -> PackedStringArray:
	var order := PackedStringArray()
	var skins: Dictionary = manifest().get("skins", {})
	var current := skin_id if skins.has(skin_id) else default_skin()
	var fallback := true
	while skins.has(current) and not current in order:
		order.append(current)
		fallback = fallback and bool(skins[current].get("fallback", true))
		current = skins[current].get("base", "")
	if fallback and not default_skin() in order and skins.has(default_skin()):
		order.append(default_skin())
	return order


## The skin chain's "show" rules (slot: clips), the first skin to name a slot winning. An empty list hides the slot.
static func show_rules(skin_id: String) -> Dictionary:
	var show := {}
	for skin in chain(skin_id):
		for root in [manifest()["skins"][skin].get("stage", {}).get("root", ""), manifest()["skins"][skin]["root"]]:
			if not String(root).is_empty():
				var rules: Dictionary = _settings(root).get("show", {})
				for slot in rules:
					if not show.has(slot):
						show[slot] = PackedStringArray(rules[slot])
	return show


## PB-CHAR-ASSET-001-R1: the skin chain's rig settings from skin.json "rig", the first skin to name an entry winning:
## "on_top" (view: [slots] drawn above every other part, or {slot: level} for layers above one another). R2 dropped
## "follow" (a painted arm turning part of its bone's swing): the profile arm now has its own sleeve and forearm.
static func rig_rules(skin_id: String) -> Dictionary:
	var rules := {"on_top": {}}
	for skin in chain(skin_id):
		for root in [manifest()["skins"][skin].get("stage", {}).get("root", ""), manifest()["skins"][skin]["root"]]:
			if not String(root).is_empty():
				var rig: Dictionary = _settings(root).get("rig", {})
				for table in rules:
					var entries: Dictionary = rig.get(table, {})
					for entry in entries:
						if not rules[table].has(entry):
							rules[table][entry] = entries[entry]
	return rules


## Pixels per rig pixel of a skin's sheets in a tier. The stage tier never upscales.
static func tier_scale(skin_id: String, tier: String) -> float:
	var entry: Dictionary = manifest()["skins"][skin_id]
	var full := float(entry["scale"])
	if tier != "stage":
		return full
	if entry.has("stage"):
		return float(entry["stage"]["scale"])
	return minf(full, float(entry.get("stage_scale", policy()["stage_scale"])))


## The art one role draws in a view, found anywhere in the skin chain. Required art is always listed (missing art is
## reported by the sheet); optional art only when some skin draws it. An empty role lists every art name.
static func needed(skin_id: String, view: String, tier := "stage", role := "") -> PackedStringArray:
	var memo := "%s|%s|%s|%s" % [skin_id, view, tier, role]
	if not _needed.has(memo):
		_needed[memo] = _list(skin_id, view, tier, role)
	return _needed[memo]


static func _list(skin_id: String, view: String, tier: String, role: String) -> PackedStringArray:
	var info: Dictionary = Library.spec()["roles"].get(role, {})
	var names := PackedStringArray()
	var all := Library.art_names()
	var show := show_rules(skin_id)
	for name in all:
		var slot: String = all[name]
		# A slot the skin never shows (such as headwear on a bare-headed character) needs no art.
		if show.has(slot) and show[slot].is_empty():
			continue
		if not info.is_empty():
			if slot == "headwear" and name != info["headwear"]:
				continue
			if slot != "head" and slot != "headwear" and name != info.get("variants", {}).get(slot, slot):
				continue
			if slot in ["bat", "glove"] and not slot in info.get("props", []):
				continue
			if slot == "ball" and role != "pitcher":
				continue
		if Library.is_optional(name) and _locate(skin_id, view, tier, name).is_empty():
			continue
		names.append(name)
	names.sort()
	return names


## The tier whose sheet a request uses: "close" falls back to "stage" when both would hold the same pixels.
static func effective_tier(skin_id: String, tier: String) -> String:
	if tier != "close":
		return "stage"
	for skin in chain(skin_id):
		if manifest()["skins"][skin].has("stage") or not is_equal_approx(tier_scale(skin, "stage"), tier_scale(skin, "close")):
			return "close"
	return "stage"


static func key(skin_id: String, view: String, tier := "stage", role := "") -> String:
	if not has_skin(skin_id):
		skin_id = default_skin()
	tier = effective_tier(skin_id, tier)
	return "%s|%s|%s|%d" % [skin_id, view, tier, hash(",".join(needed(skin_id, view, tier, role)))]


## A sheet for a rig to draw with; call release(sheet["key"]) when the rig stops using it.
static func acquire(skin_id: String, view: String, tier := "stage", role := "") -> Dictionary:
	var sheet := sheet(skin_id, view, tier, role)
	_refs[sheet["key"]] = int(_refs.get(sheet["key"], 0)) + 1
	_unused.erase(sheet["key"])
	return sheet


static func release(sheet_key: String) -> void:
	if not _refs.has(sheet_key):
		return
	_refs[sheet_key] -= 1
	if _refs[sheet_key] <= 0:
		_refs.erase(sheet_key)
		if _sheets.has(sheet_key):
			_unused.append(sheet_key)
		_evict()


## Builds a sheet ahead of use and keeps it in the unused list. Returns true if it had to be built now.
static func warm(skin_id: String, view: String, tier := "stage", role := "") -> bool:
	var before := builds
	sheet(skin_id, view, tier, role)
	return builds != before


## Decodes a sheet's source files into the source cache without building it, so a caller can spread the work of
## warm() over two frames. Returns true when there was something to load.
static func fetch(skin_id: String, view: String, tier := "stage", role := "") -> bool:
	if not has_skin(skin_id):
		skin_id = default_skin()
	tier = effective_tier(skin_id, tier)
	if _sheets.has(key(skin_id, view, tier, role)):
		return false
	var loaded := false
	for name in needed(skin_id, view, tier, role):
		var found := _locate(skin_id, view, tier, name)
		if found.is_empty():
			continue
		for path in [found["path"], found["path"].get_basename() + "_mask.png"]:
			if not _sources.has(path) and _exists(path):
				_image(path)
				loaded = true
	return loaded


static func is_ready(skin_id: String, view: String, tier := "stage", role := "") -> bool:
	return _sheets.has(key(skin_id, view, tier, role))


## The packed art of one skin, view, tier and role: texture, mask, and per art name its atlas region, pivot and
## tip (in atlas pixels) and its pixels per rig pixel (the tier's scale, or less for art inherited from a
## lower-resolution skin), plus where each part came from. Cached; not counted as in use (see acquire()).
static func sheet(skin_id: String, view: String, tier := "stage", role := "") -> Dictionary:
	if not has_skin(skin_id):
		skin_id = default_skin()
	tier = effective_tier(skin_id, tier)
	var sheet_key := key(skin_id, view, tier, role)
	if not _sheets.has(sheet_key):
		_sheets[sheet_key] = _build(skin_id, view, tier, needed(skin_id, view, tier, role))
		_sheets[sheet_key]["key"] = sheet_key
		builds += 1
		if not _refs.has(sheet_key):
			_unused.append(sheet_key)
		_evict(sheet_key)
	elif _unused.has(sheet_key):
		_unused.erase(sheet_key)
		_unused.append(sheet_key)
	return _sheets[sheet_key]


## Sheet count, sheets in use, estimated texture memory (colour + mask with mipmaps) and builds so far.
static func stats() -> Dictionary:
	var bytes := 0
	for sheet_key in _sheets:
		bytes += int(_sheets[sheet_key]["bytes"])
	return {"sheets": _sheets.size(), "in_use": _refs.size(), "unused": _unused.size(), "bytes": bytes, "builds": builds}


## Drops the least recently used unused sheets past the policy's count or memory budget. Sheets in use are never
## dropped (so the budget is soft), nor `keep`, the sheet being handed out.
static func _evict(keep := "") -> void:
	var limits := policy()
	var budget := float(limits["budget_mb"]) * 1048576.0
	var bytes := int(stats()["bytes"])
	var index := 0
	while index < _unused.size() and (_unused.size() > int(limits["keep_unused"]) or bytes > budget):
		if _unused[index] == keep:
			index += 1
			continue
		var old: String = _unused[index]
		_unused.remove_at(index)
		bytes -= int(_sheets[old]["bytes"])
		_sheets.erase(old)


static func _forget(skin_id: String) -> void:
	_meta.clear()
	for sheet_key in _sheets.keys():
		if sheet_key.begins_with(skin_id + "|") and not _refs.has(sheet_key):
			_sheets.erase(sheet_key)
			_unused.erase(sheet_key)


static func _counterpart(name: String) -> String:
	var slot: String = Library.art_names().get(name, "")
	if slot.is_empty() or not Library.spec()["parts"][slot].has("mirror"):
		return ""
	var tokens := name.split("_")
	var index := tokens.find("l")
	if index < 0:
		return ""
	tokens[index] = "r"
	return "_".join(tokens)


## Where one art name comes from: {path, skin, scale, mirrored}, or empty when no skin in the chain has it.
static func _locate(skin_id: String, view: String, tier: String, name: String) -> Dictionary:
	var memo := "%s|%s|%s|%s" % [skin_id, view, tier, name]
	if not _found.has(memo):
		_found[memo] = _search(skin_id, view, tier, name)
	return _found[memo]


static func _search(skin_id: String, view: String, tier: String, name: String) -> Dictionary:
	var mirror_left: bool = Library.spec()["views"][view].get("mirror_left", true)
	for skin in chain(skin_id):
		var entry: Dictionary = manifest()["skins"][skin]
		var folders := []
		if tier == "stage" and entry.has("stage"):
			folders.append([String(entry["stage"]["root"]), float(entry["stage"]["scale"])])
		folders.append([String(entry["root"]), float(entry["scale"])])
		for folder in folders:
			for candidate in [name, _counterpart(name)]:
				if candidate.is_empty():
					continue
				var path: String = folder[0].path_join(view).path_join(candidate + ".png")
				if _exists(path):
					return {"path": path, "skin": skin, "scale": folder[1], "root": folder[0],
						"mirrored": candidate != name and mirror_left}
	return {}


## Per-folder art settings from <root>/skin.json: pivots, tips ("view/name": [x, y] in that folder's PNG pixels)
## show ("slot": [clips]) and rig ("on_top").
static func _settings(root: String) -> Dictionary:
	if not _meta.has(root):
		var parsed: Variant = null
		var path := root.path_join("skin.json")
		if FileAccess.file_exists(path):
			parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		_meta[root] = parsed if parsed is Dictionary else {}
	return _meta[root]


static func _exists(path: String) -> bool:
	return ResourceLoader.exists(path) or (path.begins_with("user://") and FileAccess.file_exists(path))


## A decoded RGBA copy of a source file; decoded files are kept for a while because roles share parts.
static func _image(path: String) -> Image:
	if not _sources.has(path):
		var image: Image
		if ResourceLoader.exists(path):
			image = (load(path) as Texture2D).get_image()
		else:
			image = Image.load_from_file(path)
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		_sources[path] = image
		_source_order.append(path)
		_source_bytes += image.get_data_size()
		while _source_bytes > SOURCE_CACHE and _source_order.size() > 1:
			var old: String = _source_order.pop_front()
			_source_bytes -= _sources[old].get_data_size()
			_sources.erase(old)
	return (_sources[path] as Image).duplicate()


static func _build(skin_id: String, view: String, tier: String, names: PackedStringArray) -> Dictionary:
	var scale := tier_scale(skin_id, tier)
	var entries := []
	var missing := PackedStringArray()
	var sources := {}
	var tips := {}
	var all := Library.art_names()
	for name in names:
		var found := _locate(skin_id, view, tier, name)
		if found.is_empty():
			missing.append(name)
			continue
		var image := _image(found["path"])
		var mask_path: String = found["path"].get_basename() + "_mask.png"
		var mask := _image(mask_path) if _exists(mask_path) else null
		if mask == null or mask.get_size() != image.get_size():
			mask = Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
			mask.fill(Color.BLACK)
		var settings := _settings(found["root"])
		var part := Library.template(view, all[name])
		var source_name: String = found["path"].get_file().get_basename()
		var pivot := _point(settings.get("pivots", {}), view, source_name, part.get("pivot"), found["scale"])
		var tip := _point(settings.get("tips", {}), view, source_name, part.get("tip"), found["scale"])
		# Never upscale: a part inherited from a lower-resolution skin keeps its own resolution.
		var part_scale := minf(scale, float(found["scale"]))
		var ratio := part_scale / float(found["scale"])
		if is_equal_approx(ratio, 0.5) and image.get_width() % 2 == 0 and image.get_height() % 2 == 0:
			# The usual full-to-stage step: a box filter, several times faster than Lanczos at this ratio.
			image.shrink_x2()
			mask.shrink_x2()
			pivot *= ratio
			tip *= ratio
		elif not is_equal_approx(ratio, 1.0):
			var size := (Vector2(image.get_size()) * ratio).round().max(Vector2.ONE)
			image.resize(int(size.x), int(size.y), Image.INTERPOLATE_LANCZOS)
			mask.resize(int(size.x), int(size.y), Image.INTERPOLATE_BILINEAR)
			pivot *= ratio
			tip *= ratio
		if found["mirrored"]:
			image.flip_x()
			mask.flip_x()
			pivot.x = image.get_width() - pivot.x
			tip.x = image.get_width() - tip.x
		var used := image.get_used_rect()
		if used.size.x <= 0 or used.size.y <= 0:
			if not Library.is_optional(name):
				missing.append(name)
			continue
		# Trim, then keep PADDING clear pixels around the part with its edge colours bled into them, so filtering and
		# mipmaps never pull in black. Done per part: over the whole atlas's empty space it cost several times more.
		var padded := Image.create_empty(used.size.x + PADDING * 2, used.size.y + PADDING * 2, false, Image.FORMAT_RGBA8)
		padded.blit_rect(image, used, Vector2i(PADDING, PADDING))
		padded.fix_alpha_edges()
		image = padded
		mask.convert(Image.FORMAT_RGB8)
		var padded_mask := Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGB8)
		padded_mask.blit_rect(mask, used, Vector2i(PADDING, PADDING))
		mask = padded_mask
		pivot -= Vector2(used.position)
		tip -= Vector2(used.position)
		entries.append({"name": name, "image": image, "mask": mask, "pivot": pivot, "scale": part_scale})
		if part.has("tip") or settings.get("tips", {}).has(view + "/" + source_name):
			tips[name] = tip
		sources[name] = "%s%s" % [found["path"].trim_prefix("res://"), " (mirrored)" if found["mirrored"] else ""]
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["image"].get_height() > b["image"].get_height())
	# Shelf packing of the padded images; each region is the part inside its padding.
	var area := 0
	for entry in entries:
		area += entry["image"].get_width() * entry["image"].get_height()
	var width := clampi(nearest_po2(int(ceil(sqrt(area * 1.3)))), 64, 4096)
	var cursor := Vector2i.ZERO
	var shelf := 0
	for entry in entries:
		var size: Vector2i = entry["image"].get_size()
		if cursor.x + size.x > width:
			cursor = Vector2i(0, cursor.y + shelf)
			shelf = 0
		entry["at"] = cursor
		cursor.x += size.x
		shelf = maxi(shelf, size.y)
	var height := nearest_po2(cursor.y + shelf)
	var color := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	var mask := Image.create_empty(width, height, false, Image.FORMAT_RGB8)
	var regions := {}
	var pivots := {}
	var scales := {}
	for entry in entries:
		var image: Image = entry["image"]
		var rect := Rect2i(Vector2i.ZERO, image.get_size())
		color.blit_rect(image, rect, entry["at"])
		mask.blit_rect(entry["mask"], rect, entry["at"])
		regions[entry["name"]] = Rect2(entry["at"] + Vector2i(PADDING, PADDING), image.get_size() - Vector2i(PADDING, PADDING) * 2)
		pivots[entry["name"]] = entry["pivot"]
		scales[entry["name"]] = entry["scale"]
	color.generate_mipmaps()
	mask.generate_mipmaps()
	var show := show_rules(skin_id)
	return {"skin": skin_id, "view": view, "tier": tier, "scale": scale, "texture": ImageTexture.create_from_image(color),
		"mask": ImageTexture.create_from_image(mask), "regions": regions, "pivots": pivots, "tips": tips,
		"scales": scales,
		"sources": sources, "missing": missing, "show": show, "rig": rig_rules(skin_id), "size": Vector2i(width, height),
		"bytes": int(width * height * 7 * 4.0 / 3.0)}


## A point from a skin.json table ("view/name": [x, y], in the folder's PNG pixels) or the template (rig pixels).
static func _point(table: Dictionary, view: String, name: String, fallback: Variant, scale: float) -> Vector2:
	var custom: Variant = table.get(view + "/" + name)
	if custom is Array and custom.size() == 2:
		return Vector2(custom[0], custom[1])
	if fallback is Array and fallback.size() == 2:
		return Vector2(fallback[0], fallback[1]) * scale
	return Vector2.ZERO
