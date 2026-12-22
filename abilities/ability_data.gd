class_name AbilityData
extends Resource

enum Targeting { TILE, DIRECTION, SELF }
enum TargetFilter { ENEMY, ALLY, ANY_UNIT, EMPTY_TILE }
enum RangeSource { FIXED, UNIT_ABILITY_RANGE, UNIT_ATTACK_RANGE }

@export var id: String = ""
@export var display_name: String = ""

@export_group("Costo y requisitos")
@export var mana_cost: int = 0
@export var can_use_after_move: bool = true

@export_group("Objetivo")
@export var targeting: Targeting = Targeting.TILE
@export var target_filter: TargetFilter = TargetFilter.ENEMY
@export var range_source: RangeSource = RangeSource.UNIT_ABILITY_RANGE
@export var fixed_range: int = 1
@export var use_wrap: bool = false
## Casillas afectadas, relativas al objetivo elegido (o a la dirección).
@export var area_offsets: Array[Vector2i] = [Vector2i.ZERO]

@export_group("Efectos")
@export var effects: Array[AbilityEffect] = []

func get_range(unit: Unit) -> int:
	match range_source:
		RangeSource.UNIT_ABILITY_RANGE: return unit.ability_range
		RangeSource.UNIT_ATTACK_RANGE: return unit.attack_range
	return fixed_range
