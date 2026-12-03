extends SceneTree
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Pack = preload("res://scripts/services/recruit_pack.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)

func _initialize() -> void:
	var catalog := Catalog.new()
	if not catalog.load_files() or not catalog.enable_signatures():
		printerr(catalog.last_error)
		quit(1)
		return
	check(catalog.player_ids().size() == 62 and catalog.signature_ids().size() == 6, "separate pools")
	var pack := Pack.new()
	if not pack.configure(JSON.parse_string(FileAccess.get_file_as_string(Pack.CONFIG)), catalog):
		quit(1)
		return
	var odds := pack.grade_probabilities()
	check(is_equal_approx(float(odds["SIGNATURE"]), 0.01), "signature odds")
	check(is_equal_approx(float(odds["A"]) + float(odds["B"]) + float(odds["C"]) + float(odds["SIGNATURE"]), 1.0), "odds sum")
	var rng := RandomNumberGenerator.new()
	rng.seed = 421
	var hits := 0
	for i in 2000:
		for id in pack.draw(5, rng):
			if id.begins_with("signature-"):
				hits += 1
	check(hits > 50 and hits < 150, "signature distribution")
	var directory := "user://test-signature-recruit-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var store := Store.new(catalog, directory)
	if not store.open_profile():
		quit(1)
		return
	var id := "signature-phantom-runner"
	var before := store.gold()
	var cost := store.facility_recruit_cost(1)
	check(store.recruit("signature-test", PackedStringArray([id])), "paid recruit")
	check(store.gold() == before - cost, "single charge")
	check(store.recruit("signature-test", PackedStringArray([id])), "retry recruit")
	check(store.gold() == before - cost, "no duplicate charge")
	var reopened := Store.new(catalog, directory)
	if not reopened.open_profile():
		quit(1)
		return
	var card := reopened.club.find_card("recruit-signature-test-0")
	check(card != null and card.player_id == id, "signature reload")
	if card != null:
		check(reopened.club.assign_starter("SS", card.card_instance_id).is_empty(), "signature lineup")
		check(reopened.train_card(card.card_instance_id), "signature training")
		check(reopened.club.find_card(card.card_instance_id).experience > 0, "training applied")
	var absolute := ProjectSettings.globalize_path(directory)
	for name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute)
	print("Signature recruit failures: ", failures)
	quit(0 if failures == 0 else 1)
