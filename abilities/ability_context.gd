class_name AbilityContext
extends RefCounted

var caster: Unit
var target: Unit
var target_pos: Vector2i = Vector2i(-1, -1)
var direction: Vector2i = Vector2i.ZERO
var ability: AbilityData

# Datos extra que viajan por red (por ejemplo ids de unidades nuevas)
var extra: Dictionary = {}

var game_manager: GameManager
var combat_system: CombatSystem
var grid_system: GridSystem
var fog_system: FogSystem

## ¿Es el turno del elemento del shade que lanza la habilidad?
func is_element_active() -> bool:
	if not (caster is Shade):
		return false
	var current: String = GameManager.Element.keys()[game_manager.current_element]
	return current == (caster as Shade).shade_element
