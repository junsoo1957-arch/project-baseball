extends RefCounted
## PB-ART-004-R1 character art sets ("skins"). A skin is a folder <root>/<view>/<part>.png with an optional
## <part>_mask.png kit mask, laid out on the templates in data/characters/rig_spec.json. Final art replaces the
## temporary set by adding a skin (or files) and editing data/characters/character_skins.json; no code changes.
## Lookup for each part: the skin, then its right-limb counterpart (mirrored in front and back views), then the
## default skin. A skin root may also be a user:// folder of plain PNG files, to preview new art on a device
## without re-importing the project. Every part of one view is packed into one colour atlas and one matching mask atlas, so a whole
## character draws with a single texture and material.

const Library := preload("res://scripts/ui/characters/rig_library.gd")
const MANIFEST := "res://data/characters/character_skins.json"
## Space around each packed part so mipmaps do not bleed into neighbours.
const PADDING := 6

static var _manifest: Dictionary = {}
static var _sheets: Dictionary = {}


static func manifest() -> Dictionary:
	if _manifest.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
		_manifest = data if data is Dictionary else {}
	return _manifest


static func default_skin() -> String:
	return manifest().get("default_skin", "")


static func has_skin(skin_id: String) -> bool:
	return manifest().get("skins", {}).has(skin_id)


## The skin for a player (by original player id) or a rig role, else the default.
static func skin_for(player_id := "", role := "") -> String:
	var data := manifest()
	for pair in [[data.get("players", {}), player_id], [data.get("roles", {}), role]]:
		var skin: String = pair[0].get(pair[1], "")
		if not skin.is_empty() and has_skin(skin):
			return skin
	return default_skin()


