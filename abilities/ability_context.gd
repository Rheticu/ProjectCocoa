class_name AbilityContext
extends RefCounted

var caster: Unit
var target: Unit
var target_pos: Vector2i = Vector2i(-1, -1)
var direction: Vector2i = Vector2i.ZERO
var ability: AbilityData
## Posición hipotética del lanzador (la IA evalúa casillas a las que todavía no se mueve).
var simulated_caster_pos: Vector2i = Vector2i(-9999, -9999)

# Datos extra que viajan por red (por ejemplo ids de unidades nuevas)
var extra: Dictionary = {}
## Unidades alcanzadas por la habilidad. Las decide quien la usa y viajan en la acción.
var victims: Array[Unit] = []
## Daño efectivo aplicado por los efectos de esta habilidad (lo usan los efectos que reaccionan al daño).
var damage_log: Array[Dictionary] = []

var game_manager: GameManager
var combat_system: CombatSystem
var grid_system: GridSystem
var fog_system: FogSystem

## ¿Es el turno del elemento del shade que lanza la habilidad?
func is_element_active() -> bool:
	if not (caster is Shade):
		return false
	var current: String = GameManager.Element.keys()[game_manager.current_element]
	return current == (caster as Shade).shade_element

## Rota un offset escrito "mirando al este" hacia la dirección dada.
static func rotate_offset(offset: Vector2i, dir: Vector2i) -> Vector2i:
	match dir:
		Vector2i.LEFT: return Vector2i(-offset.x, -offset.y)
		Vector2i.DOWN: return Vector2i(-offset.y, offset.x)
		Vector2i.UP: return Vector2i(offset.y, -offset.x)
	return offset

## Casillas que cubre la habilidad según su objetivo.
func get_area_tiles() -> Array[Vector2i]:
	var by_direction := ability.targeting == AbilityData.Targeting.DIRECTION
	var origin: Vector2i
	if by_direction or ability.targeting == AbilityData.Targeting.SELF:
		origin = caster.grid_position if simulated_caster_pos == Vector2i(-9999, -9999) else simulated_caster_pos
	elif target != null:
		origin = target.grid_position
	else:
		origin = target_pos
	var tiles: Array[Vector2i] = []
	for offset in ability.area_offsets:
		var shifted: Vector2i = AbilityContext.rotate_offset(offset, direction) if by_direction else offset
		var pos := origin + shifted
		if ability.use_wrap:
			pos = grid_system.wrap_x(pos)
		if grid_system.is_in_bounds(pos) and pos not in tiles:
			tiles.append(pos)
	return tiles

func find_victims() -> Array[Unit]:
	var tiles := get_area_tiles()
	var result: Array[Unit] = []
	for unit in game_manager.all_units:
		if unit.is_loaded or not _layer_matches(unit) or not _team_matches(unit):
			continue
		if unit.grid_position not in tiles:
			continue
		if ability.hits_only_visible and not _is_visible_to_caster(unit):
			continue
		result.append(unit)
	return result

func _layer_matches(unit: Unit) -> bool:
	match ability.target_layer:
		AbilityData.Layer.NORMAL: return not unit.is_shade()
		AbilityData.Layer.SHADE: return unit.is_shade()
	var layer_is_shade := target.is_shade() if target != null else caster.is_shade()
	return unit.is_shade() == layer_is_shade

func _team_matches(unit: Unit) -> bool:
	match ability.target_filter:
		AbilityData.TargetFilter.ENEMY: return unit.team != caster.team
		AbilityData.TargetFilter.ALLY: return unit.team == caster.team
		AbilityData.TargetFilter.ANY_UNIT: return true
	return false

func _is_visible_to_caster(unit: Unit) -> bool:
	if unit.is_shade():
		return fog_system.is_shade_visible(unit.grid_position, caster.team)
	return fog_system.is_visible(unit.grid_position, caster.team)

func _tile_seen_by_caster(pos: Vector2i, shade_layer: bool) -> bool:
	if shade_layer:
		return fog_system.is_shade_visible(pos, caster.team)
	return fog_system.is_visible(pos, caster.team)

## ¿Hay en la casilla una unidad que el lanzador ve? Las ocultas no bloquean (provocan emboscada).
func is_tile_blocked(pos: Vector2i) -> bool:
	var shade_layer := ability.empty_tile_uses_shade_layer(caster)
	return game_manager.get_unit_at(pos, shade_layer) != null and _tile_seen_by_caster(pos, shade_layer)

## Enemigo oculto que ocupa la casilla (null si no hay).
func find_hidden_blocker(pos: Vector2i) -> Unit:
	var shade_layer := ability.empty_tile_uses_shade_layer(caster)
	var unit_at := game_manager.get_unit_at(pos, shade_layer)
	if unit_at == null or unit_at.team == caster.team or _tile_seen_by_caster(pos, shade_layer):
		return null
	return unit_at

func record_damage(unit: Unit, damage: int) -> void:
	damage_log.append({
		"unit": unit,
		"damage": mini(damage, unit.health),
		"health_before": unit.health,
		"cost": unit.data.cost if unit.data else 0,
	})
