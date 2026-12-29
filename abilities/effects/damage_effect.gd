class_name DamageEffect
extends AbilityEffect

## Daño con el lanzador a 100 de vida, antes de restar la defensa.
@export var base_damage: float = 80.0
## Si está activo, el daño baja proporcionalmente a la vida del lanzador.
@export var scale_with_caster_health: bool = true
@export var damage_multiplier: float = 1.0
@export var damage_multiplier_when_element_active: float = 2.5
## Si está activo, Boost y Muddle del lanzador afectan el daño de esta habilidad.
@export var uses_attack_modifiers: bool = false
## Si está activo, el terreno del objetivo reduce el daño.
@export var uses_terrain_defense: bool = false

func apply(ctx: AbilityContext) -> void:
	var element_active := ctx.is_element_active()
	for unit in ctx.victims:
		if not is_instance_valid(unit):
			continue
		var dmg := calculate_damage(ctx.combat_system, ctx.caster, unit, element_active)
		ctx.record_damage(unit, dmg)
		ctx.combat_system.apply_direct_damage(unit, dmg)

## Daño final sobre un objetivo. También lo usan la vista previa y la IA.
func calculate_damage(combat_system: CombatSystem, caster: Unit, target: Unit, element_active: bool) -> int:
	var multiplier := damage_multiplier_when_element_active if element_active else damage_multiplier
	var health_factor := caster.health / 100.0 if scale_with_caster_health else 1.0
	var raw := base_damage * health_factor * multiplier
	return combat_system.finalize_damage(raw, caster, target, uses_attack_modifiers, uses_terrain_defense)

func preview_damage(caster: Unit, target: Unit, element_active: bool, combat_system: CombatSystem) -> int:
	return calculate_damage(combat_system, caster, target, element_active)