static func validate(data: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	if int(data.get("schema_version", 0)) != 1:
		errors.append("schema_version must be 1")
	var skins: Dictionary = data.get("skins", {})
	if not skins.has(data.get("default_skin", "")):
		errors.append("default_skin is not a listed skin")
	for skin in skins:
		var scale := float(skins[skin].get("scale", 0.0))
		if scale <= 0.0 or scale > 2.0:
			errors.append("skin %s scale must be in (0, 2]" % skin)
		var root := String(skins[skin].get("root", ""))
		if not root.begins_with("res://") and not root.begins_with("user://"):
			errors.append("skin %s root must be a res:// or user:// folder" % skin)
	for table in ["players", "roles"]:
		for key in data.get(table, {}):
			if not skins.has(data[table][key]):
				errors.append("%s.%s names an unknown skin" % [table, key])
	return errors


## The packed art of one skin and view: texture, mask, and per art name its atlas region and pivot (in atlas
## pixels), plus where each part came from. Cached for the session.
static func sheet(skin_id: String, view: String) -> Dictionary:
	if not has_skin(skin_id):
		skin_id = default_skin()
	var key := skin_id + "|" + view
	if not _sheets.has(key):
		_sheets[key] = _build(skin_id, view)
	return _sheets[key]


static func _skin(skin_id: String) -> Dictionary:
	return manifest()["skins"][skin_id]


static func _counterpart(name: String) -> String:
	var tokens := name.split("_")
	var index := tokens.find("l")
	if index < 0:
		return ""
	tokens[index] = "r"
	return "_".join(tokens)


## Finds the image for one art name: {image, mask, mirrored, source}. An empty image means it is missing.
static func _find(skin_id: String, view: String, name: String) -> Dictionary:
	var mirror_left: bool = Library.spec()["views"][view].get("mirror_left", true)
	var scale := float(_skin(skin_id)["scale"])
	var order := [skin_id]
	if default_skin() != skin_id:
		order.append(default_skin())
	for skin in order:
		var root: String = _skin(skin)["root"].path_join(view)
		for candidate in [name, _counterpart(name)]:
			if candidate.is_empty():
				continue
			var path := root.path_join(candidate + ".png")
			if not _exists(path):
				continue
			var image := _image(path)
			var mask_path := root.path_join(candidate + "_mask.png")
			var mask := _image(mask_path) if _exists(mask_path) else null
			if mask == null or mask.get_size() != image.get_size():
				mask = Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
				mask.fill(Color.BLACK)
			var ratio := scale / float(_skin(skin)["scale"])
			if not is_equal_approx(ratio, 1.0):
				var size := (Vector2(image.get_size()) * ratio).round()
				image.resize(int(size.x), int(size.y), Image.INTERPOLATE_LANCZOS)
				mask.resize(int(size.x), int(size.y), Image.INTERPOLATE_BILINEAR)
			var mirrored: bool = candidate != name and mirror_left
			if mirrored:
				image.flip_x()
				mask.flip_x()
			return {"image": image, "mask": mask, "mirrored": mirrored, "path": path, "skin": skin}
	return {}


static func _exists(path: String) -> bool:
	return ResourceLoader.exists(path) or (path.begins_with("user://") and FileAccess.file_exists(path))


static func _image(path: String) -> Image:
	var image: Image
	if ResourceLoader.exists(path):
		image = (load(path) as Texture2D).get_image()
	else:
		image = Image.load_from_file(path)
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	return image


static func _build(skin_id: String, view: String) -> Dictionary:
	var scale := float(_skin(skin_id)["scale"])
	var overrides: Dictionary = {}
	var extra := String(_skin(skin_id)["root"]).path_join("skin.json")
	if FileAccess.file_exists(extra):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(extra))
		if parsed is Dictionary:
			overrides = parsed.get("pivots", {})
	var entries := []
	var missing := PackedStringArray()
	var sources := {}
	var names := Library.art_names()
	for name in names:
		var found := _find(skin_id, view, name)
		if found.is_empty():
			missing.append(name)
			continue
		var image: Image = found["image"]
		var part := Library.template(view, names[name])
		var pivot := Vector2(part["pivot"][0], part["pivot"][1]) * scale
		var custom: Variant = overrides.get(view + "/" + name)
		if custom is Array and custom.size() == 2:
			pivot = Vector2(custom[0], custom[1])
		elif found["mirrored"]:
			pivot.x = image.get_width() - pivot.x
		entries.append({"name": name, "image": image, "mask": found["mask"], "pivot": pivot})
		sources[name] = "%s%s" % [found["path"].trim_prefix("res://"), " (mirrored)" if found["mirrored"] else ""]
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["image"].get_height() > b["image"].get_height())
	var area := 0
	for entry in entries:
		area += (entry["image"].get_width() + PADDING * 2) * (entry["image"].get_height() + PADDING * 2)
	var width := clampi(nearest_po2(int(ceil(sqrt(area * 1.4)))), 256, 4096)
	var cursor := Vector2i(PADDING, PADDING)
	var shelf := 0
	for entry in entries:
		var size: Vector2i = entry["image"].get_size()
		if cursor.x + size.x + PADDING > width:
			cursor = Vector2i(PADDING, cursor.y + shelf + PADDING * 2)
			shelf = 0
		entry["at"] = cursor
		cursor.x += size.x + PADDING * 2
		shelf = maxi(shelf, size.y)
	var height := nearest_po2(cursor.y + shelf + PADDING)
	var color := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	var mask := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	mask.fill(Color.BLACK)
	var regions := {}
	var pivots := {}
	for entry in entries:
		var image: Image = entry["image"]
		var rect := Rect2i(Vector2i.ZERO, image.get_size())
		color.blit_rect(image, rect, entry["at"])
		mask.blit_rect(entry["mask"], rect, entry["at"])
		regions[entry["name"]] = Rect2(entry["at"], image.get_size())
		pivots[entry["name"]] = entry["pivot"]
	color.fix_alpha_edges()
	color.generate_mipmaps()
	mask.generate_mipmaps()
	return {"skin": skin_id, "view": view, "scale": scale, "texture": ImageTexture.create_from_image(color),
		"mask": ImageTexture.create_from_image(mask), "regions": regions, "pivots": pivots, "sources": sources,
		"missing": missing, "size": Vector2i(width, height)}
