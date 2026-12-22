class_name DamageEffect
extends AbilityEffect

enum Affects { ENEMIES, ALLIES, EVERYONE }

## Daño con el lanzador a 100 de vida, antes de restar la defensa.
@export var base_damage: float = 80.0
## Si está activo, el daño baja proporcionalmente a la vida del lanzador.
@export var scale_with_caster_health: bool = true
@export var damage_multiplier: float = 1.0
@export var damage_multiplier_when_element_active: float = 2.5
@export var affects: Affects = Affects.ENEMIES
## Si está activo, las unidades que el lanzador no ve nunca reciben daño.
@export var only_visible_units: bool = true

func apply(ctx: AbilityContext) -> void:
	if ctx.target == null or ctx.ability == null:
		return
	var element_active := ctx.is_element_active()
	# Primero se reúnen las víctimas y luego se aplica el daño, porque una muerte
	# modifica la lista de unidades.
	for unit in _find_victims(ctx):
		ctx.combat_system.apply_direct_damage(unit, calculate_damage(ctx.caster, unit, element_active))

## Daño final sobre un objetivo. También lo usa la vista previa de la UI.
func calculate_damage(caster: Unit, target: Unit, element_active: bool) -> int:
	var multiplier := damage_multiplier_when_element_active if element_active else damage_multiplier
	var health_factor := caster.health / 100.0 if scale_with_caster_health else 1.0
	return int(max(0.0, base_damage * health_factor * multiplier - target.get_total_defense(0)))

func _find_victims(ctx: AbilityContext) -> Array[Unit]:
	var center := ctx.target.grid_position
	var layer_is_shade := ctx.target.is_shade()
	var tiles: Array[Vector2i] = []
	for offset in ctx.ability.area_offsets:
		var pos := center + offset
		if ctx.ability.use_wrap:
			pos = ctx.grid_system.wrap_x(pos)
		if ctx.grid_system.is_in_bounds(pos) and pos not in tiles:
			tiles.append(pos)
	var result: Array[Unit] = []
	for unit in ctx.game_manager.all_units:
		if unit.is_loaded or unit.is_shade() != layer_is_shade:
			continue
		if not _matches_team(unit, ctx.caster):
			continue
		if unit.grid_position not in tiles:
			continue
		if only_visible_units and not _is_visible_to_caster(unit, ctx):
			continue
		result.append(unit)
	return result

func _matches_team(unit: Unit, caster: Unit) -> bool:
	match affects:
		Affects.ENEMIES: return unit.team != caster.team
		Affects.ALLIES: return unit.team == caster.team
	return true

func _is_visible_to_caster(unit: Unit, ctx: AbilityContext) -> bool:
	if unit.is_shade():
		return ctx.fog_system.is_shade_visible(unit.grid_position, ctx.caster.team)
	return ctx.fog_system.is_visible(unit.grid_position, ctx.caster.team)
