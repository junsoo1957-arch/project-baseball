extends RefCounted
## Owns the live profile and the only write path for a user's save files.

const FreeRecruit = preload("res://scripts/services/free_recruitment.gd")
const Facilities = preload("res://scripts/domain/club_facilities.gd")
const Tutorial = preload("res://scripts/domain/tutorial.gd")
const Missions = preload("res://scripts/domain/missions.gd")
const EquipmentDrop = preload("res://scripts/domain/equipment_drop.gd")
const Economy = preload("res://scripts/domain/gold_economy.gd")
const Codec = preload("res://scripts/infrastructure/profile_codec.gd")
const Card = preload("res://scripts/domain/player_card.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Tactics = preload("res://scripts/domain/offense_tactics.gd")
const Growth = preload("res://scripts/domain/player_growth.gd")
const Club = preload("res://scripts/domain/club.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")
const Season = preload("res://scripts/domain/league_season.gd")
const SeasonReward = preload("res://scripts/domain/season_reward.gd")
const Equipment = preload("res://scripts/domain/equipment_inventory.gd")
const DEFAULT_DIRECTORY := "user://profile"

var club: Club
var economy: Economy
var last_claim_gold := 0
var _clock: Callable
var _offline_pending: Dictionary = {}
var _foreground := false
var growth: Growth
var tactics := Tactics.new()
var last_recruitment: Array = []
var _free_recruitment := FreeRecruit.new()
var _free_config_loaded := false
var _recruit_pending: Dictionary = {}
var _recruit_journal_invalid := false
var last_training: Dictionary = {}
var _committed_awards: Dictionary = {}
var status := "Save data not loaded."
var _catalog: Catalog
var _directory: String
var _data: Dictionary = {}
var _pending: Dictionary = {}
var _match_journal_invalid := false
var _dirty := false
var _last_access_pending := 0
var _backup_refresh_failed := false


func _init(catalog: Catalog, directory: String = DEFAULT_DIRECTORY, clock: Callable = Callable()) -> void:
	_catalog = catalog
	_directory = directory
	_clock = clock
	var model_economy := Economy.new()
	if model_economy.configure(JSON.parse_string(FileAccess.get_file_as_string(Economy.CONFIG)),
			JSON.parse_string(FileAccess.get_file_as_string(Economy.IDLE_CONFIG))):
		economy = model_economy
	tactics.configure(JSON.parse_string(FileAccess.get_file_as_string(Tactics.CONFIG)))
	var model := Growth.new()
	if model.configure(JSON.parse_string(FileAccess.get_file_as_string(Growth.CONFIG)),
			JSON.parse_string(FileAccess.get_file_as_string(Catalog.TEST_SCHEMA))):
		growth = model


var last_upgrade: Dictionary = {}

func upgrade_item(item_id: String, operation_id: String) -> bool:
	last_upgrade = {}
	if club == null or operation_id.is_empty() or operation_id.length() > 128:
		return _fail("Invalid upgrade request.")
	var inventory := equipment_snapshot()
	if inventory.is_empty():
		return _fail("Initialize equipment first.")
	var operations: Dictionary = inventory.get("upgrade_operations", {})
	if operations.has(operation_id):
		if operations[operation_id]["item_id"] != item_id:
			return _fail("Upgrade operation ID already used.")
		last_upgrade = operations[operation_id].duplicate(true)
		return true
	if operations.size() >= 10000:
		return _fail("Upgrade history limit reached.")
	var pity: Dictionary = inventory.get("pity", {})
	for item in inventory["items"]:
		if item["id"] != item_id:
			continue
		var target := int(item["upgrade"]) + 1
		if target > Equipment.MAX_UPGRADE:
			return _fail("Equipment is already at maximum upgrade.")
		var cost := facility_upgrade_cost(item["grade"], target)
		if gold() < cost:
			return _fail("Not enough GOLD.")
		var material_fee := Equipment.material_cost(target)
		if int(inventory.get("materials", 0)) < material_fee:
			return _fail("Not enough upgrade materials.")
		if material_fee > 0:
			inventory["materials"] = int(inventory.get("materials", 0)) - material_fee
		var failures := int(pity.get(item_id, 0))
		var success := Equipment.upgrade_result(target, failures, _upgrade_roll())
		if success:
			item["upgrade"] = target
			pity.erase(item_id)
		else:
			pity[item_id] = failures + 1
		var receipt := {"item_id": item_id, "target": target, "success": success, "gold": cost}
		operations[operation_id] = receipt
		inventory["pity"] = pity
		inventory["upgrade_operations"] = operations
		if not _save_transaction("", "", 0, false, {}, [], inventory, cost, operation_id):
			return false
		last_upgrade = receipt.duplicate(true)
		return true
	return _fail("Equipment not owned.")

func _upgrade_roll() -> int:
	return randi_range(0, 99)

func set_equipment_lock(item_id: String, locked: bool) -> bool:
	var inventory := equipment_snapshot()
	for item in inventory.get("items", []):
		if item["id"] == item_id:
			item["locked"] = locked
			return _save_transaction("", "", 0, false, {}, [], inventory)
	return _fail("Equipment not owned.")

func salvage_item(item_id: String) -> bool:
	var inventory := equipment_snapshot()
	var equipped: Dictionary = inventory.get("equipped", {})
	var items: Array = inventory.get("items", [])
	for index in range(items.size()):
		var item: Dictionary = items[index]
		if item["id"] != item_id:
			continue
		if item["locked"] or equipped.has(item_id):
			return _fail("Equipment is protected.")
		inventory["materials"] = int(inventory.get("materials", 0)) + Equipment.salvage_value(item)
		items.remove_at(index)
		var pity: Dictionary = inventory.get("pity", {})
		pity.erase(item_id)
		return _save_transaction("", "", 0, false, {}, [], inventory)
	return _fail("Equipment not owned.")

func fuse_items(ids: PackedStringArray) -> bool:
	if ids.size() != 3 or ids[0] == ids[1] or ids[0] == ids[2] or ids[1] == ids[2]:
		return _fail("Choose three distinct items.")
	var inventory := equipment_snapshot()
	var items: Array = inventory.get("items", [])
	var equipped: Dictionary = inventory.get("equipped", {})
	var selected: Array[Dictionary] = []
	for item in items:
		if item["id"] in ids:
			if item["locked"] or equipped.has(item["id"]) or int(item["upgrade"]) != 0:
				return _fail("Only unprotected +0 items can be fused.")
			selected.append(item)
	if selected.size() != 3:
		return _fail("Equipment not owned.")
	var grade: String = selected[0]["grade"]
	var slot: String = selected[0]["slot"]
	var tier := Equipment.GRADES.find(grade)
	if tier < 0 or tier >= 4:
		return _fail("Fusion grade limit reached.")
	for item in selected:
		if item["grade"] != grade or item["slot"] != slot:
			return _fail("Choose matching equipment.")
	var new_id := "fusion-" + Crypto.new().generate_random_bytes(16).hex_encode()
	var pity: Dictionary = inventory.get("pity", {})
	for item in selected:
		items.erase(item)
		pity.erase(item["id"])
	items.append({"id": new_id, "slot": slot, "grade": Equipment.GRADES[tier + 1], "upgrade": 0, "locked": false})
	return _save_transaction("", "", 0, false, {}, [], inventory)

func equipment_snapshot() -> Dictionary:
	var inventory: Dictionary = _data.get("extensions", {}).get("equipment", {})
	return inventory.duplicate(true)


func initialize_equipment() -> bool:
	if club == null:
		return _fail("Equipment requires a profile.")
	if _data["extensions"].has("equipment"):
		return true
	return _save_transaction("", "", 0, false, {}, [], Equipment.starter())


func snapshot() -> Dictionary:
	return _data.duplicate(true)


func open_profile() -> bool:
	var primary := _read(_path(false))
	var backup := _read(_path(true))
	if primary["state"] == "future" or backup["state"] == "future":
		return _fail("A newer save version exists. Files were preserved.")
	if primary["state"] == "valid":
		_adopt(primary)
		status = "Save loaded."
		_migrate_economy()
		_resume_matches()
		_resume_recruitment()
		return true
	if backup["state"] == "valid":
		_adopt(backup)
		if not _replace(_path(false), backup["data"]):
			status = "Backup loaded. Could not restore the main save."
		else:
			status = "Recovered from the last valid backup."
		_migrate_economy()
		_resume_matches()
		_resume_recruitment()
		return true
	if primary["state"] == "missing" and backup["state"] == "missing" \
			and not _exists(_path(false) + ".tmp") and not _exists(_path(true) + ".tmp") \
			and not _exists(_journal_path()) and not _exists(_match_journal_path()) \
			and not _exists(_journal_path() + ".tmp") and not _exists(_match_journal_path() + ".tmp"):
		return reset_profile()
	return _fail("No valid save or backup. Files were preserved.")


func reload() -> bool:
	if (_dirty or not _pending.is_empty() or has_pending_recruitment()) and not save_now():
		return false
	return open_profile()


func visit() -> bool:
	if club == null:
		return false
	var now := _now()
	if int(_data["last_access_at"]) >= now:
		return true
	_last_access_pending = maxi(_last_access_pending, now)
	_dirty = true
	var previous_status := status
	if not save_now():
		return false
	if previous_status.begins_with("Recovered"):
		status = previous_status
	return true


func club_changed() -> bool:
	_dirty = true
	return save_now()


func flush_if_needed() -> bool:
	return save_now() if _dirty or not _pending.is_empty() or has_pending_recruitment() else true


func save_now() -> bool:
	return _save_transaction("")


func train_card(card_id: String, development: bool = false) -> bool:
	last_training = {}
	if club == null or growth == null or economy == null or card_id.is_empty() \
			or (development and not OS.has_feature("editor")):
		return _fail("Training is unavailable.")
	return _save_transaction(card_id, "", 0 if development else economy.training_cost)


func default_tactic() -> String:
	return _data.get("extensions", {}).get("tactics", {}).get("offense", Tactics.DEFAULT)


func set_default_tactic(id: String) -> bool:
	if club == null or not tactics.supports(id):
		return _fail("Invalid offensive tactic.")
	return _save_transaction("", id)


func match_awards(id: String) -> Array:
	var award: Dictionary = _committed_awards.get(id, {})
	return award.get("players", []).duplicate(true)


## Read-only copy of the saved season.
func league_snapshot() -> Dictionary:
	var saved: Dictionary = _data.get("extensions", {}).get("league", {})
	return saved.duplicate(true)


func league_reward() -> Dictionary:
	var receipt: Dictionary = _data.get("extensions", {}).get("league_reward", {})
	return receipt.duplicate(true)


func league_history(limit := 0) -> Array:
	var history: Array = _data.get("extensions", {}).get("league_history", [])
	return (history.slice(-limit) if limit > 0 else history).duplicate(true)


func league_season_summary(season: Season) -> Dictionary:
	var totals: Dictionary = _data["extensions"].get("league_progress", {})
	for row in season.standings():
		if row["club_id"] == club.club_id:
			return {"wins": row["wins"], "losses": row["losses"], "draws": row["draws"],
				"win_pct": row["win_pct"], "match_gold": int(totals.get("match_gold", 0)),
				"xp": int(totals.get("xp", 0)), "level_ups": int(totals.get("level_ups", 0))}
	return {}


func start_next_league() -> bool:
	if club == null:
		return _fail("League unavailable.")
	var old := Season.new()
	if not old.restore(league_snapshot()) or not old.is_complete():
		return _fail("Complete the season first.")
	var receipt := league_reward()
	if receipt.is_empty():
		return _fail("Season reward must be saved first.")
	var history := league_history()
	var tier := SeasonReward.next_tier(SeasonReward.tier(receipt["season_id"]), int(receipt["rank"]))
	receipt["stats"] = league_season_summary(old)
	history.append(receipt)
	var next := Season.new()
	var id := "%s:season-%d:tier-%d" % [club.club_id, history.size() + 1, tier]
	if not next.setup(id, old.export_data()["clubs"], 3):
		return _fail("Could not create next season.")
	return _save_transaction("", "", 0, false, next.export_data(), history)


func save_league(season: Season, award_new_fixtures := false) -> bool:
	if club == null or season == null:
		return _fail("League is unavailable.")
	var incoming := season.export_data()
	if not incoming["clubs"].has(club.club_id):
		return _fail("Invalid league snapshot.")
	# The current profile already passed the codec. Compare its immutable prefix
	# directly, accepting JSON's float representation after relaunch.
	var previous: Dictionary = _data["extensions"].get("league", {})
	if not previous.is_empty() and not _league_extends(incoming, previous):
		# A fresh JSON load represents all numbers as floats. Normalize only
		# when direct comparison cannot establish that the prefix is unchanged.
		var normalized := Season.new()
		if not normalized.restore(previous) or not _league_extends(incoming, normalized.export_data()):
			return _fail("Cannot replace an active season or overwrite a completed league game.")
	var awards := _league_match_packets(incoming, previous.get("results", {})) if award_new_fixtures else {}
	return _save_transaction("", "", 0, false, incoming, [], {}, 0, "", {}, 0, "", "", -1, "", "", 0, false, awards)


func _league_extends(incoming: Dictionary, previous: Dictionary) -> bool:
	for key in ["season_id", "clubs", "schedule"]:
		if previous[key] != incoming[key]:
			return false
	for id in previous["results"]:
		if not incoming["results"].has(id) or previous["results"][id] != incoming["results"][id]:
			return false
	return true


func _league_match_packets(incoming: Dictionary, previous: Dictionary) -> Dictionary:
	var packets := {}
	for fixture in incoming["schedule"]:
		var fixture_id: String = fixture["id"]
		if previous.has(fixture_id) or not incoming["results"].has(fixture_id):
			continue
		var side := "home" if fixture["home"] == club.club_id else "away"
		if fixture[side] != club.club_id:
			continue
		var other := "away" if side == "home" else "home"
		var result: Dictionary = incoming["results"][fixture_id]
		var recipients: Array[String] = []
		var records: Dictionary = result[side]["records"]
		for card_id in records:
			var stats: Dictionary = records[card_id]["stats"]
			if stats.get("plate_appearances", 0) > 0 or stats.get("batters_faced", 0) > 0:
				recipients.append(card_id)
		var scored: int = result[side + "_score"]
		var allowed: int = result[other + "_score"]
		packets[result["match_id"]] = {"participants": recipients, "result": {
			"match_id": result["match_id"], "opponent": incoming["clubs"][fixture[other]],
			"runs_for": scored, "runs_against": allowed,
			"result": "DRAW" if scored == allowed else ("WIN" if scored > allowed else "LOSS")}}
	return packets



func facilities_snapshot() -> Dictionary:
	var data: Dictionary = _data.get("extensions", {}).get("facilities", Facilities.defaults())
	return data.duplicate(true)

## PB-UI-009: saved training sessions of one card, oldest first (empty for saves made before the log).
func training_log(card_id: String) -> Array:
	var sessions: Array = _data.get("extensions", {}).get("training", {}).get("log", [])
	return sessions.filter(func(entry: Dictionary) -> bool: return entry["card"] == card_id)


func facility_training_xp(card_id: String) -> int:
	var card := club.find_card(card_id)
	if card == null:
		return growth.training_xp
	var player := _catalog.find_player(card.player_id)
	return Facilities.adjusted(growth.training_xp, facilities_snapshot(), "pitching" if player.get("role") == "pitcher" else "batting")

func facility_recruit_cost(count: int) -> int:
	return Facilities.adjusted(economy.recruit_cost(count), facilities_snapshot(), "scout")

func facility_upgrade_cost(grade: String, target: int) -> int:
	return Facilities.adjusted(Equipment.upgrade_cost(grade, target), facilities_snapshot(), "workshop")

func upgrade_facility(key: String, expected_level: int) -> bool:
	if club == null or not Facilities.NAMES.has(key):
		return _fail("Invalid facility.")
	var data := facilities_snapshot()
	var level := int(data[key])
	if level != expected_level or level >= Facilities.MAX_LEVEL:
		return _fail("Facility level changed or maximum reached.")
	var cost := Facilities.cost(level)
	if gold() < cost:
		return _fail("Not enough GOLD.")
	data[key] = level + 1
	return _save_transaction("", "", 0, false, {}, [], {}, 0, "", data, cost, key)

func _save_transaction(training_id: String, new_tactic: String = "", training_cost: int = 0,
		claim: bool = false, league: Dictionary = {}, history: Array = [], equipment: Dictionary = {}, upgrade_gold: int = 0, upgrade_id: String = "", facilities: Dictionary = {}, facility_gold: int = 0, facility_id: String = "", mission_id: String = "", mission_period: int = -1, tutorial_action: String = "", tutorial_key: String = "", dev_gold: int = 0, dev_signatures: bool = false, league_matches: Dictionary = {}) -> bool:
	if club == null:
		return false
	if economy == null:
		return _fail("Invalid economy settings.")
	if not _pending.is_empty() and not _stage_matches():
		return false
	var candidate := _data.duplicate(true)
	var extensions: Dictionary = candidate["extensions"]
	if not equipment.is_empty():
		if not Equipment.assignments_valid(equipment, club, _catalog):
			return _fail("Invalid equipment inventory.")
		extensions["equipment"] = equipment.duplicate(true)
	if not history.is_empty():
		extensions["league_history"] = history.duplicate(true)
		extensions.erase("league_reward")
		extensions.erase("league_progress")
	if not league.is_empty():
		extensions["league"] = league.duplicate(true)
	if extensions.get("currency", {}).is_empty():
		economy.seed_extensions(extensions, _now())
	if not _offline_pending.is_empty():
		extensions["offline"] = _offline_pending.duplicate()
	var wallet: Dictionary = extensions["currency"]
	if dev_gold != 0 or dev_signatures:
		if not dev_allowed():
			return _fail("Debug tools unavailable.")
		if dev_gold != 0 and not Economy.post(wallet, dev_gold, "debug", Crypto.new().generate_random_bytes(16).hex_encode()):
			return _fail("Debug gold limit reached.")
	var mission_state := Missions.current(extensions.get("missions", {}), _now())
	var tutorial := Tutorial.current(extensions.get("tutorial", {}))
	if not facilities.is_empty():
		if not Facilities.valid(facilities) or not Economy.post(wallet, -facility_gold, "facility_upgrade", facility_id):
			return _fail("Facility upgrade payment failed.")
		extensions["facilities"] = facilities.duplicate(true)
		for key in facilities:
			if int(facilities[key]) == 20:
				Missions.advance(mission_state, "max_facility")
	if upgrade_gold > 0:
		if int(wallet["gold"]) < upgrade_gold or not Economy.post(wallet, -upgrade_gold, "equipment_upgrade", upgrade_id):
			return _fail("Equipment upgrade payment failed.")
		Missions.advance(mission_state, "upgrade")
		Tutorial.advance(tutorial, "upgrade")
		var upgrade_receipt: Dictionary = equipment.get("upgrade_operations", {}).get(upgrade_id, {})
		if upgrade_receipt.get("success", false) and int(upgrade_receipt.get("target", 0)) == 15:
			Missions.advance(mission_state, "max_item")
	if not league.is_empty() and league["schedule"].size() == league["results"].size() and not extensions.has("league_reward"):
		var completed_season := Season.new()
		if not completed_season.restore(league):
			return _fail("Invalid season reward source.")
		var receipt := SeasonReward.receipt(completed_season, club.club_id)
		if not receipt.is_empty():
			if not Economy.post(wallet, int(receipt["gold"]), "season", receipt["season_id"]):
				return _fail("Season GOLD could not be saved.")
			extensions["league_reward"] = receipt
			EquipmentDrop.season_drop(extensions, receipt)
			if int(receipt["rank"]) == 1:
				Missions.advance(mission_state, "title")
	var claimed := 0
	if not new_tactic.is_empty():
		var extension: Dictionary = candidate["extensions"].get("tactics", {})
		extension["offense"] = new_tactic
		candidate["extensions"]["tactics"] = extension
	candidate["club"] = Codec.encode_club(club)
	candidate["last_access_at"] = maxi(int(candidate["last_access_at"]), _last_access_pending)
	candidate["saved_at"] = maxi(_now(), maxi(int(candidate["last_access_at"]), int(candidate["saved_at"])))
	var stats: Dictionary = candidate["matches"]
	var cards: Dictionary = {}
	for row in candidate["club"]["cards"]:
		cards[row["card_instance_id"]] = row
	var awards: Dictionary = {}
	var training: Dictionary = {}
	# League results and their payouts share the primary save replacement.
	var match_packets := _pending.duplicate()
	match_packets.merge(league_matches)
	var league_progress: Dictionary = extensions.get("league_progress", {"match_gold": 0, "xp": 0, "level_ups": 0})
	for id in match_packets:
		if stats["applied_ids"].has(id):
			continue
		var packet: Dictionary = match_packets[id]
		var result: Dictionary = packet["result"]
		var match_rewards: Array = []
		for card_id in packet["participants"]:
			if not cards.has(card_id) or growth == null:
				return _fail("Could not resolve the match experience recipients.")
			match_rewards.append(_grant_card(cards[card_id], growth.match_xp))
		var gold_award := Facilities.adjusted(economy.match_gold(result["result"]), facilities_snapshot(), "stadium")
		if not Economy.post(wallet, gold_award, "match", id):
			return _fail("Match GOLD could not be saved.")
		awards[id] = {"players": match_rewards, "gold": gold_award}
		if league_matches.has(id):
			league_progress["match_gold"] += gold_award
			for award in match_rewards:
				league_progress["xp"] += award["xp"]
				league_progress["level_ups"] += award["level"] - award["old_level"]
			extensions["league_progress"] = league_progress
		EquipmentDrop.match_drop(extensions, id, result["result"])
		stats["applied_ids"][id] = true
		stats["completed"] += 1
		Missions.advance(mission_state, "match")
		Tutorial.advance(tutorial, "match")
		stats[Codec.RESULT_KEYS[result["result"]]] += 1
		stats["runs_for"] += result["runs_for"]
		stats["runs_against"] += result["runs_against"]
		stats["recent"].push_front(result.duplicate(true))
		if stats["recent"].size() > Codec.HISTORY_LIMIT:
			stats["recent"].pop_back()
	if not training_id.is_empty():
		if not cards.has(training_id):
			return _fail("Training requires an owned card.")
		if cards[training_id]["level"] >= growth.max_level:
			return _fail("This card is already at maximum level.")
		if int(wallet["gold"]) < training_cost:
			return _fail("Not enough GOLD for training.")
		training = _grant_card(cards[training_id], facility_training_xp(training_id))
		# PB-UI-009: saved per-session record for the growth result graph (display only, newest last).
		var record: Dictionary = extensions.get("training", {})
		var sessions: Array = record.get("log", [])
		sessions.append({"card": training_id, "level_before": training["old_level"], "level": training["level"],
			"experience": training["experience"], "xp": training["xp"], "at": _now()})
		while sessions.size() > Codec.TRAINING_LOG_LIMIT:
			sessions.pop_front()
		record["log"] = sessions
		extensions["training"] = record
		Missions.advance(mission_state, "train")
		Tutorial.advance(tutorial, "train")
		if training_cost > 0 and not Economy.post(wallet, -training_cost, "training", training_id):
			return _fail("Training GOLD could not be saved.")
	var recruited: Array = []
	if has_pending_recruitment():
		if not _stage_recruitment_journal():
			return false
		if not _apply_recruitment(candidate, recruited):
			return _fail("Recruitment could not be validated. No cards were added.")
		if not recruited.is_empty():
			Missions.advance(mission_state, "recruit", recruited.size())
			Tutorial.advance(tutorial, "recruit")
			var cost := int(_recruit_pending.get("cost", 0))
			if int(wallet["gold"]) < cost:
				return _fail("Not enough GOLD for this pack.")
			if cost > 0 and not Economy.post(wallet, -cost, "recruit", _recruit_pending["operation_id"]):
				return _fail("Recruitment GOLD could not be saved.")
	if dev_signatures:
		var owned: Dictionary = {}
		for row in candidate["club"]["cards"]:
			owned[row["player_id"]] = true
		for player_id in _catalog.signature_ids():
			if owned.has(player_id):
				continue
			var card_id := "debug-" + Crypto.new().generate_random_bytes(16).hex_encode()
			candidate["club"]["cards"].append({"player_id": player_id, "card_instance_id": card_id, "level": 1, "experience": 0})
			candidate["club"]["reserve_ids"].append(card_id)
			recruited.append({"player_id": player_id, "card_instance_id": card_id, "duplicate": false})
	if claim:
		var idle: Dictionary = extensions["offline"]
		claimed = Facilities.adjusted(economy.reward(idle), facilities_snapshot(), "office")
		if claimed <= 0:
			return _fail("No offline GOLD is ready.")
		idle["pending"] = mini(economy.max_elapsed, int(idle["pending"])) - economy.eligible_seconds(idle)
		idle["claims"] += 1
		if not Economy.post(wallet, claimed, "offline", str(idle["claims"])):
			return _fail("Offline GOLD could not be saved.")
		Missions.advance(mission_state, "idle")
		Tutorial.advance(tutorial, "idle")
	if not mission_id.is_empty():
		if not Missions.ready(mission_state, mission_id):
			return _fail("Mission is not ready or already claimed.")
		var spec: Array = Missions.TASKS[mission_id]
		var period := int(mission_state.get("day" if spec[0] == "daily" else "week", 0)) if spec[0] != "life" else 0
		if period != mission_period:
			return _fail("Mission period changed.")
		if int(spec[3]) > 0 and not Economy.post(wallet, int(spec[3]), "mission", mission_id + ":" + str(period)):
			return _fail("Mission GOLD could not be saved.")
		if int(spec[4]) > 0:
			var inv: Dictionary = extensions.get("equipment", Equipment.starter())
			inv["materials"] = int(inv.get("materials", 0)) + int(spec[4])
			if not Equipment.valid(inv):
				return _fail("Mission materials limit reached.")
			extensions["equipment"] = inv
		mission_state["claimed"][mission_id] = true
	if tutorial_action == "team" or tutorial_action == "equip":
		Tutorial.advance(tutorial, tutorial_action)
	elif tutorial_action == "skip":
		tutorial["skipped"] = true
	elif tutorial_action == "resume":
		tutorial["skipped"] = false
	elif tutorial_action == "claim":
		if not Tutorial.ready(tutorial, tutorial_key):
			return _fail("Tutorial reward unavailable.")
		if not Economy.post(wallet, Tutorial.GOLD[Tutorial.STEPS.find(tutorial_key)], "tutorial", tutorial_key):
			return _fail("Tutorial reward payment failed.")
		tutorial["claimed"][tutorial_key] = true
	extensions["tutorial"] = tutorial
	extensions["missions"] = mission_state
	if not _persist(candidate, false):
		return false
	_data = candidate
	_sync_equipment_growth()
	_offline_pending.clear()
	if claim:
		last_claim_gold = claimed
	for id in cards:
		var live := club.find_card(id)
		live.level = int(cards[id]["level"])
		live.experience = int(cards[id]["experience"])
	for item in recruited:
		var player := _catalog.find_player(item["player_id"])
		club.register_card(Card.new(item["card_instance_id"], item["player_id"]), player)
	if has_pending_recruitment():
		last_recruitment = recruited.duplicate(true)
		_recruit_pending.clear()
		_remove_journal()
	if not awards.is_empty():
		_committed_awards = awards
	if not training.is_empty():
		last_training = training
	if not _pending.is_empty():
		_pending.clear()
		_remove_match_journal()
	_dirty = false
	_last_access_pending = 0
	status = "Save successful."
	return true


func _grant_card(row: Dictionary, amount: int) -> Dictionary:
	var award := growth.grant(int(row["level"]), int(row["experience"]), amount)
	row["level"] = award["level"]
	row["experience"] = award["experience"]
	award["card_instance_id"] = row["card_instance_id"]
	award["name"] = _catalog.find_player(row["player_id"])["name"]
	return award


func record_result(result: Dictionary, participants: PackedStringArray = []) -> bool:
	if club == null or _match_journal_invalid or not Codec.valid_result(result):
		return _fail("Invalid completed match.")
	var id: String = result["match_id"]
	if _data["matches"]["applied_ids"].has(id):
		return true
	if participants.size() > 10 or (not participants.is_empty() and growth == null):
		return _fail("Invalid match experience recipients or growth settings.")
	var seen: Dictionary = {}
	for card_id in participants:
		if seen.has(card_id) or club.find_card(card_id) == null:
			return _fail("Invalid match experience recipient.")
		seen[card_id] = true
	var packet := {"result": result.duplicate(true), "participants": Array(participants)}
	if _pending.has(id) and _pending[id] != packet:
		return _fail("Conflicting result for the same match.")
	_pending[id] = packet
	return save_now()


func reset_profile() -> bool:
	var starter := Loader.load_club(_catalog)
	var user_id := Crypto.new().generate_random_bytes(16).hex_encode()
	if starter == null or user_id.is_empty():
		return _fail("Could not create a new profile.")
	starter.club_id = user_id + "-club"
	var now := _now()
	var data := {"schema_version": Codec.VERSION, "user_id": user_id, "created_at": now,
		"last_access_at": now, "saved_at": now, "club": Codec.encode_club(starter),
		"matches": {"completed": 0, "wins": 0, "losses": 0, "draws": 0, "runs_for": 0,
			"runs_against": 0, "recent": [], "applied_ids": {}},
		"extensions": {"currency": {}, "training": {}, "recruitment": {"free": FreeRecruit.initial_state(true)},
			"tactics": {}, "offline": {}}}
	if economy == null:
		return _fail("Invalid economy settings.")
	economy.seed_extensions(data["extensions"], now)
	if not _persist(data, true):
		return false
	club = starter
	_data = data
	_sync_equipment_growth()
	_offline_pending.clear()
	_foreground = false
	_pending.clear()
	_match_journal_invalid = false
	_remove_match_journal()
	_committed_awards.clear()
	last_recruitment.clear()
	_recruit_pending.clear()
	_recruit_journal_invalid = false
	_remove_journal()
	last_training = {}
	_dirty = false
	_last_access_pending = 0
	status = "New save created."
	if _backup_refresh_failed:
		status = "New save created. Backup refresh failed. Use SAVE NOW to retry."
	return true


func _persist(data: Dictionary, reset: bool) -> bool:
	_backup_refresh_failed = false
	if not Codec.valid_profile(data) or Codec.decode_club(data["club"], _catalog) == null:
		return _fail("Save validation failed. Existing files were preserved.")
	var primary_path := _path(false)
	var backup_path := _path(true)
	var primary := _read(primary_path)
	var backup := _read(backup_path)
	if primary["state"] == "future" or backup["state"] == "future":
		return _fail("A newer save version exists. Files were preserved.")
	var directory := ProjectSettings.globalize_path(_directory)
	if not DirAccess.dir_exists_absolute(directory) and DirAccess.make_dir_recursive_absolute(directory) != OK:
		return _fail("Could not create the save folder.")

	var temporary := primary_path + ".tmp"
	if not _write_verified(temporary, data):
		return _fail("Could not write and verify the temporary save.")
	if reset:
		var backup_temporary := backup_path + ".tmp"
		if not _write_verified(backup_temporary, data):
			return _fail("Could not stage the reset backup. Existing files were preserved.")
		if _rename(temporary, primary_path) != OK:
			return _fail("Could not install the reset. Existing files were preserved.")
		_backup_refresh_failed = _rename(backup_temporary, backup_path) != OK
		return true

	if primary["state"] != "valid" and backup["state"] != "valid":
		if not _replace(backup_path, data):
			return _fail("Could not write the backup. Main save was preserved.")
	elif primary["state"] == "valid" and not _replace(backup_path, primary["data"]):
		return _fail("Could not refresh the backup. Main save was preserved.")
	if _rename(temporary, primary_path) != OK:
		return _fail("Could not replace the main save. Last valid data was preserved.")
	return true


func _replace(path: String, data: Dictionary) -> bool:
	var temporary := path + ".tmp"
	return _write_verified(temporary, data) and _rename(temporary, path) == OK


func _write_verified(path: String, data: Dictionary) -> bool:
	var encoded := JSON.stringify(data)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var written := file.store_string(encoded)
	file.flush()
	var write_error := file.get_error()
	file.close()
	return written and write_error == OK and FileAccess.get_file_as_string(path) == encoded \
		and _read(path)["state"] == "valid"


func _rename(from: String, to: String) -> Error:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))


