class_name SelectionSystem
extends Node

@onready var game_manager = $"../GameManager"
@onready var movement_system = $"../MovementSystem"
@onready var combat_system = $"../CombatSystem"
@onready var turn_manager = $"../TurnManager"
@onready var grid_system = $"../GridSystem"
@onready var fog_system = $"../FogSystem"

var selected_unit: Unit = null
var inspected_unit: Unit = null
var reachable_cells: Array[Vector2i] = []
var attack_targets: Array[Unit] = []
const DIRECTIONS = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

signal unit_selected(unit: Unit, reachable: Array[Vector2i])
signal unit_deselected()
signal ability_targets_shown(targets: Array[Unit])
signal attack_range_shown(unit: Unit)

func select_unit(unit: Unit) -> void:
	if not turn_manager.is_my_turn(unit.team):
		return
	var is_transport_with_cargo = unit is TransportUnit and (unit as TransportUnit).carried_unit != null
	if unit.state == Unit.State.MOVED and not is_transport_with_cargo:
		return
	if unit.is_shade() != game_manager.shade_view_enabled:
		return
	deselect()
	selected_unit = unit
	unit.original_position = unit.grid_position
	if unit.state != Unit.State.MOVED:
		unit.state = Unit.State.SELECTED
		unit.update_visual()
	reachable_cells = movement_system.get_reachable_cells(unit)
	unit_selected.emit(unit, reachable_cells)

func deselect() -> void:
	if selected_unit:
		if selected_unit.state == Unit.State.SELECTED:
			selected_unit.state = Unit.State.IDLE
			selected_unit.update_visual()
		selected_unit = null
	reachable_cells.clear()
	attack_targets.clear()
	unit_deselected.emit()

func inspect_unit_move(unit: Unit) -> void:
	clear_inspection()
	inspected_unit = unit
	reachable_cells = movement_system.get_reachable_cells(unit)
	unit_selected.emit(unit, reachable_cells)

func inspect_unit_attack(unit: Unit) -> void:
	clear_inspection()
	inspected_unit = unit
	attack_range_shown.emit(unit)

func clear_inspection() -> void:
	inspected_unit = null
	reachable_cells.clear()
	unit_deselected.emit()

func show_attack_options(unit: Unit) -> void:
	attack_targets.clear()
	for target in game_manager.all_units:
		if target.visible and combat_system.can_attack(unit, target):
			attack_targets.append(target)

func has_attack_targets(unit: Unit) -> bool:
	for target in game_manager.all_units:
		if target.visible and combat_system.can_attack(unit, target):
			return true
	return false

func _ability_target_matches(def: AbilityData, caster: Unit, unit: Unit) -> bool:
	match def.target_filter:
		AbilityData.TargetFilter.ENEMY: return unit.team != caster.team
		AbilityData.TargetFilter.ALLY: return unit.team == caster.team
		AbilityData.TargetFilter.ANY_UNIT: return true
	return false

func make_ability_context(caster: Unit, def: AbilityData, target: Unit = null, target_pos: Vector2i = Vector2i(-1, -1)) -> AbilityContext:
	var ctx := AbilityContext.new()
	ctx.caster = caster
	ctx.ability = def
	ctx.target = target
	ctx.target_pos = target_pos
	ctx.game_manager = game_manager
	ctx.combat_system = combat_system
	ctx.grid_system = grid_system
	ctx.fog_system = fog_system
	return ctx

## A quién golpearía la habilidad si se usara centrada en esa casilla.
func get_victims_at(caster: Unit, def: AbilityData, tile: Vector2i) -> Array[Unit]:
	return make_ability_context(caster, def, null, tile).find_victims()

func show_ability_options(caster: Unit, ability: String) -> void:
	var targets: Array[Unit] = []
	var def := AbilityRegistry.get_ability(ability)
	if def != null and not def.is_free_tile_ability() and def.targeting != AbilityData.Targeting.DIRECTION:
		for unit in game_manager.all_units:
			if not unit.visible:
				continue
			if not combat_system.can_use_ability_on(caster, def, unit):
				continue
			if _ability_target_matches(def, caster, unit):
				targets.append(unit)
	attack_targets = targets
	ability_targets_shown.emit(targets)

