extends MarginContainer

signal back_requested
signal profile_replaced

const Store = preload("res://scripts/infrastructure/profile_store.gd")
var _store: Store


func setup(store: Store) -> void:
	_store = store
	_refresh()


func _refresh() -> void:
	var data := _store.snapshot()
	%SaveNow.disabled = _store.club == null
	%Status.text = _store.status
	if data.is_empty():
		%Details.text = "No profile available."
		%Recent.text = ""
		return
	var stats: Dictionary = data["matches"]
	var win_rate: float = float(stats["wins"]) / stats["completed"] if stats["completed"] > 0 else 0.0
	%Details.text = ("%s\nOwned cards: %d\nCompleted: %d\nWins: %d   Losses: %d   Draws: %d"
		+ "\nWin rate: %.1f%%\nRuns for / against: %d / %d\nLast saved (UTC): %s\nSchema version: %d") % [
		_store.club.club_name, _store.club.card_ids().size(), stats["completed"],
		stats["wins"], stats["losses"], stats["draws"], win_rate * 100.0,
		stats["runs_for"], stats["runs_against"],
		Time.get_datetime_string_from_unix_time(int(data["saved_at"]), true), data["schema_version"]]
	var rows := PackedStringArray()
	for result in stats["recent"]:
		rows.append("%s · %d–%d · %s" % [
			result["result"], result["runs_for"], result["runs_against"], result["opponent"]])
	%Recent.text = "No completed matches yet." if rows.is_empty() else "\n".join(rows)


func _save() -> void:
	_store.save_now()
	_refresh()


func _reload() -> void:
	if _store.reload():
		profile_replaced.emit()
	_refresh()


func _ask_reset() -> void:
	%ConfirmReset.popup_centered()


func _reset_confirmed() -> void:
	if _store.reset_profile():
		profile_replaced.emit()
	_refresh()


func _back() -> void:
	hide()
	back_requested.emit()
	queue_free()
