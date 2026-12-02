extends MarginContainer

signal back_requested
signal wallet_changed

const Store = preload("res://scripts/infrastructure/profile_store.gd")
var _store: Store


func setup(store: Store) -> void:
	_store = store
	refresh()


func refresh() -> void:
	var idle := _store.offline_status()
	%Current.text = "Balance: %d GOLD" % _store.gold()
	%Example.text = "Last offline interval: %s\nUnclaimed time: %s\nReward time: %s\nMaximum stored time: %s\n\nReady to claim: %d GOLD" % [
		_duration(idle.get("last_elapsed", 0)), _duration(idle.get("pending", 0)),
		_duration(idle["eligible"]), _duration(_store.economy.max_elapsed), idle["gold"]]
	%Claim.disabled = idle["gold"] <= 0
	if idle.get("clock_reversed", false):
		%Status.text = "Device time moved backward. Previously earned rewards are preserved."


@warning_ignore("integer_division")
func _duration(seconds: int) -> String:
	return "%dh %02dm %02ds" % [seconds / 3600, seconds % 3600 / 60, seconds % 60]


func _claim() -> void:
	var saved := _store.claim_offline()
	refresh()
	%Status.text = "Claimed %d GOLD. Saved." % _store.last_claim_gold if saved else _store.status
	wallet_changed.emit()


func _back() -> void:
	back_requested.emit()
	queue_free()
