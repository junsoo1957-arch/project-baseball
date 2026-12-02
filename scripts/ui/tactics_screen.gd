extends MarginContainer

const Presentation = preload("res://scripts/ui/presentation.gd")

signal back_requested
signal save_status_changed

const Store = preload("res://scripts/infrastructure/profile_store.gd")
const Tactics = preload("res://scripts/domain/offense_tactics.gd")
const EngineModel = preload("res://scripts/domain/plate_appearance_engine.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")

var _store: Store
var _example: Dictionary = {}


func setup(store: Store) -> void:
	_store = store
	for profile in Tactics.PROFILES:
		%Profile.add_item(tr(profile.to_upper()))
	%Profile.select(Tactics.PROFILES.find(store.default_tactic()))
	var engine := EngineModel.new()
	if engine.configure(_json("res://data/config/plate_appearance_config.json"), _json(Catalog.TEST_SCHEMA)):
		_example = engine.probabilities({"contact": 50, "power": 50, "discipline": 50},
			{"velocity": 50, "control": 50, "stamina": 50}, 0, 0)
	_render()


func _render(_index: int = 0) -> void:
	var id: String = Tactics.PROFILES[%Profile.selected]
	%Current.text = tr("CURRENT · ") + tr(_store.default_tactic().to_upper())
	%Description.text = tr(Tactics.DESCRIPTIONS[id])
	var distribution := _store.tactics.apply(_example, id)
	%Apply.disabled = distribution.is_empty()
	if distribution.is_empty():
		%Example.text = tr("Invalid tactic or probability configuration.")
		return
	var rows := PackedStringArray([tr("EXAMPLE · ALL SKILLS 50 · BASES EMPTY · 0 OUT")])
	for outcome in EngineModel.OUTCOMES:
		rows.append("%s   %.2f%%   (%+.2f pp)" % [tr(outcome.capitalize()), 100.0 * distribution[outcome],
			100.0 * (distribution[outcome] - _example[outcome])])
	%Example.text = "\n".join(rows)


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
