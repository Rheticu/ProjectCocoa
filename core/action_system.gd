class_name ActionSystem
extends Node

@onready var game_manager = $"../GameManager"
@onready var turn_manager = $"../TurnManager"
@onready var movement_system = $"../MovementSystem"
@onready var combat_system = $"../CombatSystem"
@onready var selection_system = $"../SelectionSystem"
@onready var fog_system = $"../FogSystem"
@onready var grid_system = $"../GridSystem"
@onready var multiplayer_manager = $"../MultiplayerManager"
@onready var input_controller = $"../InputController"

signal action_executed(action: BaseAction)
signal action_rejected(reason: String)
signal move_animation_requested(unit: Unit, path: Array[Vector2i], is_remote: bool)
signal move_confirmed(unit: Unit)
signal ambush_triggered(moving_unit: Unit, hidden_unit: Unit, tile: Vector2i, from_unload: bool)

var _is_executing: bool = false
var _executing_remote: bool = false

func is_executing() -> bool:
	return _is_executing

func queue_action(action: BaseAction) -> void:
	if game_manager.is_game_over:
		action_rejected.emit("La partida terminó")
		return
	if _is_executing:
		action_rejected.emit("Acción en curso")
		return
	if not _validate(action):
		return
	await _execute(action)
	if not _executing_remote and multiplayer_manager.is_network_connected:
		if action.type != BaseAction.Type.MOVE:
			var dict = multiplayer_manager.serialize_action(action)
			multiplayer_manager.send_action(dict)

func _validate(action: BaseAction) -> bool:
	if not turn_manager.is_my_turn(action.team):
		action_rejected.emit("No es tu turno")
		return false
	match action.type:
		BaseAction.Type.MOVE:     return _validate_move(action as MoveAction)
		BaseAction.Type.ATTACK:   return _validate_attack(action as AttackAction)
		BaseAction.Type.ABILITY:  return _validate_ability(action as AbilityAction)
		BaseAction.Type.CAPTURE:  return _validate_capture(action as CaptureAction)
		BaseAction.Type.PRODUCE:  return _validate_produce(action as ProduceAction)
		BaseAction.Type.END_TURN: return true
		BaseAction.Type.LOAD:   return _validate_load(action as LoadAction)
		BaseAction.Type.UNLOAD: return _validate_unload(action as UnloadAction)
	return false

func _validate_move(action: MoveAction) -> bool:
	if action.actor.state == Unit.State.MOVED or action.actor.state == Unit.State.IDLE:
		action_rejected.emit("Unidad ya se movió")
		return false
	if action.path.is_empty():
		action_rejected.emit("Path vacío")
		return false
	var destination = action.path.back()
	var reachable = movement_system.get_reachable_cells(action.actor)
	if destination not in reachable:
		action_rejected.emit("Destino no alcanzable")
		return false
	# Verificar que el tile final esté libre
	if not movement_system.is_position_free(destination, action.actor, true):
		action_rejected.emit("Casilla ocupada")
		return false
	return true

func _validate_attack(action: AttackAction) -> bool:
	if not combat_system.can_attack(action.actor, action.target):
		action_rejected.emit("No puede atacar")
		return false
	return true


func _validate_capture(action: CaptureAction) -> bool:
	if action.building.team == action.team:
		action_rejected.emit("Ya es tuyo")
		return false
	if action.actor.unit_type not in ["Sword", "Archer", "Spear"]:
		action_rejected.emit("Esta unidad no puede capturar")
		return false
	var dest: Vector2i = action.move_path.back() if not action.move_path.is_empty() else action.actor.grid_position
	if dest != action.building.building_position:
		action_rejected.emit("La unidad no está sobre el edificio")
		return false
	return true

func _validate_produce(action: ProduceAction) -> bool:
	if game_manager.get_funds(action.team) < action.cost:
		action_rejected.emit("Fondos insuficientes")
		return false
	return true

