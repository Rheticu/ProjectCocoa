class_name SummonUnitEffect
extends AbilityEffect

const UNIT_SCENE := "res://scenes/units/Unit.tscn"

@export var unit_data: UnitData
## Bono de ataque de la unidad invocada si es el turno del elemento del shade.
@export var attack_bonus_when_element_active: float = 0.15
@export var can_act_on_spawn: bool = false

func needs_new_unit_id() -> bool:
	return true

func apply(ctx: AbilityContext) -> void:
	if unit_data == null:
		push_error("SummonUnitEffect: falta unit_data")
		return
	var unit: Unit = (load(UNIT_SCENE) as PackedScene).instantiate()
	unit.data = unit_data
	unit.team = ctx.caster.team
	unit.unit_id = ctx.extra.get("new_unit_id", -1)
	unit.grid_position = ctx.target_pos
	if not can_act_on_spawn:
		unit.state = Unit.State.MOVED
	if ctx.is_element_active():
		unit.summon_attack_bonus = attack_bonus_when_element_active
	ctx.game_manager.current_map.get_node("Units").add_child(unit)
	ctx.game_manager.register_unit(unit)
	unit.update_visual()
