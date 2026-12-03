extends RefCounted

const PlayerCard = preload("res://scripts/domain/player_card.gd")

var club_id: String
var club_name: String
var pitcher_position: String
var _batting_order: PackedStringArray
var _cards: Dictionary = {}
var _positions: Dictionary = {}
var _lineup: Dictionary = {}


func _init(id: String, display_name: String, order: PackedStringArray, pitcher: String) -> void:
	club_id = id
	club_name = display_name
	_batting_order = order.duplicate()
	pitcher_position = pitcher


func register_card(card: PlayerCard, player: Dictionary) -> bool:
	if card == null or card.card_instance_id.is_empty() or card.player_id.is_empty():
		return false
	if _cards.has(card.card_instance_id) or player.get("player_id") != card.player_id:
		return false
	var position: Variant = player.get("position")
	if position is not String or position.is_empty():
		return false
	_cards[card.card_instance_id] = card
	_positions[card.card_instance_id] = position
	return true


func card_ids() -> PackedStringArray:
	return PackedStringArray(_cards.keys())


func reserve_ids() -> PackedStringArray:
	var reserves := PackedStringArray()
	for id in _cards:
		if id not in _lineup.values():
			reserves.append(id)
	return reserves


func find_card(id: String) -> PlayerCard:
	return _cards.get(id)


func batting_order() -> PackedStringArray:
	return _batting_order.duplicate()


func starter_id(position: String) -> String:
	return _lineup.get(position, "")


func assign_starter(position: String, card_id: String) -> String:
	if position not in _batting_order and position != pitcher_position:
		return "Unknown lineup position."
	var card := find_card(card_id)
	if card == null:
		return "This card is not owned."
	for occupied in _lineup:
		if occupied == position:
			continue
		var starter := find_card(_lineup[occupied])
		if starter.card_instance_id == card_id:
			return "This card is already in the lineup."
		if starter.player_id == card.player_id:
			return "This player is already in the lineup."
	if _positions[card_id] != position:
		return "Choose a card for %s." % position
	_lineup[position] = card_id
	return ""


# Each card has exactly one eligible position. Preserve the current starter on ties.
func auto_lineup(score: Callable) -> int:
	var proposed: Dictionary = _lineup.duplicate()
	var positions := batting_order()
	positions.append(pitcher_position)
	var used: Dictionary = {}
	var changed := 0
	for position in positions:
		var best := starter_id(position)
		if best.is_empty() or find_card(best) == null:
			return -1
		var best_score := float(score.call(best))
		for id in _cards:
			if _positions[id] != position:
				continue
			var candidate_score := float(score.call(id))
			if candidate_score > best_score:
				best = id
				best_score = candidate_score
		var player_id := find_card(best).player_id
		if used.has(player_id):
			return -1
		used[player_id] = true
		proposed[position] = best
		if best != starter_id(position):
			changed += 1
	_lineup = proposed
	return changed


func move_batter(from_index: int, to_index: int) -> bool:
	if from_index < 0 or from_index >= _batting_order.size() \
			or to_index < 0 or to_index >= _batting_order.size():
		return false
	var position := _batting_order[from_index]
	_batting_order.remove_at(from_index)
	_batting_order.insert(to_index, position)
	return true
