extends Node
## Turns committed plate appearance events into presentation cues and keeps the play screen's pace.
## It only reads finished results. It never touches the engine, its random numbers, records or saves:
## the play screen asks hold_seconds() how long to wait before its next normal engine tick.

signal cue_started(cue: Dictionary)
signal cue_finished(cue: Dictionary)

const CardView := preload("res://scripts/ui/player_card_view.gd")
const Presentation := preload("res://scripts/ui/presentation.gd")
const CONFIG := "res://data/ui/match_presentation.json"
const KINDS := ["routine", "hit", "extra_base", "scoring", "key_strikeout", "home_run", "walk_off"]
const OUTCOMES := ["strikeout", "walk", "out", "single", "double", "triple", "home_run"]
## Matches the engine's Match.Half.BOTTOM without loading the domain script.
const BOTTOM := 1

var settings: Dictionary = {}
## Club kits from TeamPalette.match_kits(), used for cut-ins.
var kits: Dictionary = {}
## Returns true while the hold may count down (the play screen's timer runs, or the final play is shown).
var running: Callable = func() -> bool: return true
var _remaining := 0.0
var _presented := ""
var _cue: Dictionary = {}
var _elapsed := 0.0


func _ready() -> void:
	if settings.is_empty():
		settings = load_settings()
	set_process(true)


static func load_settings() -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	return data if valid_settings(data) else {}


static func valid_settings(data: Variant) -> bool:
	if data is not Dictionary or data.get("schema_version") != 1:
		return false
	var hold: Variant = data.get("hold")
	if hold is not Dictionary:
		return false
	for kind in KINDS:
		if not _pair(hold.get(kind)):
			return false
	if not _pair(data.get("inning_change")) or data.get("cut_in") is not Array or data.get("banners") is not Dictionary:
		return false
	for outcome in OUTCOMES:
		if data["banners"].get(outcome) is not Dictionary:
			return false
	for key in ["motion_share", "max_routine_motion", "skip_after", "effects_off_scale", "cut_in_min_runs"]:
		var value: Variant = data.get(key)
		if (value is not float and value is not int) or value < 0.0 or value > 10.0:
			return false
	return true


static func _pair(value: Variant) -> bool:
	if value is not Array or value.size() != 2:
		return false
	for item in value:
		if (item is not float and item is not int) or item < 0.0 or item > 10.0:
			return false
	return true


## A pure description of how to show one plate appearance. Same inputs give the same cue.
## context: tick (engine seconds), speed, effects, consecutive, final,
## score_before / score_after ([away, home]).
static func plan(event: Dictionary, context: Dictionary, config: Dictionary) -> Dictionary:
	var outcome: String = event.get("outcome", "")
	var tick: float = context.get("tick", 0.7)
	var speed: int = context.get("speed", 1)
	var runs: int = event.get("runs", 0)
	var before: Array = context.get("score_before", [0, 0])
	var after: Array = context.get("score_after", [0, 0])
	var bottom: bool = event.get("half", 0) == BOTTOM
	var lead_change := runs > 0 and signi(int(before[1]) - int(before[0])) != signi(int(after[1]) - int(after[0]))
	var walk_off := bool(context.get("final", false)) and bottom and runs > 0 and int(after[1]) > int(after[0])
	var bases: Array = event.get("bases_before", ["", "", ""])
	var scoring_position := not str(bases[1]).is_empty() or not str(bases[2]).is_empty()
	var kind := "routine"
	match outcome:
		"home_run":
			kind = "home_run"
		"double", "triple":
			kind = "scoring" if runs > 0 else "extra_base"
		"single", "walk", "out":
			kind = "scoring" if runs > 0 else ("hit" if outcome == "single" else "routine")
		"strikeout":
			kind = "key_strikeout" if scoring_position else "routine"
	if walk_off:
		kind = "walk_off"
	var cue := {"kind": kind, "outcome": outcome, "runs": runs, "lead_change": lead_change,
		"walk_off": walk_off, "half_ended": event.get("half_ended", false), "inning": event.get("inning", 1),
		"half": event.get("half", 0), "batter_id": event.get("batter_id", ""), "cut_in": false,
		"banner": config.get("banners", {}).get(outcome, {"size": 0, "color": "#ffffff"}),
		"hold": tick, "motion": 0.0}
	if config.is_empty() or speed >= 4 or speed < 1:
		return cue
	var slot := 0 if speed == 1 else 1
	var hold: float = float(config["hold"][kind][slot])
	var effects: bool = context.get("effects", true)
	if not effects:
		hold = maxf(float(config["hold"]["routine"][slot]), hold * float(config["effects_off_scale"]))
	if cue["half_ended"] and not walk_off:
		hold += float(config["inning_change"][slot])
	cue["hold"] = maxf(tick, hold)
	var cut_kinds: Array = config["cut_in"]
	cue["cut_in"] = effects and kind in cut_kinds and (kind != "scoring" or lead_change
		or runs >= int(config["cut_in_min_runs"]))
	if effects and context.get("consecutive", true):
		var share: float = config["motion_share"]
		cue["motion"] = minf(cue["hold"] * share, float(config["max_routine_motion"])) if kind == "routine" \
			else (cue["hold"] - (float(config["inning_change"][slot]) if cue["half_ended"] else 0.0)) * share
	return cue


