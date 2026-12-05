extends MarginContainer

const Traits = preload("res://scripts/domain/player_traits.gd")
const Approved = preload("res://scripts/ui/approved_ui.gd")
const Presentation = preload("res://scripts/ui/presentation.gd")

signal back_requested
signal save_status_changed

const CardView = preload("res://scripts/ui/player_card_view.gd")
const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")

var _store: Store
var _catalog: Catalog
var _ids := PackedStringArray()
var _selected := -1
var _training := false


func _ready() -> void:
	Approved.gauge(%Progress)
	%Progress.accessibility_name = tr("XP progress")


func setup(store: Store, catalog: Catalog) -> void:
	_store = store
	_catalog = catalog
	_ids = store.club.card_ids()
	if not _ids.is_empty():
		_selected = 0
	_refresh()


func _select(index: int) -> void:
	_selected = index
	%Status.text = ""
	_refresh_details()


func _refresh() -> void:
	var list: ItemList = %Cards
	list.clear()
	for id in _ids:
		var card := _store.club.find_card(id)
		var player := _catalog.find_player(card.player_id)
		var signature := card.player_id.begins_with("signature-")
		var grade: String = "SIG" if signature else player["grade"]
		var label := tr("%s · %s · Lv %d") % [tr(str(player["name"])), grade, card.level]
		label += "  ·  %s  ·  %s" % [player["position"], id.right(6)]
		list.add_item(label, CardView.portrait(player))
		list.set_item_custom_fg_color(list.item_count - 1, CardView.COLORS.get(grade, Color("#ff8edb") if signature else Color("#ffdb8c")))
	if _selected >= 0:
		list.select(_selected)
		_refresh_details()


func _refresh_details() -> void:
	var card := _store.club.find_card(_ids[_selected])
	var player := _catalog.find_player(card.player_id)
	var progress := _store.growth.progress(card.level, card.experience)
	%Progress.value = progress["fraction"] * 100.0
	var level_text := tr("MAX LEVEL") if card.level >= _store.growth.max_level \
		else (tr("%d XP to next level") % progress["remaining"])
	%Progress.accessibility_description = level_text
	var lines := PackedStringArray([tr("Level %d · %d XP · %s") % [card.level, card.experience, level_text], "", tr("BASE + BONUS = APPLIED")])
	var effective := _store.growth.effective_skills(player, card.level, card.card_instance_id, _store.club.club_id)
	%Highlight.show_player(player, card.level, card.experience, progress["fraction"], "", effective)
	for skill in effective:
		var base: int = player["skills"][skill]
		lines.append("%s   %d + %d = %d" % [tr(skill.capitalize()), base, effective[skill] - base, effective[skill]])
	var ability := Traits.describe(player)
	if not ability.is_empty():
		lines.append("특수 능력: %s (+%d)" % [ability["name"], ability["bonus"]])
	%Details.text = "\n".join(lines)
	var cost := _store.economy.training_cost
	%Wallet.text = tr("Balance: %d GOLD") % _store.gold()
	%Train.text = tr("TRAIN  (%d GOLD / +%d XP)") % [cost, _store.facility_training_xp(card.card_instance_id)]
	%Train.disabled = _training or card.level >= _store.growth.max_level or _store.gold() < cost
	if _store.gold() < cost and %Status.text.is_empty():
		%Status.text = tr("Not enough GOLD for training.")


func _train() -> void:
	if %Train.disabled or _training or _selected < 0 or _selected >= _ids.size():
		return
	_training = true
	%Train.disabled = true
	if _store.train_card(_ids[_selected]):
		var award := _store.last_training
		%Status.text = tr("+%d XP · Saved") % award["xp"]
		if award["level"] > award["old_level"]:
			Presentation.current().play("level")
			if Presentation.current().options["effects"]:
				%Highlight.modulate = Color("#ffe298")
				create_tween().tween_property(%Highlight, "modulate", Color.WHITE, 0.62)
			%Status.text += tr(" · LEVEL UP %d → %d") % [award["old_level"], award["level"]]
	else:
		%Status.text = Presentation.status(_store.status)
	save_status_changed.emit()
	_refresh()
	_release_training.call_deferred()


func _release_training() -> void:
	if is_queued_for_deletion():
		return
	_training = false
	_refresh_details()


func _back() -> void:
	hide()
	back_requested.emit()
	queue_free()
