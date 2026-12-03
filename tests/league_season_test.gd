extends SceneTree
const Season = preload("res://scripts/domain/league_season.gd")
var failures := 0
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)
func team(id: String, runs: int, allowed: int) -> Dictionary:
	return {"club_id": id, "pitcher_id": id + "p", "participants": {id + "b": {"player_id": "b"}, id + "p": {"player_id": "p"}}, "records": {id + "b": {"plate_appearances": 4, "at_bats": 4, "hits": runs, "home_runs": runs, "runs_batted_in": runs, "runs": runs, "walks": 0, "strikeouts": 0}, id + "p": {"batters_faced": 27 + allowed, "outs_recorded": 27, "hits_allowed": allowed, "home_runs_allowed": allowed, "runs_allowed": allowed, "strikeouts": 5}}}
func result(f: Dictionary, id: String, h: int, a: int) -> Dictionary:
	return {"match_id": id, "home_score": h, "away_score": a, "home": team(f["home"], h, a), "away": team(f["away"], a, h)}
func _initialize() -> void:
	var s := Season.new()
	check(s.setup("s1", {"a":"A", "b":"B", "c":"C", "d":"D"}), "setup")
	check(s.fixtures().size() == 12, "four team double round robin")
	var pairs := {}
	for f in s.fixtures():
		var k := str(f["home"]) + str(f["away"])
		pairs[k] = pairs.get(k, 0) + 1
	check(pairs.size() == 12 and not pairs.values().has(2), "balanced home away")
	var f := s.next_fixture()
	var r := result(f, "m1", 2, 1)
	check(s.record_result(f["id"], r), "first result")
	check(not s.record_result(f["id"], r), "duplicate fixture")
	var next := s.next_fixture()
	check(not s.record_result(next["id"], result(next, "m1", 1, 1)), "duplicate match")
	check(s.record_result(next["id"], result(next, "m2", 1, 1)), "draw")
	var rows := s.standings()
	check(rows[0]["wins"] == 1 and rows[0]["win_pct"] == 1.0, "standings")
	var copy := Season.new()
	var decoded: Variant = JSON.parse_string(JSON.stringify(s.export_data()))
	check(copy.restore(decoded), "JSON round trip")
	check(copy.standings() == rows, "restored standings")
	check(copy.player_records() == s.player_records(), "restored player stats")
	var odd := Season.new()
	check(odd.setup("odd", {"a":"A", "b":"B", "c":"C"}) and odd.fixtures().size() == 6, "odd team byes")
	while not s.is_complete():
		var fixture := s.next_fixture()
		if not s.record_result(fixture["id"], result(fixture, fixture["id"], 0, 0)):
			check(false, "finish season")
			break
	check(s.is_complete() and s.next_fixture().is_empty(), "season complete")
	print("League test failures: ", failures)
	quit(0 if failures == 0 else 1)