func has_ability_targets(caster: Unit, ability: String) -> bool:
	var def := AbilityRegistry.get_ability(ability)
	if def == null or not combat_system.can_use_ability_now(caster, def):
		return false
	if def.is_empty_tile_ability():
		return not get_valid_ability_tiles(caster, def).is_empty()
	if def.is_free_tile_ability():
		for tile in grid_system.get_tiles_in_range(caster.grid_position, def.get_range(caster), def.use_wrap):
			if not get_victims_at(caster, def, tile).is_empty():
				return true
		return false
	if def.targeting == AbilityData.Targeting.DIRECTION:
		for dir in DIRECTIONS:
			if not get_victims_in_direction(caster, def, dir).is_empty():
				return true
		return false
	for unit in game_manager.all_units:
		if not unit.visible:
			continue
		if not combat_system.can_use_ability_on(caster, def, unit):
			continue
		if _ability_target_matches(def, caster, unit):
			return true
	return false

func get_movement_path_to(destination: Vector2i) -> Array[Vector2i]:
	if not selected_unit:
		return []
	return movement_system.get_movement_path(selected_unit.grid_position, destination, selected_unit)

func calculate_path_cost(path: Array[Vector2i], unit: Unit) -> int:
	var total = 0
	for i in range(1, path.size()):
		var terrain = grid_system.get_terrain_type(path[i])
		total += movement_system._get_movement_cost(unit, terrain)
	return total

func get_attackable_tiles(unit: Unit) -> Array[Vector2i]:
	var seen: Dictionary = {}
	var attackable: Array[Vector2i] = []
	var reachable = movement_system.get_reachable_cells(unit)
	for move_pos in reachable:
		var attack_tiles = grid_system.get_tiles_in_range(move_pos, unit.attack_range, unit.is_shade())
		for tile in attack_tiles:
			var key = tile.x * 10000 + tile.y
			if not seen.has(key):
				seen[key] = true
				attackable.append(tile)
	return attackable

func get_valid_unload_tiles(transport: TransportUnit) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var pos = transport.grid_position + dir
		if not grid_system.is_in_bounds(pos):
			continue
		var unit_at = game_manager.get_unit_at(pos, false)
		if unit_at != null and not unit_at.is_shade() and fog_system.is_visible(pos, transport.team):
			continue
		var terrain = grid_system.get_terrain_type(pos)
		var cost = movement_system._get_movement_cost(transport.carried_unit, terrain)
		if cost < 99:
			tiles.append(pos)
	return tiles

func get_valid_ability_tiles(caster: Unit, def: AbilityData) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	var ctx := make_ability_context(caster, def)
	for pos in grid_system.get_tiles_in_range(caster.grid_position, def.get_range(caster), def.use_wrap):
		if not grid_system.is_in_bounds(pos):
			continue
		if ctx.is_tile_blocked(pos):
			continue
		tiles.append(pos)
	return tiles

## Para habilidades por dirección: dirección -> casillas que cubriría.
func get_direction_tiles(caster: Unit, def: AbilityData) -> Dictionary:
	var result := {}
	for dir in DIRECTIONS:
		var ctx := make_ability_context(caster, def)
		ctx.direction = dir
		result[dir] = ctx.get_area_tiles()
	return result

## A quién golpearía la habilidad en esa dirección.
func get_victims_in_direction(caster: Unit, def: AbilityData, dir: Vector2i) -> Array[Unit]:
	var ctx := make_ability_context(caster, def)
	ctx.direction = dir
	return ctx.find_victims()

## Dirección cuya área contiene la casilla (ZERO si ninguna).
func get_direction_at(caster: Unit, def: AbilityData, tile: Vector2i) -> Vector2i:
	var tiles := get_direction_tiles(caster, def)
	for dir in tiles:
		if tile in tiles[dir]:
			return dir
	return Vector2i.ZERO