func _execute(action: BaseAction) -> void:
	_is_executing = true
	match action.type:
		BaseAction.Type.MOVE:     await _execute_move(action as MoveAction)
		BaseAction.Type.ATTACK:   await _execute_attack(action as AttackAction)
		BaseAction.Type.ABILITY:  await _execute_ability(action as AbilityAction)
		BaseAction.Type.CAPTURE: await _execute_capture(action as CaptureAction)
		BaseAction.Type.PRODUCE:  _execute_produce(action as ProduceAction)
		BaseAction.Type.END_TURN: _execute_end_turn(action as EndTurnAction)
		BaseAction.Type.LOAD:   _execute_load(action as LoadAction)
		BaseAction.Type.UNLOAD: await _execute_unload(action as UnloadAction)
	_is_executing = false
	action_executed.emit(action)
	if action.type != BaseAction.Type.MOVE:
		var _viewing_team = game_manager.local_player_id if game_manager.local_player_id > 0 else 1
		fog_system.recalculate(_viewing_team)

func _execute_move(action: MoveAction) -> void:
	if action.path.is_empty():
		return
	move_animation_requested.emit(action.actor, action.path, _executing_remote)
	await move_confirmed
	if is_instance_valid(action.actor) and action.actor.state != Unit.State.MOVED and not action.path.is_empty():
		action.actor.grid_position = action.path.back()
		if action.actor is TransportUnit:
			(action.actor as TransportUnit).update_carried_unit_position()

func confirm_move(unit: Unit, path: Array[Vector2i]) -> void:
	if multiplayer_manager.is_network_connected:
		var action = MoveAction.new(unit, path)
		var dict = multiplayer_manager.serialize_action(action)
		multiplayer_manager.send_action(dict)

func _execute_attack(action: AttackAction) -> void:
	if not action.move_path.is_empty():
		var destination = action.move_path.back()
		if action.actor.grid_position != destination:
			var move = MoveAction.new(action.actor, action.move_path)
			await _execute_move(move)
	combat_system.execute_attack(action.actor, action.target)

func _execute_ability(action: AbilityAction) -> void:
	if not action.move_path.is_empty():
		var destination = action.move_path.back()
		if action.actor.grid_position != destination:
			var move = MoveAction.new(action.actor, action.move_path)
			await _execute_move(move)
	var def := AbilityRegistry.get_ability(action.ability)
	if def == null:
		push_error("Habilidad desconocida: %s" % action.ability)
		return
	_execute_ability_data(action, def)

func _execute_ability_data(action: AbilityAction, def: AbilityData) -> void:
	var ctx := _make_context(action, def)

	# Casilla "vacía" que en realidad ocultaba a un enemigo: emboscada.
	if not action.victims_resolved and def.is_empty_tile_ability():
		var found = ctx.find_hidden_blocker(action.target_pos)
		action.ambush_id = found.unit_id if found != null else -1
	if action.ambush_id != -1:
		var hidden_unit = game_manager.get_unit_by_id(action.ambush_id)
		if hidden_unit != null:
			_trigger_ability_ambush(action.actor, hidden_unit, action.target_pos)
		return

	var shade := action.actor as Shade
	if shade != null:
		shade.mana -= def.mana_cost

	for effect in def.effects:
		if effect.needs_new_unit_id():
			if not _executing_remote:
				action.new_unit_id = _generate_unit_id()
			ctx.extra["new_unit_id"] = action.new_unit_id
			break

	if action.victims_resolved:
		for id in action.victim_ids:
			var victim = game_manager.get_unit_by_id(id)
			if victim != null:
				ctx.victims.append(victim)
	else:
		ctx.victims = ctx.find_victims()
		action.victim_ids.clear()
		for victim in ctx.victims:
			action.victim_ids.append(victim.unit_id)
		action.victims_resolved = true

	for effect in def.effects:
		effect.apply(ctx)

	game_manager._recalculate_all_auras()

	action.actor.state = Unit.State.MOVED
	action.actor.update_visual()
	if is_instance_valid(action.target):
		action.target.update_visual()

func _trigger_ability_ambush(actor: Unit, hidden_unit: Unit, tile: Vector2i) -> void:
	hidden_unit.visible = true
	hidden_unit.update_visual()
	actor.state = Unit.State.MOVED
	actor.update_visual()
	ambush_triggered.emit(actor, hidden_unit, tile, true)

