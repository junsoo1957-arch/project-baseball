extends RefCounted
## Uniform colours for the match presentation. Display only: nothing here is saved or read by the engine.
## The user's club wears its gold kit, league clubs wear their league colours and any other club gets the
## same hue its emblem derives from its id (LeagueArt.Emblem).
## When both kits are too alike the away club switches to a pearl road kit.

const LeagueArt := preload("res://scripts/ui/league_art.gd")

const SKIN := Color("#f0b583")
const PEARL := Color("#eef2f8")
const INK := Color("#101a2c")
## Below this RGB distance two jerseys read as the same team on a phone screen.
const CLASH := 0.32


static func home_kit(club_id: String, is_user: bool) -> Dictionary:
	if is_user:
		return kit(LeagueArt.USER_COLORS[1], LeagueArt.USER_COLORS[0])
	if LeagueArt.CLUBS.has(club_id):
		var colors: Array = LeagueArt.CLUBS[club_id]
		return kit(colors[1], colors[0])
	var hue := float(absi(club_id.hash()) % 360) / 360.0
	return kit(Color.from_hsv(hue, 0.75, 0.55), Color.from_hsv(hue, 0.45, 1.0))


static func kit(main: Color, accent: Color) -> Dictionary:
	return {"main": main, "accent": accent, "pants": PEARL, "dark": main.darkened(.45), "light": main.lightened(.35)}


## Kits for both clubs. The home club keeps its own colours.
static func match_kits(home_id: String, home_is_user: bool, away_id: String, away_is_user: bool) -> Dictionary:
	var home := home_kit(home_id, home_is_user)
	var away := home_kit(away_id, away_is_user)
	if distance(home["main"], away["main"]) < CLASH:
		away = {"main": PEARL, "accent": away["main"], "pants": Color("#c9d3e3"),
			"dark": away["main"].darkened(.2), "light": Color.WHITE, "road": true}
	return {"home": home, "away": away}


static func distance(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


static func monogram(name: String) -> String:
	var letters := ""
	for word in name.split(" ", false):
		var first := word.left(1)
		if first.to_upper() != first.to_lower():
			letters += first.to_upper()
		if letters.length() == 2:
			break
	return letters if not letters.is_empty() else name.left(1)
