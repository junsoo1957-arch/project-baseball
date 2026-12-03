extends RefCounted
## Provisional MVP reward table. Receipt belongs to the current season.
const Season = preload("res://scripts/domain/league_season.gd")
const GOLD := [1500, 1200, 900, 700, 500, 300]

static func receipt(season: Season, club_id: String) -> Dictionary:
	if season == null or not season.is_complete():
		return {}
	var rows := season.standings()
	if rows.size() != GOLD.size():
		return {}
	for row in rows:
		if row["club_id"] == club_id:
			var rank: int = row["rank"]
			return {"season_id": season.export_data()["season_id"], "club_id": club_id, "rank": rank, "gold": GOLD[rank - 1]}
	return {}
