extends RefCounted
## Versioned JSON contract; model reconstruction reuses Club's lineup checks.

const FreeRecruit = preload("res://scripts/services/free_recruitment.gd")
const Economy = preload("res://scripts/domain/gold_economy.gd")
const Tactics = preload("res://scripts/domain/offense_tactics.gd")
const Club = preload("res://scripts/domain/club.gd")
const Card = preload("res://scripts/domain/player_card.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Season = preload("res://scripts/domain/league_season.gd")
const SeasonReward = preload("res://scripts/domain/season_reward.gd")
const Tutorial = preload("res://scripts/domain/tutorial.gd")
const Missions = preload("res://scripts/domain/missions.gd")
const Facilities = preload("res://scripts/domain/club_facilities.gd")
const Equipment = preload("res://scripts/domain/equipment_inventory.gd")
const VERSION := 1
const HISTORY_LIMIT := 20
const TRAINING_LOG_LIMIT := 120
const RESULT_KEYS := {"WIN": "wins", "LOSS": "losses", "DRAW": "draws"}
const COUNTERS := ["completed", "wins", "losses", "draws", "runs_for", "runs_against"]


static func encode_club(club: Club) -> Dictionary:
	var cards: Array = []
	for id in club.card_ids():
		var card := club.find_card(id)
		cards.append({"card_instance_id": id, "player_id": card.player_id,
			"level": card.level, "experience": card.experience})
	var lineup: Dictionary = {}
	for position in club.batting_order() + PackedStringArray([club.pitcher_position]):
		lineup[position] = club.starter_id(position)
	return {"club_id": club.club_id, "name": club.club_name, "cards": cards,
		"batting_order": Array(club.batting_order()), "lineup": lineup,
		"pitcher_position": club.pitcher_position, "reserve_ids": Array(club.reserve_ids())}


static func decode_club(data: Variant, catalog: Catalog) -> Club:
	if data is not Dictionary or not _text(data.get("club_id")) or not _text(data.get("name")) \
			or not _text(data.get("pitcher_position")) or data.get("batting_order") is not Array \
			or data["batting_order"].size() != 9 or data.get("lineup") is not Dictionary \
			or data["lineup"].size() != 10 or data.get("cards") is not Array \
			or data.get("reserve_ids") is not Array:
		return null
	var order := PackedStringArray()
	for position in data["batting_order"]:
		if not _text(position) or position in order or position == data["pitcher_position"]:
			return null
		order.append(position)
	var club := Club.new(data["club_id"], data["name"], order, data["pitcher_position"])
	var roles: Dictionary = {}
	for item in data["cards"]:
		if item is not Dictionary or not _text(item.get("card_instance_id")) \
				or not _text(item.get("player_id")) or not whole(item.get("level"), 1) \
				or not whole(item.get("experience")):
			return null
		var player := catalog.find_player(item["player_id"])
		var card := Card.new(item["card_instance_id"], item["player_id"])
		card.level = int(item["level"])
		card.experience = int(item["experience"])
		if not club.register_card(card, player):
			return null
		roles[card.card_instance_id] = player["role"]
	for position in order + PackedStringArray([club.pitcher_position]):
		var id: Variant = data["lineup"].get(position)
		var role := "pitcher" if position == club.pitcher_position else "batter"
		if not _text(id) or roles.get(id) != role or not club.assign_starter(position, id).is_empty():
			return null
	var reserves := Array(club.reserve_ids())
	var saved: Array = data["reserve_ids"].duplicate()
	for id in saved:
		if not _text(id):
			return null
	reserves.sort()
	saved.sort()
	return club if reserves == saved else null


## PB-UI-009: extensions.training holds an optional capped session log; saves without it stay valid.
static func valid_training(value: Variant) -> bool:
	if value is not Dictionary:
		return false
	if not value.has("log"):
		return true
	var sessions: Variant = value["log"]
	if sessions is not Array or sessions.size() > TRAINING_LOG_LIMIT:
		return false
	for entry in sessions:
		if entry is not Dictionary or entry.size() != 6 or not _text(entry.get("card")) \
				or not whole(entry.get("level_before"), 1) or not whole(entry.get("level"), 1) \
				or int(entry["level"]) < int(entry["level_before"]) or not whole(entry.get("experience")) \
				or not whole(entry.get("xp")) or int(entry["xp"]) > int(entry["experience"]) or not whole(entry.get("at")):
			return false
	return true


static func valid_profile(data: Variant) -> bool:
	if data is not Dictionary or not whole(data.get("schema_version"), 1) \
			or data["schema_version"] != VERSION or not _text(data.get("user_id")) \
			or data.get("extensions") is not Dictionary or not _valid_recruitment(data):
		return false
	if data["extensions"].has("league") and not valid_league(data["extensions"]["league"], data.get("club")):
		return false
	if data["extensions"].has("league_reward"):
		var receipt: Variant = data["extensions"]["league_reward"]
		var season := Season.new()
		var league: Variant = data["extensions"].get("league")
		if receipt is not Dictionary or league is not Dictionary or not season.restore(league):
			return false
		var expected := SeasonReward.receipt(season, data["club"]["club_id"])
		if expected.is_empty() or receipt.size() != expected.size():
			return false
		for key in ["season_id", "club_id"]:
			if receipt.get(key) != expected[key]:
				return false
		for key in ["rank", "gold"]:
			if not whole(receipt.get(key), 1) or int(receipt[key]) != expected[key]:
				return false
	if data["extensions"].has("league_history"):
		var history: Variant = data["extensions"]["league_history"]
		var active: Variant = data["extensions"].get("league")
		if history is not Array or active is not Dictionary:
			return false
		var ids := {}
		var expected_tier := 0
		for row in history:
			if row is not Dictionary or not _text(row.get("season_id")) or row.get("club_id") != data["club"]["club_id"]:
				return false
			if ids.has(row["season_id"]) or row["season_id"] == active.get("season_id") or not whole(row.get("rank"), 1) or row["rank"] > 6:
				return false
			if SeasonReward.tier(row["season_id"]) != expected_tier or not whole(row.get("gold"), 1) or int(row["gold"]) != SeasonReward.amount(int(row["rank"]), expected_tier):
				return false
			if row.has("stats"):
				var summary: Variant = row["stats"]
				if not _valid_league_progress(summary):
					return false
				for key in ["wins", "losses", "draws"]:
					if not whole(summary.get(key)):
						return false
				var chance: Variant = summary.get("win_pct")
				var decisions: int = int(summary["wins"]) + int(summary["losses"])
				var expected_pct := float(summary["wins"]) / decisions if decisions > 0 else 0.0
				if (chance is not float and chance is not int) or not is_equal_approx(float(chance), expected_pct):
					return false
			ids[row["season_id"]] = true
			expected_tier = SeasonReward.next_tier(expected_tier, int(row["rank"]))
		if SeasonReward.tier(active["season_id"]) != expected_tier:
			return false
	if data["extensions"].has("league_progress") and (not data["extensions"].has("league") or not _valid_league_progress(data["extensions"]["league_progress"])):
		return false
	if data["extensions"].has("equipment") and not Equipment.valid(data["extensions"]["equipment"]):
		return false
	if data["extensions"].has("facilities") and not Facilities.valid(data["extensions"]["facilities"]):
		return false
	if data["extensions"].has("tutorial") and not Tutorial.valid(data["extensions"]["tutorial"]):
		return false
	if data["extensions"].has("missions") and not Missions.valid(data["extensions"]["missions"]):
		return false
	if not Economy.valid_extensions(data["extensions"]):
		return false
	if not valid_training(data["extensions"].get("training", {})):
		return false
	var tactics: Variant = data["extensions"].get("tactics", {})
	if tactics is not Dictionary or tactics.get("offense", Tactics.DEFAULT) not in Tactics.PROFILES:
		return false
	for key in ["created_at", "saved_at", "last_access_at"]:
		if not whole(data.get(key), 1):
			return false
	if data["created_at"] > data["last_access_at"] or data["last_access_at"] > data["saved_at"]:
		return false
	var stats: Variant = data.get("matches")
	if stats is not Dictionary or stats.get("applied_ids") is not Dictionary \
			or stats.get("recent") is not Array:
		return false
	for key in COUNTERS:
		if not whole(stats.get(key)):
			return false
	if stats["completed"] != stats["wins"] + stats["losses"] + stats["draws"] \
			or stats["completed"] != stats["applied_ids"].size() \
			or stats["recent"].size() != mini(HISTORY_LIMIT, int(stats["completed"])):
		return false
	for id in stats["applied_ids"]:
		if not _text(id) or stats["applied_ids"][id] is not bool or not stats["applied_ids"][id]:
			return false
	var seen: Dictionary = {}
	var runs_for := 0
	var runs_against := 0
	var recent_counts := {"wins": 0, "losses": 0, "draws": 0}
	for result in stats["recent"]:
		if not valid_result(result) or not stats["applied_ids"].has(result["match_id"]) \
				or seen.has(result["match_id"]):
			return false
		seen[result["match_id"]] = true
		runs_for += int(result["runs_for"])
		runs_against += int(result["runs_against"])
		recent_counts[RESULT_KEYS[result["result"]]] += 1
	if stats["completed"] <= HISTORY_LIMIT:
		return runs_for == stats["runs_for"] and runs_against == stats["runs_against"] \
			and recent_counts["wins"] == stats["wins"] and recent_counts["losses"] == stats["losses"] \
			and recent_counts["draws"] == stats["draws"]
	return runs_for <= stats["runs_for"] and runs_against <= stats["runs_against"] \
		and recent_counts["wins"] <= stats["wins"] and recent_counts["losses"] <= stats["losses"] \
		and recent_counts["draws"] <= stats["draws"]


## Optional extension: old version-1 profiles remain readable.
static func _valid_league_progress(progress: Variant) -> bool:
	if progress is not Dictionary:
		return false
	for key in ["match_gold", "xp", "level_ups"]:
		if not whole(progress.get(key)):
			return false
	return true


static func valid_league(snapshot: Variant, club_data: Variant) -> bool:
	if snapshot is not Dictionary or club_data is not Dictionary or not _text(club_data.get("club_id")):
		return false
	var season := Season.new()
	if not season.restore(snapshot):
		return false
	return season.export_data()["clubs"].has(club_data["club_id"])


static func _valid_recruitment(data: Dictionary) -> bool:
	var extension: Variant = data["extensions"].get("recruitment", {})
	if extension is not Dictionary:
		return false
	if extension.has("free"):
		var created: Variant = data.get("created_at")
		if not whole(created) or not FreeRecruit.valid_state(extension["free"], int(created)):
			return false
	var operations: Variant = extension.get("operations", {})
	if operations is not Dictionary:
		return false
	if operations.is_empty():
		return true
	var club: Variant = data.get("club")
	if club is not Dictionary or club.get("cards") is not Array:
		return false
	var cards: Dictionary = {}
	for row in club["cards"]:
		if row is not Dictionary:
			return false
		cards[row.get("card_instance_id")] = row.get("player_id")
	for operation_id in operations:
		var results: Variant = operations[operation_id]
		if not _text(operation_id) or results is not Array or results.size() not in [1, 5, 10]:
			return false
		for index in results.size():
			var item: Variant = results[index]
			var id := "recruit-%s-%d" % [operation_id, index]
			if item is not Dictionary or item.get("card_instance_id") != id \
					or not _text(item.get("player_id")) or cards.get(id) != item["player_id"] \
					or item.get("duplicate") is not bool:
				return false
	return true


static func valid_result(result: Variant) -> bool:
	if result is not Dictionary or not _text(result.get("match_id")) \
			or not _text(result.get("opponent")) or not whole(result.get("runs_for")) \
			or not whole(result.get("runs_against")):
		return false
	var ours: int = result["runs_for"]
	var theirs: int = result["runs_against"]
	return result.get("result") == ("DRAW" if ours == theirs else ("WIN" if ours > theirs else "LOSS"))


static func whole(value: Variant, minimum: int = 0) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and value >= minimum and value <= 9007199254740991 and value == floor(value)


static func _text(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty() and value == value.strip_edges()
