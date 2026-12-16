extends MarginContainer
## Team tactics (PB-UI-008 layout): three choice tiles for the offense profile, its description and an example
## table of plate-appearance odds with the change from the balanced profile. %Profile keeps the selection.

const Presentation = preload("res://scripts/ui/presentation.gd")
const Kit = preload("res://scripts/ui/roster_kit.gd")
const Style = preload("res://scripts/ui/career_style.gd")

signal back_requested
signal save_status_changed

const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Tactics = preload("res://scripts/domain/offense_tactics.gd")
const EngineModel = preload("res://scripts/domain/plate_appearance_engine.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const ICON := preload("res://assets/ui/approved/icons/tactics.png")

var _store: Store
var _example: Dictionary = {}
var _tiles: Array[Button] = []


func _ready() -> void:
	Kit.cap_width(self, 16)
	Kit.back_button(%Back)
	Kit.text(%Title, 30, Color.WHITE, true)
	Kit.text(%Current, 19, Kit.MUTED, true)
	Kit.text(%Description, 20, Color.WHITE)
	%Description.add_theme_stylebox_override("normal", Kit.inset(16, 18))
	Kit.text(%Example, 18, Kit.MUTED, true)
	Kit.text(%Status, 19, Kit.MUTED)
	Kit.paint(%Apply, "Active", 72)
	%Apply.add_theme_font_size_override("font_size", 24)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Kit.PAGE)


func setup(store: Store) -> void:
	_store = store
	var group := ButtonGroup.new()
	for index in Tactics.PROFILES.size():
		var profile: String = Tactics.PROFILES[index]
		%Profile.add_item(tr(profile.to_upper()))
		var tile := Button.new()
		tile.name = "Choice_" + profile
		tile.text = tr(profile.to_upper())
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.button_group = group
		Kit.style_chip(tile)
		tile.custom_minimum_size.y = 72
		tile.add_theme_font_size_override("font_size", 23)
		tile.pressed.connect(_choose.bind(index))
		%Choices.add_child(tile)
		_tiles.append(tile)
	%Profile.select(Tactics.PROFILES.find(store.default_tactic()))
	var engine := EngineModel.new()
	if engine.configure(_json("res://data/config/plate_appearance_config.json"), _json(Catalog.TEST_SCHEMA)):
		_example = engine.probabilities({"contact": 50, "power": 50, "discipline": 50},
			{"velocity": 50, "control": 50, "stamina": 50}, 0, 0)
	_render()


func _choose(index: int) -> void:
	%Profile.select(index)
	_render()


func _render(_index: int = 0) -> void:
	var id: String = Tactics.PROFILES[%Profile.selected]
	for index in _tiles.size():
		_tiles[index].set_pressed_no_signal(index == %Profile.selected)
	%Current.text = tr("CURRENT · ") + tr(_store.default_tactic().to_upper())
	%Description.text = tr(Tactics.DESCRIPTIONS[id])
	for child in %Odds.get_children():
		%Odds.remove_child(child)
		child.queue_free()
	var distribution := _store.tactics.apply(_example, id)
	%Apply.disabled = distribution.is_empty()
	if distribution.is_empty():
		%Example.text = tr("Invalid tactic or probability configuration.")
		return
	%Example.text = tr("EXAMPLE · ALL SKILLS 50 · BASES EMPTY · 0 OUT")
	for outcome in EngineModel.OUTCOMES:
		var share: float = distribution[outcome]
		var delta: float = 100.0 * (share - float(_example[outcome]))
		var name := Kit.label(tr(outcome.capitalize()), 20, Color.WHITE, true)
		name.custom_minimum_size.x = 96
		%Odds.add_child(name)
		var bar := Kit.meter(share / 0.5, Style.ACCENT, 12)
		%Odds.add_child(bar)
		var value := Kit.label("%.2f%%" % (100.0 * share), 20, Color.WHITE, true)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.custom_minimum_size.x = 96
		%Odds.add_child(value)
		var change := Kit.label("%+.2f" % delta, 18, Style.GOOD if delta > 0.005 else (Style.BAD if delta < -0.005 else Kit.MUTED), true)
		change.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		change.custom_minimum_size.x = 76
		%Odds.add_child(change)


func _apply() -> void:
	_store.set_default_tactic(Tactics.PROFILES[%Profile.selected])
	%Status.text = Presentation.status(_store.status)
	_render()
	save_status_changed.emit()


func _back() -> void:
	hide()
	back_requested.emit()
	queue_free()


func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
