extends SceneTree
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Screen = preload("res://scripts/ui/equipment_screen.gd")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var catalog := Catalog.new()
	var directory := "user://equipment-screen-" + Crypto.new().generate_random_bytes(8).hex_encode()
	if not catalog.load_files():
		quit(1)
		return
	var store := Store.new(catalog, directory)
	if not store.open_profile() or not store.initialize_equipment():
		quit(1)
		return
	var screen := Screen.new()
	screen.setup(store, catalog)
	root.add_child(screen)
	screen._select("starter-bat")
	var ok := screen._owners.item_count > 0 and screen._list.get_child_count() == 6
	screen._act("장착")
	ok = ok and store.equipment_snapshot().get("equipped", {}).has("starter-bat")
	screen._act("해제")
	ok = ok and not store.equipment_snapshot().get("equipped", {}).has("starter-bat")
	root.remove_child(screen)
	screen.free()
	var absolute := ProjectSettings.globalize_path(directory)
	for name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute)
	print("Equipment screen smoke: ", ok)
	quit(0 if ok else 1)