func _read(path: String) -> Dictionary:
	if not _exists(path):
		return {"state": "missing"}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"state": "invalid"}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK or parser.data is not Dictionary:
		return {"state": "invalid"}
	var data: Dictionary = parser.data
	var version: Variant = data.get("schema_version")
	if (version is int or version is float) and version > Codec.VERSION and version == floor(version):
		return {"state": "future"}
	if not Codec.valid_profile(data):
		return {"state": "invalid"}
	var loaded_club := Codec.decode_club(data.get("club"), _catalog)
	if data["extensions"].has("equipment") and not Equipment.assignments_valid(data["extensions"]["equipment"], loaded_club, _catalog):
		return {"state": "invalid"}
	return {"state": "invalid"} if loaded_club == null else {
		"state": "valid", "data": data, "club": loaded_club,
	}


func _adopt(entry: Dictionary) -> void:
	club = entry["club"]
	_data = entry["data"]
	_sync_equipment_growth()
	_dirty = false
	_last_access_pending = 0


func _path(backup: bool) -> String:
	return _directory.path_join("profile.backup.json" if backup else "profile.json")


func _exists(path: String) -> bool:
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path))


func _now() -> int:
	return int(_clock.call()) if _clock.is_valid() else int(Time.get_unix_time_from_system())


