extends RefCounted
## Builds an isolated game roster from the career athlete and the existing test clubs.

const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Loader = preload("res://scripts/infrastructure/test_club_loader.gd")
const Pro = preload("res://scripts/domain/career_pro.gd")
const Season = preload("res://scripts/domain/career_season.gd")
const Card = preload("res://scripts/domain/player_card.gd")
const ReviewConfig = "res://data/config/career_review.json"
const POSITIONS := {"C": "포수", "1B": "1루수", "2B": "2루수", "3B": "3루수", "SS": "유격수",
	"LF": "좌익수", "CF": "중견수", "RF": "우익수", "SP": "선발투수"}
const TALENTS := {"balanced": "균형형", "contact": "교타자형", "power": "거포형",
	"velocity": "파이어볼러", "control": "제구형"}
const BACKGROUNDS := {"unknown": "무명 선수", "prospect": "유망주", "comeback": "재도전"}
const GOALS := {"team": "팀의 승리에 기여하기", "grow": "나만의 강점 만들기", "pro": "프로 무대에 도전하기"}
const APPEARANCES := {"navy": "네이비 유니폼", "burgundy": "버건디 유니폼"}
const SKILLS := {"contact": "컨택", "power": "파워", "discipline": "선구안",
	"velocity": "구속", "control": "제구", "stamina": "체력"}


static func skill_keys(position: String) -> Array:
	return ["velocity", "control", "stamina"] if position == "SP" else ["contact", "power", "discipline"]


static func talents(position: String) -> Array:
	return ["balanced", "velocity", "control"] if position == "SP" else ["balanced", "contact", "power"]


static func colors(appearance: String) -> Dictionary:
	if appearance == "burgundy":
		return {"main": Color("#852e4a"), "accent": Color("#ffd8ab")}
	return {"main": Color("#203e78"), "accent": Color("#ffcf73")}


static func review_config() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ReviewConfig))


static func fixture(profile: Dictionary) -> Dictionary:
	var league: Dictionary = profile.get("season", {})
	if not league.is_empty() and league["retry"].is_empty() and Pro.kind(profile["pro"]) == "first_team":
		return league_fixture(profile, Season.upcoming(league, league["contract"]["club"]), true)
	var athlete: Dictionary = profile["athlete"]
	var schema: Variant = JSON.parse_string(FileAccess.get_file_as_string(Catalog.TEST_SCHEMA))
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(Catalog.TEST_PLAYERS))
	var pro: Dictionary = profile.get("pro", {})
	var career_player := {"player_id": athlete["id"], "name": athlete["name"], "position": athlete["position"],
		"role": "pitcher" if athlete["position"] == "SP" else "batter", "grade": "C", "skills": pro.get("skills", profile["skills"])}
	var catalog := Catalog.new()
	if data is not Dictionary or data.get("players") is not Array:
		return {}
	data["players"].append(career_player)
	if not catalog.load_data(data, schema):
		return {}
	var home := Loader.load_club(catalog)
	var away := Loader.load_club(catalog)
	if home == null or away == null:
		return {}
	home.club_id = "career-preview-home"
	home.club_name = "아마추어 홈팀"
	away.club_id = "career-preview-away"
	away.club_name = "아마추어 원정팀"
	if profile.get("stage") == "tryout_ready":
		var draft: Dictionary = profile["draft"]
		var trial: Dictionary = draft["attempts"][str(int(draft["attempt"]))]
		away.club_id = trial["club_id"]
		away.club_name = draft["rules"]["clubs"][away.club_id]["name"]
	if not pro.is_empty():
		var agreement: Dictionary = profile["draft"]["contract"]
		var signed_id: String = agreement["club_id"]
		var opponent_id := Pro.opponent(signed_id, int(pro["cycle"]))
		home.club_id = signed_id
		home.club_name = agreement["club_name"]
		away.club_id = opponent_id
		away.club_name = Pro.LEAGUE_CLUBS[opponent_id]
		if not _pro_lineup(home, catalog) or not _pro_lineup(away, catalog):
			return {}
	var card := Card.new(athlete["id"] + "-fixture", athlete["id"])
	if not home.register_card(card, career_player) or not home.assign_starter(athlete["position"], card.card_instance_id).is_empty():
		return {}
	return {"catalog": catalog, "home": home, "away": away, "card_id": card.card_instance_id}


