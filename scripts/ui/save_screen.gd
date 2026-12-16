extends MarginContainer

const Presentation = preload("res://scripts/ui/presentation.gd")
const Kit = preload("res://scripts/ui/roster_kit.gd")
const Style = preload("res://scripts/ui/career_style.gd")

signal back_requested
signal profile_replaced

const Store = preload("res://scripts/infrastructure/profile_store.gd")
var _store: Store
var _summary: HBoxContainer


func _ready() -> void:
	%ConfirmReset.ok_button_text = tr("Reset")
	%ConfirmReset.cancel_button_text = tr("Cancel")
	_restyle()


## PB-UI-009: the shared navy page (backdrop, header with the icon back button, glass panels, flat actions). The
## scene nodes, unique names and connections are unchanged.
func _restyle() -> void:
	var page := Kit.page(self, tr("SAVE DATA"), false, Kit.Tokens.MAX_WIDTH)
	var header: HBoxContainer = page["header"]
	header.get_node("Back").free()
	Kit.back_button(%Back)
	%Back.reparent(header, false)
	%Back.owner = self
	header.move_child(%Back, 0)
	var layout: VBoxContainer = $Layout
	layout.reparent(page["body"], false)
	layout.owner = self
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	%Title.hide()
	Kit.text(%Status, 19, Kit.MUTED)
	_summary = HBoxContainer.new()
	_summary.name = "Summary"
	var summary_card := Kit.panel(16)
	summary_card.add_child(_summary)
	%Body.add_child(summary_card)
	%Body.move_child(summary_card, 0)
	for entry in [[%Details, ""], [%Recent, "RECENT MATCHES"]]:
		var card := Kit.panel(16)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 8)
		card.add_child(column)
		%Body.add_child(card)
		if not str(entry[1]).is_empty():
			column.add_child(Kit.section(tr(entry[1])))
		(entry[0] as Label).reparent(column, false)
		(entry[0] as Label).owner = self
		Kit.text(entry[0], 20, Color.WHITE)
	%HistoryHeading.hide()
	Kit.paint(%SaveNow, "Active")
	Kit.paint(%Reload, "Menu")
	Kit.paint(%Reset, "Danger")
	Kit.style_dialog(%ConfirmReset)


func setup(store: Store) -> void:
	_store = store
	_refresh()


func _refresh() -> void:
	var data := _store.snapshot()
	%SaveNow.disabled = _store.club == null
	%Status.text = Presentation.status(_store.status)
	if data.is_empty():
		%Details.text = tr("No profile available.")
		%Recent.text = ""
		return
	var stats: Dictionary = data["matches"]
	var win_rate: float = float(stats["wins"]) / stats["completed"] if stats["completed"] > 0 else 0.0
	%Details.text = tr("%s\nOwned cards: %d\nCompleted: %d\nWins: %d   Losses: %d   Draws: %d"
		+ "\nWin rate: %.1f%%\nRuns for / against: %d / %d\nLast saved (UTC): %s\nSchema version: %d") % [
		tr(_store.club.club_name), _store.club.card_ids().size(), stats["completed"],
		stats["wins"], stats["losses"], stats["draws"], win_rate * 100.0,
		stats["runs_for"], stats["runs_against"],
		Time.get_datetime_string_from_unix_time(int(data["saved_at"]), true), data["schema_version"]]
	var rows := PackedStringArray()
	for result in stats["recent"]:
		rows.append("%s · %d–%d · %s" % [
			tr(result["result"]), result["runs_for"], result["runs_against"], tr(result["opponent"])])
	%Recent.text = tr("No completed matches yet.") if rows.is_empty() else "\n".join(rows)
	if _summary != null:
		for child in _summary.get_children():
			child.queue_free()
		Style.stats(_summary, [[tr("Cards"), _store.club.card_ids().size()], [tr("Matches"), stats["completed"]],
			[tr("Win rate"), "%.1f%%" % (win_rate * 100.0)], [tr("Runs"), "%d / %d" % [stats["runs_for"],
			stats["runs_against"]]]], Style.ON_NAVY, Style.ON_NAVY_MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL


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