func _fail(message: String) -> bool:
	status = message
	return false


func has_pending_recruitment() -> bool:
	return not _recruit_pending.is_empty()


func recruitment_slots() -> int:
	if club == null or economy == null:
		return 0
	return maxi(0, economy.recruitment_card_limit - club.card_ids().size())


func _free_recruitment_state() -> Dictionary:
	return _data["extensions"].get("recruitment", {}).get("free", FreeRecruit.initial_state())


func _load_free_recruitment() -> void:
	if _free_config_loaded:
		return
	_free_config_loaded = true
	_free_recruitment.configure(JSON.parse_string(FileAccess.get_file_as_string(FreeRecruit.CONFIG)),
		JSON.parse_string(FileAccess.get_file_as_string(FreeRecruit.Pack.CONFIG)), _catalog)


func free_recruitment_odds() -> Dictionary:
	_load_free_recruitment()
	return _free_recruitment.pack.grade_probabilities() if not _free_recruitment.offers.is_empty() else {}


func free_recruitment_offer(kind: String) -> Dictionary:
	return _free_offer(kind, _now())


func _free_offer(kind: String, now: int) -> Dictionary:
	if club == null or economy == null:
		return {}
	_load_free_recruitment()
	var config: Dictionary = _free_recruitment.offers.get(kind, {})
	if config.is_empty() or config["claims"] == 0:
		return {}
	var state := _free_recruitment_state()
	if kind == "starter" and not state["starter_eligible"]:
		return {}
	var status_code := "available"
	if now < _data["created_at"] or now < state["last_claim_at"]:
		status_code = "clock"
	elif FreeRecruit.used(state, kind, FreeRecruit.utc_day(now)) >= config["claims"]:
		status_code = "claimed"
	elif _recruit_journal_invalid or has_pending_recruitment():
		status_code = "pending"
	elif recruitment_slots() < config["cards"]:
		status_code = "full"
	return {"cards": int(config["cards"]), "status": status_code}


