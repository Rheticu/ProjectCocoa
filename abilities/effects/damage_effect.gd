class_name DamageEffect
extends AbilityEffect

## Daño con el lanzador a 100 de vida, antes de restar la defensa.
@export var base_damage: float = 80.0
## Si está activo, el daño baja proporcionalmente a la vida del lanzador.
@export var scale_with_caster_health: bool = true
@export var damage_multiplier: float = 1.0
@export var damage_multiplier_when_element_active: float = 2.5

func apply(ctx: AbilityContext) -> void:
	var element_active := ctx.is_element_active()
	for unit in ctx.victims:
		if not is_instance_valid(unit):
			continue
		ctx.combat_system.apply_direct_damage(unit, calculate_damage(ctx.caster, unit, element_active))

## Daño final sobre un objetivo. También lo usa la vista previa de la UI.
func calculate_damage(caster: Unit, target: Unit, element_active: bool) -> int:
	var multiplier := damage_multiplier_when_element_active if element_active else damage_multiplier
	var health_factor := caster.health / 100.0 if scale_with_caster_health else 1.0
	return int(max(0.0, base_damage * health_factor * multiplier - target.get_total_defense(0)))

func preview_damage(caster: Unit, target: Unit, element_active: bool, _combat_system: CombatSystem) -> int:
	return calculate_damage(caster, target, element_active)
