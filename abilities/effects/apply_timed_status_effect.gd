class_name ApplyTimedStatusEffect
extends AbilityEffect

@export var status: StatusDef
@export var turns: int = 2
@export var turns_when_element_active: int = 4

func apply(ctx: AbilityContext) -> void:
	if ctx.target == null:
		return
	if status == null:
		push_warning("ApplyTimedStatusEffect: no tiene estado asignado")
		return
	var duration := turns_when_element_active if ctx.is_element_active() else turns
	ctx.target.set_status_turns(status.id, duration)
