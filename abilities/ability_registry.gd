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

## Revisa los datos al cargar y avisa en la consola de errores típicos. Solo en builds de depuración.
static func _validate_all() -> void:
	if not OS.is_debug_build():
		return
	var used := {}
	for file_name in ResourceLoader.list_directory("res://data/units/"):
		if file_name.ends_with("/"):
			continue
		var unit_data := load("res://data/units/" + file_name) as UnitData
		if unit_data == null:
			continue
		for def in unit_data.abilities:
			if def == null:
				push_warning("Registro: %s tiene una casilla vacía en Abilities" % file_name)
				continue
			used[def.id] = true
			if def.targeting == AbilityData.Targeting.TILE:
				if def.range_source == AbilityData.RangeSource.UNIT_ABILITY_RANGE and unit_data.ability_range <= 0:
					push_warning("Registro: %s en %s usa el rango de habilidad, que vale 0" % [def.id, file_name])
				if def.range_source == AbilityData.RangeSource.UNIT_ATTACK_RANGE and unit_data.attack_range <= 0:
					push_warning("Registro: %s en %s usa el rango de ataque, que vale 0" % [def.id, file_name])
	for id in _abilities:
		var def: AbilityData = _abilities[id]
		if def.effects.is_empty():
			push_warning("Registro: %s no tiene efectos" % id)
		if def.display_name == "":
			push_warning("Registro: %s no tiene Display Name" % id)
		if id != id.to_upper() or " " in id:
			push_warning("Registro: el id '%s' debería ir en mayúsculas y sin espacios" % id)
		if def.targeting == AbilityData.Targeting.DIRECTION and def.area_offsets.is_empty():
			push_warning("Registro: %s es por dirección pero no tiene Area Offsets" % id)
		if not used.has(id):
			push_warning("Registro: %s no está en la lista de ninguna unidad" % id)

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
		_validate_all()
