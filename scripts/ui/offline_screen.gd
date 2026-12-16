extends MarginContainer
## Offline rewards (PB-UI-008 layout): header with balance, a reward card with the chest, the amount ready to
## claim and the stored time against the cap, the interval details and one claim button. Rules stay in the store.

const Presentation = preload("res://scripts/ui/presentation.gd")
const Kit = preload("res://scripts/ui/roster_kit.gd")
const Style = preload("res://scripts/ui/career_style.gd")
const Tokens = preload("res://scripts/ui/lobby_tokens.gd")

signal back_requested
signal wallet_changed

const Store = preload("res://scripts/infrastructure/profile_store.gd")
var _store: Store


func _ready() -> void:
	Kit.cap_width(self, 16)
	Kit.back_button(%Back)
	Kit.text(%Title, 30, Color.WHITE, true)
	Kit.text(%Current, 20, Color.WHITE, true)
	%Current.add_theme_stylebox_override("normal", Style.flat(Color(1, 1, 1, 0.1), 24, 16, 8))
	%Current.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	%Hero.add_theme_stylebox_override("panel", Kit.glass(22, 22))
	Kit.text(%Ready, 34, Kit.VALUE, true)
	Kit.text(%Stored, 18, Kit.MUTED)
	Kit.style_progress(%RewardProgress, Style.GOOD)
	Kit.text(%Example, 20, Kit.MUTED)
	%Example.add_theme_stylebox_override("normal", Kit.inset(18, 20))
	Kit.text(%Status, 19, Kit.MUTED)
	Kit.paint(%Claim, "Active", 72)
	%Claim.add_theme_font_size_override("font_size", 24)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Kit.PAGE)


func setup(store: Store) -> void:
	_store = store
	refresh()


func refresh() -> void:
	var idle := _store.offline_status()
	%Current.text = Tokens.grouped(_store.gold()) + " G"
	%Current.tooltip_text = tr("Balance: %d GOLD") % _store.gold()
	%Example.text = tr("Last offline interval: %s\nUnclaimed time: %s\nReward time: %s\nMaximum stored time: %s\n\nReady to claim: %d GOLD") % [
		_duration(idle.get("last_elapsed", 0)), _duration(idle.get("pending", 0)),
		_duration(idle["eligible"]), _duration(_store.economy.max_elapsed), idle["gold"]]
	%Ready.text = "+%s G" % Tokens.grouped(idle["gold"]) if idle["gold"] > 0 else "수령 가능 보상 없음"
	%Ready.add_theme_color_override("font_color", Kit.VALUE if idle["gold"] > 0 else Kit.MUTED)
	%Stored.text = "누적 %s / 최대 %s" % [_duration(idle.get("pending", 0)), _duration(_store.economy.max_elapsed)]
	%RewardProgress.value = 100.0 * float(idle.get("pending", 0)) / _store.economy.max_elapsed
	%Claim.disabled = idle["gold"] <= 0
	if idle.get("clock_reversed", false):
		%Status.text = tr("Device time moved backward. Previously earned rewards are preserved.")


@warning_ignore("integer_division")
func _duration(seconds: int) -> String:
	return tr("%dh %02dm %02ds") % [seconds / 3600, seconds % 3600 / 60, seconds % 60]


func _claim() -> void:
	var saved := _store.claim_offline()
	refresh()
	%Status.text = tr("Claimed %d GOLD. Saved.") % _store.last_claim_gold if saved else Presentation.status(_store.status)
	if saved:
		Presentation.current().play("reward")
		if Presentation.current().options["effects"]:
			%ChestArt.modulate = Color("#ffe28b")
			create_tween().tween_property(%ChestArt, "modulate", Color.WHITE, 0.55)
	wallet_changed.emit()


func _back() -> void:
	back_requested.emit()
	queue_free()
