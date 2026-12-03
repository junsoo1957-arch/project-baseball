extends RefCounted
## One instance per match. Keys are card instance IDs, not catalog IDs.
const Catalog = preload("res://scripts/domain/signature_catalog.gd")
const MAX_CHARGE := 100
var _entries: Dictionary = {}
var _seen: Dictionary = {}

func register_player(card_id: String, player: Dictionary) -> bool:
	var role: String = player.get("role", "")
	if card_id.is_empty() or _entries.has(card_id) or not str(player.get("player_id", "")).begins_with("signature-"):
		return false
	if role not in ["batter", "pitcher"] or not Catalog.valid_ability(player.get("signature"), player.get("skills", {})):
		return false
	_entries[card_id] = {"role": role, "charge": 0, "ability": player["signature"].duplicate(true)}
	return true

func charge(card_id: String) -> int:
	return int(_entries.get(card_id, {}).get("charge", 0))

func ready(card_id: String) -> bool:
	return charge(card_id) >= MAX_CHARGE

func record_event(card_id: String, event_id: String, result: String) -> bool:
	if not _entries.has(card_id) or event_id.is_empty():
		return false
	var entry: Dictionary = _entries[card_id]
	var amount := 0
	if entry["role"] == "batter":
		match result:
			"out", "walk", "strikeout": amount = 20
			"single", "double", "triple": amount = 30
			"home_run": amount = 50
	else:
		match result:
			"out": amount = 15
			"strikeout": amount = 25
	if amount == 0:
		return false
	if not _seen.has(card_id):
		_seen[card_id] = {}
	var events: Dictionary = _seen[card_id]
	if events.has(event_id):
		return false
	events[event_id] = true
	entry["charge"] = mini(MAX_CHARGE, charge(card_id) + amount)
	return true

func preview(card_id: String) -> Dictionary:
	if not ready(card_id):
		return {}
	return _entries[card_id]["ability"].duplicate(true)

func activate(card_id: String) -> Dictionary:
	if not ready(card_id):
		return {}
	var entry: Dictionary = _entries[card_id]
	entry["charge"] = 0
	return entry["ability"].duplicate(true)

func ability_info(card_id: String) -> Dictionary:
	return _entries.get(card_id, {}).get("ability", {}).duplicate(true)

func debug_fill(card_id: String) -> bool:
	if not OS.is_debug_build() or not _entries.has(card_id):
		return false
	_entries[card_id]["charge"] = MAX_CHARGE
	return true

func reset_match() -> void:
	_entries.clear()
	_seen.clear()
