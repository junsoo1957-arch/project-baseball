extends RefCounted
## PB-018B: auto-only season runner. No profile writes or rewards.
const Season = preload("res://scripts/domain/league_season.gd")
const SeasonReward = preload("res://scripts/domain/season_reward.gd")
const Auto = preload("res://scripts/services/auto_match.gd")
const Match = preload("res://scripts/domain/match_state.gd")
const Club = preload("res://scripts/domain/club.gd")
const Card = preload("res://scripts/domain/player_card.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Growth = preload("res://scripts/domain/player_growth.gd")
const Tactics = preload("res://scripts/domain/offense_tactics.gd")
const NPC_NAMES := {"league-silver": "Silver Ridge Owls", "league-crimson": "Crimson Dragons", "league-iron": "Iron Bulls", "league-thunder": "Thunder Wolves", "league-frost": "Frost Bears"}
var last_error := ""
var last_slice_usec := 0
var _season: Season
var _clubs: Dictionary = {}
var _catalog: Catalog
var _growth: Growth
var _tactics: Tactics
var _rules: Dictionary
var _probabilities: Dictionary
var _schema: Dictionary
var _user_id := ""
var _user_tactic := Tactics.DEFAULT

func setup(season: Season, user: Club, catalog: Catalog, rules: Dictionary, probabilities: Dictionary, schema: Dictionary, growth: Growth = null, tactics: Tactics = null, user_tactic: String = Tactics.DEFAULT) -> bool:
	last_error = ""
	if season == null or user == null or catalog == null:
		return _fail("Missing season, club or catalog.")
	var data := season.export_data()
	var names: Dictionary = data["clubs"]
	if not names.has(user.club_id) or data["season_id"].is_empty() or user.batting_order().size() != 9:
		return _fail("Invalid season or user club.")
	if (tactics == null and user_tactic != Tactics.DEFAULT) or (tactics != null and not tactics.supports(user_tactic)):
		return _fail("Invalid user tactic.")
	var clubs := {user.club_id: user}
	var used := {}
	for id in user.card_ids():
		used[id] = true
	var ids: Array = names.keys()
	ids.sort()
	for id in ids:
		if id == user.club_id:
			continue
		var npc := _make_npc(id, names[id], data["season_id"], user, catalog, used, growth)
		if npc == null:
			return _fail("Could not construct NPC lineup: %s" % id)
		clubs[id] = npc
	_season = season
	_clubs = clubs
	_catalog = catalog
	_growth = growth
	_tactics = tactics
	_rules = rules.duplicate(true)
	_probabilities = probabilities.duplicate(true)
	_schema = schema.duplicate(true)
	_user_id = user.club_id
	_user_tactic = user_tactic
	return true

static func new_default_season(season_id: String, user: Club) -> Season:
	if user == null or NPC_NAMES.has(user.club_id):
		return null
	var names := NPC_NAMES.duplicate()
	names[user.club_id] = user.club_name
	var season := Season.new()
	return season if season.setup(season_id, names, 3) else null

func _make_npc(id: String, name: String, season_id: String, template: Club, catalog: Catalog, used: Dictionary, growth: Growth) -> Club:
	# NPC roster order must not depend on later edits to the user's batting order.
	var npc_order := template.batting_order()
	npc_order.sort()
	var npc := Club.new(id, name, npc_order, template.pitcher_position)
	var player_ids := catalog.player_ids()
	player_ids.sort()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(JSON.stringify([season_id, id]).hash())
	var positions := npc_order + PackedStringArray([template.pitcher_position])
	for pos in positions:
		var candidates := PackedStringArray()
		for player_id in player_ids:
			var player := catalog.find_player(player_id)
			if player.get("position") == pos and player.get("role") == ("pitcher" if pos == template.pitcher_position else "batter"):
				candidates.append(player_id)
		if candidates.is_empty():
			return null
		var selected := candidates[rng.randi_range(0, candidates.size() - 1)]
		var card_id := "league-npc:" + JSON.stringify([season_id, id, pos])
		if used.has(card_id):
			return null
		var card := Card.new(card_id, selected)
		if growth != null:
			card.level = mini(growth.max_level, 1 + 4 * SeasonReward.tier(season_id))
			card.experience = growth.threshold(card.level)
		if not npc.register_card(card, catalog.find_player(selected)) or not npc.assign_starter(pos, card_id).is_empty():
			return null
		used[card_id] = true
	return npc

func play_next() -> Dictionary:
	last_error = ""
	if _season == null:
		_fail("Runner not configured.")
		return {}
	var fixture := _season.next_fixture()
	if fixture.is_empty():
		return {}
	var game := _start_fixture(fixture)
	if game == null:
		return {}
	if not game.finish_match():
		_fail("Match failed: " + game.error_text)
		return {}
	return _record_fixture(fixture, game)


func play_next_cooperative(tree: SceneTree) -> Dictionary:
	last_error = ""
	last_slice_usec = 0
	var fixture := _season.next_fixture()
	if fixture.is_empty():
		return {}
	var game := _start_fixture(fixture)
	if game == null or not game.prepare_fast_finish():
		return {}
	var slice_started := Time.get_ticks_usec()
	while game.is_active():
		if not game.next_at_bat():
			break
		var elapsed := Time.get_ticks_usec() - slice_started
		if elapsed >= 2400:
			last_slice_usec = maxi(last_slice_usec, elapsed)
			await tree.process_frame
			slice_started = Time.get_ticks_usec()
	last_slice_usec = maxi(last_slice_usec, Time.get_ticks_usec() - slice_started)
	if game.phase != Auto.Phase.FINAL:
		_fail("Match failed: " + game.error_text)
		return {}
	return _record_fixture(fixture, game)


func _start_fixture(fixture: Dictionary) -> Auto:
	var home: Club = _clubs.get(fixture["home"])
	var away: Club = _clubs.get(fixture["away"])
	if home == null or away == null:
		_fail("Fixture club missing.")
		return null
	var game := Auto.new(_growth, _tactics, _user_tactic if home.club_id == _user_id else Tactics.DEFAULT, _user_tactic if away.club_id == _user_id else Tactics.DEFAULT)
	if not game.start_match(home, away, _catalog, _rules, _probabilities, _schema, int(fixture["id"].hash()), "auto"):
		_fail("Match failed: " + game.error_text)
		return null
	return game


func _record_fixture(fixture: Dictionary, game: Auto) -> Dictionary:
	if not _season.record_match(fixture["id"], game):
		_fail("Season rejected completed match.")
		return {}
	return {"fixture": fixture, "match_id": game.state()["match_id"], "home_score": game.score(Match.TeamSide.HOME), "away_score": game.score(Match.TeamSide.AWAY), "user_involved": _user_id in [fixture["home"], fixture["away"]]}

## Advances remaining fixtures on the current schedule day only.
## On failure, earlier successful fixtures remain committed in memory.
func play_day() -> Array:
	var completed: Array = []
	last_error = ""
	if _season == null:
		_fail("Runner not configured.")
		return completed
	var first := _season.next_fixture()
	if first.is_empty():
		return completed
	var day: int = first["day"]
	while true:
		var next := _season.next_fixture()
		if next.is_empty() or next["day"] != day:
			break
		var result := play_next()
		if result.is_empty():
			break
		completed.append(result)
	return completed

func _fail(message: String) -> bool:
	last_error = message
	return false