func claim_free_recruitment(kind: String) -> bool:
	var now := _now()
	if _free_offer(kind, now).get("status") != "available":
		return _fail("지금은 무료 영입을 수령할 수 없습니다.")
	var id := FreeRecruit.operation_id(_free_recruitment_state(), kind, now)
	if _data["extensions"].get("recruitment", {}).get("operations", {}).has(id):
		return _fail("이미 저장된 무료 영입입니다.")
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var players := _free_recruitment.pack.draw(int(_free_recruitment.offers[kind]["cards"]), rng)
	var packet := {"user_id": _data["user_id"], "operation_id": id, "players": Array(players), "cost": 0,
		"free_kind": kind, "claimed_at": now}
	if not _valid_recruitment(packet):
		return _fail("무료 영입 추첨을 준비하지 못했습니다.")
	_recruit_pending = packet
	return save_now()


func last_recruitment_is_free() -> bool:
	return not last_recruitment.is_empty() and str(last_recruitment[0]["card_instance_id"]).begins_with("recruit-" + FreeRecruit.PREFIX)


func recruit(operation_id: String, player_ids: PackedStringArray, development: bool = false) -> bool:
	if club == null or economy == null or _recruit_journal_invalid or (development and not OS.has_feature("editor")):
		return _fail("Recruitment is unavailable until the save issue is resolved.")
	if operation_id.begins_with(FreeRecruit.PREFIX):
		return _fail("Invalid GOLD recruitment ID.")
	var applied: Dictionary = _data["extensions"].get("recruitment", {}).get("operations", {})
	if applied.has(operation_id):
		last_recruitment = applied[operation_id].duplicate(true)
		status = "Recruitment was already saved."
		return true
	var cost := 0 if development else facility_recruit_cost(player_ids.size())
	if gold() < cost:
		return _fail("Not enough GOLD for this pack.")
	var packet := {"user_id": _data["user_id"], "operation_id": operation_id, "players": Array(player_ids),
		"cost": cost}
	if not _valid_recruitment(packet):
		return _fail("Invalid recruitment request.")
	if has_pending_recruitment() and _recruit_pending != packet:
		return _fail("Retry the pending pack before opening another.")
	if not has_pending_recruitment() and player_ids.size() > recruitment_slots():
		return _fail("선수 보관함에 빈자리가 부족합니다.")
	_recruit_pending = packet
	return save_now()