func _execute_capture(action: CaptureAction) -> void:
	if not action.move_path.is_empty():
		var destination = action.move_path.back()
		if action.actor.grid_position != destination:
			var move = MoveAction.new(action.actor, action.move_path)
			await _execute_move(move)
	action.building.capture(int(action.actor.health / 10.0), action.team, action.actor)
	action.actor.state = Unit.State.MOVED
	action.actor.update_visual()

func _execute_produce(action: ProduceAction) -> void:
	game_manager.deduct_funds(action.team, action.cost)
	var unit_scene
	if action.unit_data.unit_type == "Drone":
		unit_scene = load("res://scenes/units/Drone.tscn")
	elif action.unit_data.unit_type == "Transport":
		unit_scene = load("res://scenes/units/Transport.tscn")
	elif action.unit_data.is_shade:
		unit_scene = load("res://scenes/units/Shade.tscn")
	else:
		unit_scene = load("res://scenes/units/Unit.tscn")
	var unit = unit_scene.instantiate()
	unit.data = action.unit_data
	unit.team = action.team
	unit.unit_id = action.unit_id
	unit.grid_position = action.building.building_position
	unit.state = Unit.State.MOVED
	game_manager.current_map.get_node("Units").add_child(unit)
	game_manager.register_unit(unit)

func _execute_end_turn(action: EndTurnAction) -> void:
	turn_manager.end_turn(action.team)

func check_ambush_at(moving_unit: Unit, tile: Vector2i, previous_tile: Vector2i) -> bool:
	for unit in game_manager.all_units:
		if unit.team == moving_unit.team:
			continue
		if unit.grid_position != tile:
			continue
		if unit.is_shade() != moving_unit.is_shade():
			continue
		# Visibilidad REAL del equipo que se mueve, según la capa del ambush.
		# No usar unit.visible: ese campo depende de la cámara del jugador local.
		var seen: bool
		if moving_unit.is_shade():
			seen = fog_system.is_shade_visible(tile, moving_unit.team)
		else:
			seen = fog_system.is_visible(tile, moving_unit.team)
		if seen:
			continue
		unit.visible = true
		unit.update_visual()
		moving_unit.state = Unit.State.MOVED
		moving_unit.grid_position = previous_tile
		moving_unit.update_visual()
		if moving_unit is TransportUnit:
			var transport = moving_unit as TransportUnit
			transport.ambushed = true
			input_controller._pending_move_path.clear()
			if transport.carried_unit:
				transport.carried_unit.grid_position = previous_tile
				transport.carried_unit.update_visual()
		ambush_triggered.emit(moving_unit, unit, tile, false)
		return true
	return false

func execute_remote(action: BaseAction) -> void:
	if game_manager.is_game_over:
		return
	_executing_remote = true
	await _execute(action)
	_executing_remote = false
	var viewing_team = game_manager.local_player_id if game_manager.local_player_id > 0 else 1
	fog_system.recalculate(viewing_team)

func _validate_load(action: LoadAction) -> bool:
	if not action.transport.can_load(action.actor):
		action_rejected.emit("No se puede cargar")
		return false
	return true

func _validate_unload(action: UnloadAction) -> bool:
	var transport = action.actor as TransportUnit
	if not transport or not transport.carried_unit:
		action_rejected.emit("No hay unidad que descargar")
		return false
	if action.unload_tile not in selection_system.get_valid_unload_tiles(transport):
		action_rejected.emit("Tile inválido para descargar")
		return false
	return true

func _execute_load(action: LoadAction) -> void:
	action.transport.load_unit(action.actor)
	fog_system.recalculate(game_manager.local_player_id)