static func contender(profile: Dictionary) -> Dictionary:
	var catalog := Catalog.new()
	if not catalog.load_files(Catalog.TEST_PLAYERS, Catalog.TEST_SCHEMA):
		return {}
	var club_id: String = profile["draft"]["contract"]["club_id"]
	var position: String = profile["athlete"]["position"]
	var player := _pro_starter(catalog, club_id, position)
	if player.is_empty():
		return {}
	return {"id": player["player_id"], "name": player["name"], "level": Pro.skill_mean(player["skills"])}


static func _pro_starter(catalog: Catalog, club_id: String, position: String) -> Dictionary:
	var pool := catalog.player_ids()
	pool.sort()
	var candidates := []
	for id in pool:
		var player := catalog.find_player(id)
		if not id.begins_with("career-") and player["position"] == position:
			candidates.append(player)
	return candidates[posmod(hash(club_id + ":" + position), candidates.size())] if not candidates.is_empty() else {}


static func _pro_lineup(club: Object, catalog: Catalog) -> bool:
	var positions: PackedStringArray = club.batting_order()
	positions.append(club.pitcher_position)
	for position in positions:
		var player := _pro_starter(catalog, club.club_id, position)
		if player.is_empty():
			return false
		var card := Card.new(club.club_id + ":" + player["player_id"], player["player_id"])
		if not club.register_card(card, player) or not club.assign_starter(position, card.card_instance_id).is_empty():
			return false
	return true


static func league_fixture(profile: Dictionary, schedule: Dictionary, enter_player: bool) -> Dictionary:
	if schedule.is_empty():
		return {}
	var league: Dictionary = profile["season"]
	var athlete: Dictionary = profile["athlete"]
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(Catalog.TEST_PLAYERS))
	var schema: Variant = JSON.parse_string(FileAccess.get_file_as_string(Catalog.TEST_SCHEMA))
	if source is not Dictionary or source.get("players") is not Array:
		return {}
	var originals := Catalog.new()
	if not originals.load_data(source, schema):
		return {}
	var clubs := Pro.LEAGUE_CLUBS.keys()
	clubs.sort()
	# Assign distinct roster-template players to the five clubs at each position.
	var pools := {}
	for id in originals.player_ids():
		var position: String = originals.find_player(id)["position"]
		if not pools.has(position):
			pools[position] = []
		pools[position].append(id)
	for position in pools:
		pools[position].sort()
	var replacements := {}
	for rival in league["rules"]["rivals"].values():
		var slot: Array = pools[rival["position"]]
		var template := originals.find_player(slot[clubs.find(rival["club"])])
		template = template.merged({"name": rival["name"], "player_id": rival["id"]}, true)
		source["players"].append(template)
		replacements[rival["club"] + ":" + rival["position"]] = rival["id"]
	var career_player := {"player_id": athlete["id"], "name": athlete["name"], "position": athlete["position"],
		"role": "pitcher" if athlete["position"] == "SP" else "batter", "grade": "C", "skills": profile["pro"]["skills"]}
	source["players"].append(career_player)
	var catalog := Catalog.new()
	if not catalog.load_data(source, schema):
		return {}

	var card_id: String = athlete["id"] + "-fixture"
	var result := {"catalog": catalog, "card_id": card_id}
	var signed: String = league["contract"]["club"]
	for side in ["home", "away"]:
		var id: String = schedule[side]
		var club := Loader.load_club(catalog)
		if club == null:
			return {}
		club.club_id = id
		club.club_name = Pro.LEAGUE_CLUBS[id]
		var positions := club.batting_order()
		positions.append(club.pitcher_position)
		for position in positions:
			var picks: Array = pools[position]
			var player_id: String = replacements.get(id + ":" + position, picks[clubs.find(id)])
			var slot_id := "pro-slot:%s:%s" % [position, player_id]
			if enter_player and id == signed and position == athlete["position"]:
				player_id = athlete["id"]
				slot_id = card_id
			if not club.register_card(Card.new(slot_id, player_id), catalog.find_player(player_id)) \
					or not club.assign_starter(position, slot_id).is_empty():
				return {}
		result[side] = club
	result["career_away"] = schedule["away"] == signed
	return result


static func league_slot_contender(profile: Dictionary) -> Dictionary:
	var league: Dictionary = profile["season"]
	var club: String = league["contract"]["club"]
	var fixture_data := {"home": club, "away": Pro.opponent(club, 0)}
	var pool := league_fixture(profile, fixture_data, false)
	if pool.is_empty():
		return {}
	var card = pool["home"].find_card(pool["home"].starter_id(profile["athlete"]["position"]))
	var player: Dictionary = pool["catalog"].find_player(card.player_id)
	return {"id": player["player_id"], "name": player["name"], "level": Pro.skill_mean(player["skills"]),
		"skills": player["skills"].duplicate()}