func _apply_recruitment(data: Dictionary, recruited: Array) -> bool:
	var extension: Dictionary = data["extensions"].get("recruitment", {})
	var operations: Dictionary = extension.get("operations", {})
	var id: String = _recruit_pending["operation_id"]
	if operations.has(id):
		return true
	if _recruit_pending.has("free_kind"):
		var state := _free_recruitment_state().duplicate()
		if not FreeRecruit.apply_claim(state, _recruit_pending, int(data["created_at"])):
			return false
		extension["free"] = state
	var seen: Dictionary = {}
	for card in data["club"]["cards"]:
		seen[card["player_id"]] = true
	for index in _recruit_pending["players"].size():
		var player_id: String = _recruit_pending["players"][index]
		var card_id := "recruit-%s-%d" % [id, index]
		if club.find_card(card_id) != null:
			return false
		recruited.append({"player_id": player_id, "card_instance_id": card_id, "duplicate": seen.has(player_id)})
		data["club"]["cards"].append({"player_id": player_id, "card_instance_id": card_id,
			"level": 1, "experience": 0})
		data["club"]["reserve_ids"].append(card_id)
		seen[player_id] = true
	operations[id] = recruited.duplicate(true)
	extension["operations"] = operations
	data["extensions"]["recruitment"] = extension
	return true


