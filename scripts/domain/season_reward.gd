extends RefCounted
## Provisional MVP reward table. Receipt belongs to the current season.
const Season = preload("res://scripts/domain/league_season.gd")
const GOLD := [1500, 1200, 900, 700, 500, 300]

const TIERS := ["ROOKIE", "MINOR", "MAJOR", "CHAMPION"]

static func tier(season_id: String) -> int:
	var suffix := season_id.get_slice(":tier-", 1)
	return clampi(int(suffix), 0, 3) if suffix.is_valid_int() else 0

static func next_tier(current: int, rank: int) -> int:
	return clampi(current + (1 if rank <= 2 else (-1 if rank >= 5 else 0)), 0, 3)

static func amount(rank: int, level: int) -> int:
	return roundi(float(GOLD[rank - 1]) * (1.0 + 0.25 * level))

static func receipt(season: Season, club_id: String) -> Dictionary:
	if season == null or not season.is_complete():
		return {}
	var rows := season.standings()
	if rows.size() != GOLD.size():
		return {}
	for row in rows:
		if row["club_id"] == club_id:
			var rank: int = row["rank"]
			return {"season_id": season.export_data()["season_id"], "club_id": club_id, "rank": rank, "gold": amount(rank, tier(season.export_data()["season_id"]))}
	return {}
