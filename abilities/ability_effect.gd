class_name AbilityEffect
extends Resource

## Se llama al ejecutarse la habilidad. Cada tipo de efecto lo sobrescribe.
func apply(_ctx: AbilityContext) -> void:
	pass

## ¿Este efecto crea una unidad nueva? Si es así, la acción lleva su id por red.
func needs_new_unit_id() -> bool:
	return false

## Daño previsto sobre un objetivo para la vista previa de la UI (-1 = este efecto no hace daño).
func preview_damage(_caster: Unit, _target: Unit, _element_active: bool, _combat_system: CombatSystem) -> int:
	return -1