func _valid_recruitment(packet: Variant) -> bool:
	if packet is not Dictionary or packet.get("user_id") != _data.get("user_id") \
			or packet.get("operation_id") is not String or packet["operation_id"].strip_edges().is_empty() \
			or packet["operation_id"] != packet["operation_id"].strip_edges() \
			or packet["operation_id"].length() > 128 or packet.get("players") is not Array \
			or packet["players"].size() not in [1, 5, 10] \
			or not Economy.whole(packet.get("cost", 0), 0, Economy.MAX_GOLD):
		return false
	if packet["operation_id"].begins_with(FreeRecruit.PREFIX):
		if packet.get("free_kind") not in FreeRecruit.KINDS or packet.get("cost") != 0 \
				or not Economy.whole(packet.get("claimed_at"), 0, FreeRecruit.MAX_TIMESTAMP):
			return false
	elif packet.has("free_kind") or packet.has("claimed_at"):
		return false
	for id in packet["players"]:
		if id is not String or _catalog.find_player(id).is_empty():
			return false
	return true


func _stage_recruitment_journal() -> bool:
	var path := _journal_path()
	if _exists(path):
		var stored: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if _valid_recruitment(stored):
			# JSON reads whole numbers as floats. Compare the validated journal to
			# the in-memory request with the same numeric type.
			stored["cost"] = int(stored.get("cost", 0))
			var pending := _recruit_pending.duplicate()
			pending["cost"] = int(pending.get("cost", 0))
			if stored.has("claimed_at") and pending.has("claimed_at"):
				stored["claimed_at"] = int(stored["claimed_at"])
				pending["claimed_at"] = int(pending["claimed_at"])
			if stored == pending:
				return true
		return _fail("Recruitment journal conflict. Existing files were preserved.")
	return _write_journal(path, _recruit_pending) or _fail("Could not save the recruitment journal.")


