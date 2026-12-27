class_name DivideEffect
extends AbilityEffect

## Fracción de la vida actual con la que quedan el original y el clon.
@export var health_fraction: float = 0.4

func needs_new_unit_id() -> bool:
	return true

func apply(ctx: AbilityContext) -> void:
	var caster := ctx.caster
	if caster.scene_file_path == "":
		push_error("DivideEffect: la unidad no viene de una escena")
		return
	var new_hp := int(caster.health * health_fraction)
	caster.health = new_hp
	caster.update_visual()
	var clone: Unit = (load(caster.scene_file_path) as PackedScene).instantiate()
	clone.data = caster.data
	clone.team = caster.team
	clone.unit_id = ctx.extra.get("new_unit_id", -1)
	clone.grid_position = ctx.target_pos
	clone.health = new_hp
	clone.state = Unit.State.MOVED
	ctx.game_manager.current_map.get_node("Units").add_child(clone)
	ctx.game_manager.register_unit(clone)
