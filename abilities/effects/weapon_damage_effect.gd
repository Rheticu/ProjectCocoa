class_name WeaponDamageEffect
extends AbilityEffect

## Fracción del daño de un ataque normal que hace esta habilidad.
@export var damage_factor: float = 1.0

func apply(ctx: AbilityContext) -> void:
	for unit in ctx.victims:
		if not is_instance_valid(unit):
			continue
		ctx.combat_system.apply_direct_damage(unit, _damage(ctx.combat_system, ctx.caster, unit))

func preview_damage(caster: Unit, target: Unit, _element_active: bool, combat_system: CombatSystem) -> int:
	return _damage(combat_system, caster, target)

func _damage(combat_system: CombatSystem, caster: Unit, target: Unit) -> int:
	return int(combat_system.calculate_damage(caster, target) * damage_factor)