func _execute_unload(action: UnloadAction) -> void:
	var transport = action.actor as TransportUnit
	if not transport:
		return

	if transport.ambushed:
		return

	if not action.move_path.is_empty():
		var destination = action.move_path.back()
		if transport.grid_position != destination:
			var move = MoveAction.new(transport, action.move_path)
			await _execute_move(move)
			if transport.ambushed:
				return

	var enemy_in_tile = null
	for unit in game_manager.all_units:
		if unit.team == transport.team:
			continue
		if unit.grid_position != action.unload_tile:
			continue
		if unit.is_shade() == transport.carried_unit.is_shade() and not fog_system.is_visible(action.unload_tile, transport.team):
			enemy_in_tile = unit
			break

	if enemy_in_tile:
		enemy_in_tile.visible = true
		enemy_in_tile.update_visual()
		transport.state = Unit.State.MOVED
		transport.update_visual()
		transport.ambushed = true
		ambush_triggered.emit(transport.carried_unit, enemy_in_tile, action.unload_tile, true)
		return

	transport.unload_unit(action.unload_tile)

	transport.state = Unit.State.MOVED
	transport.update_visual()

func _generate_unit_id() -> int:
	var id := randi_range(1, 999999)
	while game_manager.get_unit_by_id(id) != null:
		id = randi_range(1, 999999)
	return id

func _validate_ability(action: AbilityAction) -> bool:
	var caster := action.actor
	var def := AbilityRegistry.get_ability(action.ability)
	if def == null:
		action_rejected.emit("Habilidad desconocida: %s" % action.ability)
		return false
	var shade := caster as Shade
	if def.mana_cost > 0 and (shade == null or shade.mana < def.mana_cost):
		action_rejected.emit("Maná insuficiente")
		return false
	if caster.health < def.min_caster_health:
		action_rejected.emit("Vida insuficiente")
		return false
	if not def.can_use_after_move:
		var moving: bool = not action.move_path.is_empty() and action.move_path.back() != caster.grid_position
		if moving or caster.grid_position != caster.original_position:
			action_rejected.emit("%s no se puede usar después de moverse" % def.display_name)
			return false
	if def.targeting == AbilityData.Targeting.DIRECTION:
		return _validate_direction_target(action, caster, def)
	if def.target_filter == AbilityData.TargetFilter.EMPTY_TILE \
			or (def.targeting == AbilityData.Targeting.TILE and not def.target_needs_unit):
		return _validate_tile_target(action, caster, def)
	if not combat_system.can_use_ability_on(caster, def, action.target):
		action_rejected.emit("No puede usar habilidad")
		return false
	return true

## Validación de habilidades que apuntan a una casilla (vacía o con lo que haya).
func _validate_tile_target(action: AbilityAction, caster: Unit, def: AbilityData) -> bool:
	if caster.state == Unit.State.MOVED:
		action_rejected.emit("Unidad ya actuó")
		return false
	var pos: Vector2i = action.target_pos
	if not grid_system.is_in_bounds(pos):
		action_rejected.emit("Casilla fuera del mapa")
		return false
	var origin: Vector2i = caster.grid_position
	if not action.move_path.is_empty():
		origin = action.move_path.back()
	if grid_system.manhattan_distance(origin, pos, def.use_wrap) > def.get_range(caster):
		action_rejected.emit("Casilla fuera de rango")
		return false
	if def.is_empty_tile_ability() and _make_context(action, def).is_tile_blocked(pos):
		action_rejected.emit("Casilla ocupada")
		return false
	return true

func _make_context(action: AbilityAction, def: AbilityData) -> AbilityContext:
	var ctx := AbilityContext.new()
	ctx.caster = action.actor
	ctx.ability = def
	ctx.target = action.target
	ctx.target_pos = action.target_pos
	ctx.direction = action.direction
	ctx.game_manager = game_manager
	ctx.combat_system = combat_system
	ctx.grid_system = grid_system
	ctx.fog_system = fog_system
	return ctx

func _validate_direction_target(action: AbilityAction, caster: Unit, def: AbilityData) -> bool:
	if caster.state == Unit.State.MOVED:
		action_rejected.emit("Unidad ya actuó")
		return false
	if action.direction not in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		action_rejected.emit("Dirección inválida")
		return false
	if _make_context(action, def).find_victims().is_empty():
		action_rejected.emit("Sin objetivos")
		return false
	return true
