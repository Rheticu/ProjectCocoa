class_name GainFundsEffect
extends AbilityEffect

## FIXED: dinero total si la habilidad golpeó a alguien.
## PER_DAMAGE_POINT: dinero por cada punto de daño hecho.
## DAMAGE_VALUE: fracción del costo de la unidad dañada según el daño (daño/100 x costo x cantidad).
## PER_TARGET_HEALTH: dinero por cada punto de vida que tenía el objetivo antes del golpe.
enum Mode { FIXED, PER_DAMAGE_POINT, DAMAGE_VALUE, PER_TARGET_HEALTH }

@export var mode: Mode = Mode.PER_DAMAGE_POINT
@export var amount: float = 10.0
## Multiplicador cuando es el turno del elemento del lanzador.
@export var multiplier_when_element_active: float = 1.0

func apply(ctx: AbilityContext) -> void:
	if ctx.damage_log.is_empty():
		return
	var total := 0.0
	if mode == Mode.FIXED:
		total = amount
	else:
		for entry in ctx.damage_log:
			match mode:
				Mode.PER_DAMAGE_POINT: total += amount * entry["damage"]
				Mode.DAMAGE_VALUE: total += amount * entry["cost"] * entry["damage"] / 100.0
				Mode.PER_TARGET_HEALTH: total += amount * entry["health_before"]
	if ctx.is_element_active():
		total *= multiplier_when_element_active
	var gain := int(total)
	if gain > 0:
		ctx.game_manager.add_funds(ctx.caster.team, gain)