func _write_journal(path: String, packet: Dictionary) -> bool:
	var temporary := path + ".tmp"
	var encoded := JSON.stringify(packet)
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	var written := file.store_string(encoded)
	file.flush()
	var error := file.get_error()
	file.close()
	return written and error == OK and FileAccess.get_file_as_string(temporary) == encoded \
		and _rename(temporary, path) == OK


func _resume_recruitment() -> void:
	_recruit_journal_invalid = false
	if not _exists(_journal_path()):
		return
	var packet: Variant = JSON.parse_string(FileAccess.get_file_as_string(_journal_path()))
	if not _valid_recruitment(packet):
		_recruit_journal_invalid = true
		status = "Recruitment journal is invalid. Existing profile was preserved."
		return
	_recruit_journal_invalid = false
	var operations: Dictionary = _data["extensions"].get("recruitment", {}).get("operations", {})
	if operations.has(packet["operation_id"]):
		last_recruitment = operations[packet["operation_id"]].duplicate(true)
		_remove_journal()
		return
	_recruit_pending = packet
	save_now()


func _journal_path() -> String:
	return _directory.path_join("recruitment.pending.json")


func _remove_journal() -> void:
	if _exists(_journal_path()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_journal_path()))


func gold() -> int:
	return int(_data.get("extensions", {}).get("currency", {}).get("gold", 0))


func match_gold_award(id: String) -> int:
	return int(_committed_awards.get(id, {}).get("gold", 0))


func offline_status() -> Dictionary:
	var state: Dictionary = _data.get("extensions", {}).get("offline", {})
	var value := state.duplicate()
	value["gold"] = Facilities.adjusted(economy.reward(state), facilities_snapshot(), "office") if economy != null else 0
	value["eligible"] = economy.eligible_seconds(state) if economy != null else 0
	return value


