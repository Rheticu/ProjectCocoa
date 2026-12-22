class_name StatusDef
extends Resource

enum Polarity { POSITIVE, NEGATIVE, NEUTRAL }
## OWNER_TURN: baja al inicio del turno del dueño (buffs).
## ENEMY_TURN: baja al inicio del turno del rival (debuffs).
enum TickOn { OWNER_TURN, ENEMY_TURN }

@export var id: String = ""
@export var display_name: String = ""
@export var polarity: Polarity = Polarity.NEUTRAL
@export var tick_on: TickOn = TickOn.OWNER_TURN

@export_group("Modificadores")
@export var attack_multiplier: float = 1.0
@export var defense_multiplier: float = 1.0

@export_group("Visión")
@export var reveals_unit_to_enemies: bool = false
@export var reveals_adjacent_tiles: bool = false

@export_group("Aura")
## Si está activo, los aliados adyacentes (misma capa) reciben el mismo efecto.
@export var radiates_to_adjacent_allies: bool = false
