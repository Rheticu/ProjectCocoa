class_name AbilityData
extends Resource

enum Targeting { TILE, DIRECTION, SELF }
enum TargetFilter { ENEMY, ALLY, ANY_UNIT, EMPTY_TILE }
enum RangeSource { FIXED, UNIT_ABILITY_RANGE, UNIT_ATTACK_RANGE }
enum Layer { AUTO, NORMAL, SHADE }

@export var id: String = ""
@export var display_name: String = ""

@export_group("Costo y requisitos")
@export var mana_cost: int = 0
@export var can_use_after_move: bool = true
## Vida mínima del lanzador para poder usar la habilidad.
@export var min_caster_health: int = 0

@export_group("Objetivo")
@export var targeting: Targeting = Targeting.TILE
@export var target_filter: TargetFilter = TargetFilter.ENEMY
@export var range_source: RangeSource = RangeSource.UNIT_ABILITY_RANGE
@export var fixed_range: int = 1
@export var use_wrap: bool = false
## Casillas afectadas, relativas al objetivo elegido (o a la dirección).
@export var area_offsets: Array[Vector2i] = [Vector2i.ZERO]
## Capa de las unidades alcanzadas. AUTO = la del objetivo elegido (o la del lanzador).
@export var target_layer: Layer = Layer.AUTO
## Si está activo, las unidades que el lanzador no ve nunca son alcanzadas.
@export var hits_only_visible: bool = true
## Si es falso, la casilla elegida puede estar vacía y la habilidad golpea lo que haya en su área.
@export var target_needs_unit: bool = true
@export_group("Efectos")
@export var effects: Array[AbilityEffect] = []

func get_range(unit: Unit) -> int:
	match range_source:
		RangeSource.UNIT_ABILITY_RANGE: return unit.ability_range
		RangeSource.UNIT_ATTACK_RANGE: return unit.attack_range
	return fixed_range

## Habilidades que apuntan a una casilla vacía (por ejemplo, invocar).
func is_empty_tile_ability() -> bool:
	return target_filter == TargetFilter.EMPTY_TILE

## Habilidades que apuntan a una casilla cualquiera y golpean lo que haya en su área.
func is_free_tile_ability() -> bool:
	return targeting == Targeting.TILE and not target_needs_unit and target_filter != TargetFilter.EMPTY_TILE

## Para habilidades de casilla vacía: ¿se revisa la capa de shades?
func empty_tile_uses_shade_layer(caster: Unit) -> bool:
	match target_layer:
		Layer.NORMAL: return false
		Layer.SHADE: return true
	return caster.is_shade()