func claim_offline() -> bool:
	last_claim_gold = 0
	return _save_transaction("", "", 0, true)


func resume_offline() -> bool:
	if club == null or economy == null:
		return false
	if _foreground:
		return true
	_foreground = true
	_last_access_pending = maxi(_last_access_pending, _now())
	var previous_status := status
	var saved := _observe_offline(false, true)
	if saved and previous_status.begins_with("Recovered"):
		status = previous_status
	return saved


func pause_offline() -> bool:
	if not _foreground:
		return true
	_foreground = false
	return _observe_offline(true, false)


func checkpoint_foreground() -> bool:
	return _observe_offline(false, false) if _foreground else true


func _observe_offline(background: bool, accrue: bool) -> bool:
	var previous: Dictionary = _offline_pending if not _offline_pending.is_empty() \
		else _data.get("extensions", {}).get("offline", {})
	if previous.is_empty():
		return _fail("Offline data is unavailable until migration is saved.")
	_offline_pending = economy.observe(previous, _now(), background, accrue)
	_dirty = true
	return save_now()


func _migrate_economy() -> void:
	if economy != null and _data["extensions"].get("currency", {}).is_empty():
		if save_now():
			status = "Economy initialized for this profile."



func _match_journal_path() -> String:
	return _directory.path_join("matches.pending.json")


func _stage_matches() -> bool:
	if _match_journal_invalid:
		return _fail("The match journal needs recovery.")
	var packet := {"user_id": _data["user_id"], "matches": _pending}
	return _write_journal(_match_journal_path(), packet) or _fail("Could not save the match journal.")


func _resume_matches() -> void:
	_match_journal_invalid = false
	var path := _match_journal_path()
	if not _exists(path):
		return
	var packet: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not _valid_match_journal(packet):
		_match_journal_invalid = true
		status = "Match journal is invalid. Existing profile was preserved."
		return
	_pending = packet["matches"]
	if not _pending.is_empty():
		save_now()


func _valid_match_journal(packet: Variant) -> bool:
	if packet is not Dictionary or packet.get("user_id") != _data["user_id"] \
			or packet.get("matches") is not Dictionary or packet["matches"].is_empty():
		return false
	for id in packet["matches"]:
		var entry: Variant = packet["matches"][id]
		if entry is not Dictionary or not Codec.valid_result(entry.get("result")) \
				or entry["result"]["match_id"] != id:
			return false
		var participants: Variant = entry.get("participants")
		if participants is not Array or participants.size() > 10:
			return false
		var seen := {}
		for card_id in participants:
			if card_id is not String or seen.has(card_id) or club.find_card(card_id) == null:
				return false
			seen[card_id] = true
	return true


func _remove_match_journal() -> void:
	if _exists(_match_journal_path()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_match_journal_path()))

## Mutations use the same atomic transaction as other profile changes.
func equip_item(item_id: String, card_id: String) -> bool:
	if club == null or club.find_card(card_id) == null:
		return _fail("Unknown equipment owner.")
	var inventory := equipment_snapshot()
	if not Equipment.valid(inventory):
		return _fail("Initialize equipment first.")
	var selected: Dictionary = {}
	for item in inventory["items"]:
		if item["id"] == item_id:
			selected = item
			break
	if selected.is_empty():
		return _fail("Unknown equipment.")
	var equipped: Dictionary = inventory.get("equipped", {})
	if equipped.has(item_id) and equipped[item_id] != card_id:
		return _fail("Unequip this item from its current owner first.")
	for item in inventory["items"]:
		if item["slot"] == selected["slot"] and equipped.get(item["id"]) == card_id:
			equipped.erase(item["id"])
	equipped[item_id] = card_id
	inventory["equipped"] = equipped
	if not Equipment.assignments_valid(inventory, club, _catalog):
		return _fail("Incompatible equipment.")
	return _save_transaction("", "", 0, false, {}, [], inventory, 0, "", {}, 0, "", "", -1, "equip")

func unequip_item(item_id: String) -> bool:
	var inventory := equipment_snapshot()
	if club == null or not Equipment.valid(inventory):
		return _fail("Equipment unavailable.")
	var equipped: Dictionary = inventory.get("equipped", {})
	if not equipped.has(item_id):
		return _fail("Item is not equipped.")
	equipped.erase(item_id)
	inventory["equipped"] = equipped
	return _save_transaction("", "", 0, false, {}, [], inventory)

func _sync_equipment_growth() -> void:
	if growth != null:
		growth.set_equipment(equipment_snapshot(), club.club_id if club != null else "")

func missions_snapshot() -> Dictionary:
	return Missions.current(_data.get("extensions", {}).get("missions", {}), _now())

func claim_mission(id: String, period: int) -> bool:
	if not Missions.TASKS.has(id):
		return _fail("Unknown mission.")
	return _save_transaction("", "", 0, false, {}, [], {}, 0, "", {}, 0, "", id, period)

func tutorial_snapshot() -> Dictionary:
	return Tutorial.current(_data.get("extensions", {}).get("tutorial", {}))

func tutorial_command(action: String, key: String = "") -> bool:
	if action not in ["team", "skip", "resume", "claim"]:
		return false
	return _save_transaction("", "", 0, false, {}, [], {}, 0, "", {}, 0, "", "", -1, action, key)


func dev_allowed() -> bool:
	return OS.is_debug_build() and (_directory == "user://profile-dev" or _directory.begins_with("user://profile-dev/test-"))

func dev_grant_gold() -> bool:
	if not dev_allowed() or has_pending_recruitment() or not _pending.is_empty():
		return _fail("Debug unavailable or pending transaction.")
	return _save_transaction("", "", 0, false, {}, [], {}, 0, "", {}, 0, "", "", -1, "", "", 1000000)

func dev_grant_signatures() -> bool:
	if not dev_allowed() or has_pending_recruitment() or not _pending.is_empty() or _catalog.signature_ids().size() != 6:
		return _fail("Debug unavailable or pending transaction.")
	return _save_transaction("", "", 0, false, {}, [], {}, 0, "", {}, 0, "", "", -1, "", "", 0, true)
