class_name AbilityRegistry
extends RefCounted

const ABILITIES_DIR := "res://data/abilities/"

static var _abilities: Dictionary = {}
static var _loaded: bool = false

static func has_ability(id: String) -> bool:
	_ensure_loaded()
	return _abilities.has(id)

static func get_ability(id: String) -> AbilityData:
	_ensure_loaded()
	return _abilities.get(id)

static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	for file_name in ResourceLoader.list_directory(ABILITIES_DIR):
		if file_name.ends_with("/"):
			continue
		var res = load(ABILITIES_DIR + file_name)
		if not (res is AbilityData):
			continue
		if res.id == "":
			push_error("AbilityRegistry: %s no tiene id" % file_name)
			continue
		if _abilities.has(res.id):
			push_error("AbilityRegistry: id repetido '%s' en %s" % [res.id, file_name])
			continue
		_abilities[res.id] = res