## Reads the newest committed plate appearance from the match and returns its cue, or {} when nothing new
## should be shown: the same appearance again, a jump of several appearances (fast finish, direct batting
## returning) or a screen that is not live. Only read-only match methods are used.
func observe(game: Object, live: bool) -> Dictionary:
	var state: Dictionary = game.state()
	var appearance: int = game.plate_appearances
	var key := "%s:%d" % [state.get("match_id", ""), appearance]
	if key == _presented:
		return {}
	var consecutive := _presented == "%s:%d" % [state.get("match_id", ""), appearance - 1]
	_presented = key
	var event: Dictionary = {}
	for item in game.recent_events():
		if item.has("outcome"):
			event = item
			break
	if not live or not consecutive or event.is_empty() or event.get("source") == "direct":
		clear()
		return {}
	var after := [int(game.score(0)), int(game.score(1))]
	var before := after.duplicate()
	before[1 if event.get("half", 0) == BOTTOM else 0] -= int(event.get("runs", 0))
	var options: Dictionary = Presentation.current().options
	var cue := plan(event, {"tick": game.tick_seconds(), "speed": game.speed, "effects": options["effects"],
		"consecutive": true, "final": not game.is_active(), "score_before": before, "score_after": after}, settings)
	present(cue)
	return cue


## Display facts for the cut-in: name, card portrait, kit and this batter's home runs in this match.
func describe(game: Object, catalog: Object, cue: Dictionary) -> Dictionary:
	var side := 1 if cue.get("half", 0) == BOTTOM else 0
	var team: Dictionary = game.team_state(side)
	var id: String = cue.get("batter_id", "")
	var card: Dictionary = team.get("participants", {}).get(id, {})
	var player: Dictionary = catalog.find_player(card.get("player_id", "")) if not card.is_empty() else {}
	var record: Dictionary = team.get("records", {}).get(id, {})
	var slot := 0 if game.speed == 1 else 1
	var inning_change: Array = settings.get("inning_change", [0.0, 0.0])
	# PB-CHAR-ASSET-002: player_id (the original player, not the card instance) picks the direct batter's character.
	return {"name": game.player_name(id), "player_id": card.get("player_id", ""),
		"portrait": CardView.portrait(player) if not player.is_empty() else null,
		"kit": kits.get("home" if side == 1 else "away", {}), "home_runs": int(record.get("home_runs", 0)),
		"inning_change": float(inning_change[slot]), "inning": cue.get("inning", 1), "bottom": side == 1}


## Facts for the live batting screen: the batter's cut-in details plus both kits (batting and fielding).
func direct_info(game: Object, catalog: Object) -> Dictionary:
	var state: Dictionary = game.state()
	var info := describe(game, catalog, {"half": state.get("half", 0), "batter_id": state.get("batter_id", ""),
		"inning": state.get("inning", 1)})
	info["defense"] = kits.get("away" if state.get("half", 0) == BOTTOM else "home", {}).duplicate()
	# PB-CHAR-002: the fielding club's catcher, so the close-up catcher wears that player's skin.
	var fielding: Dictionary = roster(game).get("away" if state.get("half", 0) == BOTTOM else "home", {})
	info["defense"]["catcher_player_id"] = fielding.get("players", {}).get(fielding.get("positions", {}).get("C", ""), "")
	# PB-INTEGRATION-007: and its pitcher, so the 2.5D pitcher takes that player's look and signature motion.
	info["defense"]["pitcher_player_id"] = fielding.get("players", {}).get(fielding.get("positions", {}).get("P", ""), "")
	return info


## PB-CHAR-002: who plays for each side, for figures that wear their players' own skins.
## {"away"|"home": {"players": {card_instance_id: player_id}, "positions": {"P"|"C"|"1B"...: card_instance_id}}}.
func roster(game: Object) -> Dictionary:
	var result := {}
	for side in [0, 1]:
		var team: Dictionary = game.team_state(side)
		var players := {}
		var positions := {}
		var participants: Dictionary = team.get("participants", {})
		for card_id in participants:
			players[card_id] = participants[card_id].get("player_id", "")
			var position: String = "P" if card_id == team.get("pitcher_id", "") else participants[card_id].get("position", "")
			if not position.is_empty():
				positions[position] = card_id
		result["home" if side == BOTTOM else "away"] = {"players": players, "positions": positions}
	return result


func reset() -> void:
	_presented = ""
	clear()


func present(cue: Dictionary) -> void:
	_cue = cue
	_elapsed = 0.0
	_remaining = float(cue.get("hold", 0.0))
	cue_started.emit(cue)


func current() -> Dictionary:
	return _cue


func hold_seconds() -> float:
	return maxf(0.0, _remaining)


## Replay time still to run for the current cue; the score bar and ticker reveal the result after it.
func motion_left() -> float:
	return maxf(0.0, float(_cue.get("motion", 0.0)) - _elapsed) if is_playing() else 0.0


func is_playing() -> bool:
	return _remaining > 0.0


func can_skip() -> bool:
	return is_playing() and _elapsed >= float(settings.get("skip_after", 0.25))


func skip() -> bool:
	if not can_skip():
		return false
	_remaining = 0.0
	cue_finished.emit(_cue)
	return true


func clear() -> void:
	_remaining = 0.0
	_cue = {}


func _process(delta: float) -> void:
	if _remaining > 0.0 and running.call():
		_remaining -= delta
		_elapsed += delta
		if _remaining <= 0.0:
			_remaining = 0.0
			cue_finished.emit(_cue)
