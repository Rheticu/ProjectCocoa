class_name AIController
extends Node

@onready var game_manager = $"../GameManager"
@onready var turn_manager = $"../TurnManager"
@onready var action_system = $"../ActionSystem"
@onready var grid_system = $"../GridSystem"
@onready var movement_system = $"../MovementSystem"
@onready var fog_system = $"../FogSystem"
@onready var combat_system = $"../CombatSystem"

var is_thinking: bool = false
const PRODUCIBLE_TYPES: Array[String] = ["Sword", "Archer", "Spear", "Cannon"]
const UPGRADE_WEIGHT_EXP: float = 0.5
const MAX_AI_SHADES: int = 5
const PRODUCER_TILE_PENALTY: float = 400.0
const MIN_BUFF_SCORE: float = 300.0
const MIN_SHIELD_SCORE: float = 100.0
const MIN_MUDDLE_SCORE: float = 300.0
const MIN_MARK_SCORE: float = 200.0
const ENGAGE_RADIUS: int = 8
const HQ_ALERT_MARGIN: int = 2     # un enemigo a (movimiento + 2) casillas del HQ es amenaza
const HQ_DEFEND_RADIUS: int = 10   # solo responden unidades libres a esta distancia del HQ
const SPECIAL_BY_TYPE: Dictionary = {"Sword": "THRUST", "Spear": "BASH", "Archer": "VOLLEY"}
const SPECIAL_MIN_MATCHUP: float = -0.5
const MIN_SPECIAL_SCORE: float = 150.0
const AI_GROUND_TYPES: Array[String] = ["Sword", "Archer", "Spear", "Cannon", "Dragon"]
const MAX_AI_DRONES: int = 6
const DIVIDE_MIN_HP: int = 80

var team: int:
	get: return game_manager.ai_team

func _ready() -> void:
	turn_manager.turn_started.connect(_on_turn_started)

func _on_turn_started(started_team: int) -> void:
	if not game_manager.is_single_player:
		return
	if started_team != game_manager.ai_team:
		return
	_play_turn()

func _play_turn() -> void:
	is_thinking = true
	await get_tree().create_timer(0.5).timeout
	print("═══ IA turno %d | fondos: %d | unidades: %d | shades: %d ═══" % [turn_manager.turn_number, game_manager.get_funds(team), _get_ai_units().size(), _get_ai_shades().size()])
	await _move_shades(false)
	await _move_units()
	await _move_shades(true)
	await _produce_units()
	print("═══ IA termina turno ═══")
	await _end_turn()
	is_thinking = false

func _end_turn() -> void:
	await action_system.execute_remote(EndTurnAction.new(game_manager.ai_team))

func _produce_units() -> void:
	var plan = _plan_production()
	for entry in plan:
		var building: Building = entry["building"]
		var unit_data: UnitData = entry["choice"]
		var label: String = unit_data.unit_type
		if unit_data.is_shade:
			label += " " + unit_data.shade_element
		print("  Produce: %s en %s (costo %d)" % [label, building.building_position, unit_data.cost])
		await action_system.execute_remote(ProduceAction.new(building, unit_data, unit_data.cost, team))
		await get_tree().create_timer(0.2).timeout

func _is_tile_occupied(pos: Vector2i) -> bool:
	return game_manager.get_unit_at(pos, false) != null or game_manager.get_unit_at(pos, true) != null

func _plan_production() -> Array[Dictionary]:
	var funds: int = game_manager.get_funds(team)
	var candidates: Array[Dictionary] = []
	for b in game_manager.all_buildings:
		if b.team != team or not b.can_produce:
			continue
		if _is_tile_occupied(b.building_position):
			print("  Skip: %s en %s está ocupado" % [b.building_type, b.building_position])
			continue
		var options = _get_building_options(b)
		if options.is_empty():
			print("  Skip: %s en %s no tiene opciones que la IA sepa usar" % [b.building_type, b.building_position])
			continue
		candidates.append({"building": b, "options": options, "choice": options[0]})

	# Fase 1: cubrir la mayor cantidad de edificios, los más baratos primero
	candidates.sort_custom(func(a, c): return a["choice"].cost < c["choice"].cost)
	var plan: Array[Dictionary] = []
	var spent := 0
	for c in candidates:
		var cost: int = c["choice"].cost
		if spent + cost <= funds:
			plan.append(c)
			spent += cost
		else:
			print("  Skip: %s en %s sin fondos (cuesta %d, quedan %d)" % [c["building"].building_type, c["building"].building_position, cost, funds - spent])

	# Fase 2: el dinero sobrante mejora las unidades
	var leftover: int = funds - spent
	plan.shuffle()
	for entry in plan:
		var base_cost: int = entry["choice"].cost
		var affordable: Array[UnitData] = []
		for ud in entry["options"]:
			if ud.cost - base_cost <= leftover:
				affordable.append(ud)
		var pick: UnitData
		var real_shades: Array[UnitData] = []
		for ud in affordable:
			if ud.is_shade and ud.unit_type != "Drone":
				real_shades.append(ud)
		if not real_shades.is_empty():
			# Si alcanza para un Shade de verdad, se prefiere sobre el Drone
			pick = _pick_best_shade(real_shades)
		else:
			pick = _pick_weighted_by_cost(affordable)
		leftover -= pick.cost - base_cost
		entry["choice"] = pick

	print("  Plan: %d unidades, gasto %d de %d" % [plan.size(), funds - leftover, funds])
	return plan

# Opciones que la IA sabe usar en este edificio, de menor a mayor costo
func _get_building_options(building: Building) -> Array[UnitData]:
	var shade_count = _count_ai_shades()
	var options: Array[UnitData] = []
	for ud in building.data.producible_units:
		if ud.is_shade:
			if ud.unit_type == "Drone":
				options.append(ud)
			elif shade_count < MAX_AI_SHADES:
				options.append(ud)
		elif ud.unit_type in PRODUCIBLE_TYPES:
			options.append(ud)
	options.sort_custom(func(a, b): return a.cost < b.cost)
	return options

func _get_ai_units() -> Array[Unit]:
	var result: Array[Unit] = []
	for u in game_manager.all_units:
		if u.team == team and not u.is_shade() and not u.is_loaded and u.unit_type in AI_GROUND_TYPES:
			result.append(u)
	return result

# Casilla libre para un mover. No usamos movement_system.is_position_free()
# porque ignora unidades con visible = false, y las unidades de la IA
# quedan ocultas por tu niebla.
func _is_tile_free_for(unit: Unit, pos: Vector2i) -> bool:
	for u in game_manager.all_units:
		if u != unit and u.grid_position == pos and u.is_shade() == unit.is_shade() and not u.is_loaded:
			return false
	return true

func _get_target_position(unit: Unit, claimed: Dictionary) -> Vector2i:
	var best_pos := Vector2i(-1, -1)
	var best_dist := 999999
	for building in game_manager.all_buildings:
		if building.team == team:
			continue
		if claimed.has(building.building_position) and claimed[building.building_position] != unit:
			continue
		var d = grid_system.manhattan_distance(unit.grid_position, building.building_position)
		if d < best_dist:
			best_dist = d
			best_pos = building.building_position
	if best_pos == Vector2i(-1, -1):
		return _get_enemy_hq_position()
	return best_pos

func _get_enemy_hq_position() -> Vector2i:
	for building in game_manager.all_buildings:
		if building.building_type == "HQ" and building.team != team:
			return building.building_position
	return Vector2i(-1, -1)

func _dist_to_nearest_target(unit: Unit) -> int:
	var target = _get_target_position(unit, {})
	if target == Vector2i(-1, -1):
		return 999999
	return grid_system.manhattan_distance(unit.grid_position, target)

func _move_toward(unit: Unit, target: Vector2i) -> void:
	var use_wrap := unit.is_shade()
	var start: Vector2i = unit.grid_position
	var best_tile: Vector2i = start
	var best_dist: int = grid_system.manhattan_distance(start, target, use_wrap)
	if _is_own_producer_tile(start):
		best_dist += 1
	for tile in movement_system.get_reachable_cells(unit):
		if not _is_tile_free_for(unit, tile):
			continue
		var d = grid_system.manhattan_distance(tile, target, use_wrap)
		if _is_own_producer_tile(tile):
			d += 1
		if d < best_dist:
			best_dist = d
			best_tile = tile
	if best_tile == start:
		print("  %s %s: se queda en %s (objetivo %s, dist %d)" % [unit.unit_type, unit.unit_id, start, target, best_dist])
		return
	var path = movement_system.get_movement_path(start, best_tile, unit)
	if path.is_empty():
		print("  %s %s: sin ruta de %s a %s" % [unit.unit_type, unit.unit_id, start, best_tile])
		return
	print("  %s %s: %s -> %s (objetivo %s)" % [unit.unit_type, unit.unit_id, start, best_tile, target])
	await action_system.execute_remote(MoveAction.new(unit, path))

func _move_units() -> void:
	var units = _get_ai_units()
	# building_position -> Unit que lo tiene reservado
	var claimed: Dictionary = {}
	for unit in units:
		var building_here = game_manager.get_building_at(unit.grid_position)
		if building_here and building_here.team != team:
			claimed[building_here.building_position] = unit
	units.sort_custom(func(a, b): return _dist_to_nearest_target(a) < _dist_to_nearest_target(b))
	var hq := _get_own_hq_position()
	var hq_threat: Unit = _get_hq_threat()
	var squatter: Unit = _get_hq_squatter()
	if hq_threat != null:
		print("  ¡ALERTA HQ! %s %s en %s" % [hq_threat.unit_type, hq_threat.unit_id, hq_threat.grid_position])
	for unit in units:
		if game_manager.is_game_over:
			return
		if not is_instance_valid(unit):
			continue
		if unit.state == Unit.State.MOVED:
			continue
		if unit.unit_type == "Cannon":
			await _play_cannon(unit, squatter)
			await get_tree().create_timer(0.15).timeout
			continue
		# Unidades sobre un edificio ajeno siguen capturando
		if claimed.has(unit.grid_position) and claimed[unit.grid_position] == unit:
			await _try_capture(unit)
			await get_tree().create_timer(0.15).timeout
			continue
		# Un enemigo sobre nuestro HQ se ataca aunque el trato sea malo
		if is_instance_valid(squatter) and await _try_attack(unit, squatter):
			await get_tree().create_timer(0.15).timeout
			continue
		# Si puede atacar con ganancia, ataca
		if await _try_attack(unit):
			await get_tree().create_timer(0.15).timeout
			continue
		# Defensa del HQ: las unidades libres cercanas van hacia la amenaza
		var target := Vector2i(-1, -1)
		if is_instance_valid(hq_threat) and grid_system.manhattan_distance(unit.grid_position, hq) <= HQ_DEFEND_RADIUS:
			target = hq_threat.grid_position
		if target == Vector2i(-1, -1):
			target = _get_engage_target(unit)
		if target == Vector2i(-1, -1):
			target = _get_target_position(unit, claimed)
			if target == Vector2i(-1, -1):
				continue
			claimed[target] = unit
		await _move_toward(unit, target)
		await _try_capture(unit)
		await get_tree().create_timer(0.15).timeout

func _try_capture(unit: Unit) -> void:
	if not is_instance_valid(unit):
		return
	var building = game_manager.get_building_at(unit.grid_position)
	if building == null or building.team == team:
		return
	await action_system.execute_remote(CaptureAction.new(unit, building))
	if is_instance_valid(building):
		print("  %s %s: captura %s en %s (equipo dueño: %d, puntos restantes: %d)" % [
			unit.unit_type, unit.unit_id, building.building_type,
			building.building_position, building.team, building.capture_points])

func _get_visible_enemies(shade_layer: bool = false) -> Array[Unit]:
	var result: Array[Unit] = []
	for u in game_manager.all_units:
		if u.team == team or u.is_loaded or u.is_shade() != shade_layer:
			continue
		var seen: bool
		if shade_layer:
			seen = fog_system.is_shade_visible(u.grid_position, team)
		else:
			seen = fog_system.is_visible(u.grid_position, team)
		if seen:
			result.append(u)
	return result

func _score_attack(unit: Unit, target: Unit, from_tile: Vector2i) -> float:
	var use_wrap := unit.is_shade()
	var dmg: int = combat_system.calculate_damage(unit, target)
	if dmg <= 0:
		return -1.0
	var remaining: int = target.health - dmg
	var counter: int = 0
	if remaining > 0 and grid_system.manhattan_distance(from_tile, target.grid_position, use_wrap) <= target.attack_range:
		counter = combat_system.calculate_damage_with_hp(target, unit, remaining)
	var target_cost: float = float(target.data.cost) if target.data else 1000.0
	var own_cost: float = float(unit.data.cost) if unit.data else 1000.0
	var score: float = (dmg / 100.0) * target_cost - (counter / 100.0) * own_cost
	if remaining <= 0:
		score += target_cost * 0.3
	if score <= 0.0:
		return -1.0
	if not unit.is_shade():
		score += combat_system._get_defense_bonus(grid_system.get_terrain_type(from_tile)) * 40.0
	return score

func _find_best_attack(unit: Unit) -> Dictionary:
	var use_wrap := unit.is_shade()
	var enemies = _get_visible_enemies(use_wrap)
	if enemies.is_empty():
		return {}
	var best: Dictionary = {}
	var best_score := -INF
	for tile in _attack_tiles_for(unit):
		if not _is_tile_free_for(unit, tile):
			continue
		for enemy in enemies:
			if grid_system.manhattan_distance(tile, enemy.grid_position, use_wrap) > unit.attack_range:
				continue
			var raw = _score_attack(unit, enemy, tile)
			if raw <= 0.0:
				continue
			var adjusted: float = raw
			if _is_own_producer_tile(tile):
				adjusted -= PRODUCER_TILE_PENALTY
			if adjusted > best_score:
				best_score = adjusted
				best = {"tile": tile, "target": enemy, "score": raw}
	return best

func _try_attack(unit: Unit, forced_target: Unit = null) -> bool:
	var best: Dictionary
	if forced_target != null:
		best = _find_forced_attack(unit, forced_target)
	else:
		best = _find_best_attack(unit)
		var special: Dictionary = _find_best_special(unit)
		if not special.is_empty() and (best.is_empty() or special["score"] > best["score"]):
			return await _execute_special(unit, special)
	if best.is_empty():
		return false
	var tile: Vector2i = best["tile"]
	var target: Unit = best["target"]
	var path: Array[Vector2i] = []
	if tile != unit.grid_position:
		path = movement_system.get_movement_path(unit.grid_position, tile, unit)
		if path.is_empty():
			return false
	var target_type: String = target.unit_type
	var target_id: int = target.unit_id
	var tag := " [DEFENSA HQ]" if forced_target != null else ""
	print("  %s %s: ataca a %s %s desde %s (score %.0f)%s" % [unit.unit_type, unit.unit_id, target_type, target_id, tile, best["score"], tag])
	if not path.is_empty():
		await action_system.execute_remote(MoveAction.new(unit, path))
		# Si una emboscada lo interrumpió, no ataca desde la casilla equivocada
		if not is_instance_valid(unit) or unit.grid_position != tile:
			print("    movimiento interrumpido")
			return true
	if not is_instance_valid(target):
		return true
	await action_system.execute_remote(AttackAction.new(unit, target))
	await get_tree().create_timer(0.5).timeout
	if is_instance_valid(target):
		print("    %s %s queda con %d HP" % [target_type, target_id, target.health])
	else:
		print("    %s %s destruido" % [target_type, target_id])
	return true

func _count_ai_shades() -> int:
	var n := 0
	for u in game_manager.all_units:
		if u.team == team and u.is_shade() and u.unit_type == "Shade":
			n += 1
	return n

func _get_known_enemy_shade_types() -> Array[String]:
	var types: Array[String] = []
	for u in game_manager.all_units:
		if u.team != team and u.is_shade() and u.unit_type == "Shade":
			if fog_system.is_shade_visible(u.grid_position, team):
				types.append(u.get_effective_type())
	return types

func _score_shade_option(unit_data: UnitData, enemy_types: Array[String]) -> float:
	var my_type := "Shade_" + unit_data.shade_element
	var score := 0.0
	for et in enemy_types:
		score += combat_system._get_type_multiplier(my_type, et)
		score -= combat_system._get_type_multiplier(et, my_type)
	return score

func _pick_best_shade(options: Array[UnitData]) -> UnitData:
	var enemy_types = _get_known_enemy_shade_types()
	var best_score := -999999.0
	var best: Array[UnitData] = []
	for o in options:
		var s = _score_shade_option(o, enemy_types)
		if s > best_score + 0.001:
			best_score = s
			best.clear()
			best.append(o)
		elif absf(s - best_score) <= 0.001:
			best.append(o)
	return best.pick_random()

func _get_ai_shades() -> Array[Unit]:
	var result: Array[Unit] = []
	for u in game_manager.all_units:
		if u.team == team and u.is_shade() and not u.is_loaded:
			result.append(u)
	return result

func _get_shade_target(unit: Unit) -> Vector2i:
	var best_pos := Vector2i(-1, -1)
	var best_dist := 999999

	# 1) Shade enemigo visible con matchup favorable o neutral
	for enemy in _get_visible_enemies(true):
		if _matchup(unit, enemy) < 0.0:
			continue
		var d = grid_system.manhattan_distance(unit.grid_position, enemy.grid_position, true)
		if d < best_dist:
			best_dist = d
			best_pos = enemy.grid_position
	if best_pos != Vector2i(-1, -1):
		return best_pos

	# 2) Apoyo: unidad terrestre aliada más cercana
	for ally in _get_ai_units():
		var d = grid_system.manhattan_distance(unit.grid_position, ally.grid_position, true)
		if d < best_dist:
			best_dist = d
			best_pos = ally.grid_position
	if best_pos != Vector2i(-1, -1):
		return best_pos

	# 3) HQ enemigo
	return _get_enemy_hq_position()

func _move_shades(late: bool = false) -> void:
	for unit in _get_ai_shades():
		if game_manager.is_game_over:
			return
		if not is_instance_valid(unit):
			continue
		var shade := unit as Shade
		# Los METAL actúan en la fase tardía, cuando las terrestres ya se movieron
		if (shade.shade_element == "METAL") != late:
			continue
		print("  [%s %s] elemento %s, mana %d" % [shade.unit_type, shade.unit_id, shade.shade_element, shade.mana])
		if await _try_ability(unit):
			await get_tree().create_timer(0.15).timeout
			continue
		if await _try_attack(unit):
			await get_tree().create_timer(0.15).timeout
			continue
		var target = _get_shade_target(unit)
		if target == Vector2i(-1, -1):
			continue
		var pos_before: Vector2i = unit.grid_position
		await _move_toward(unit, target)
		if not is_instance_valid(unit):
			continue
		# Si un ambush lo devolvió o lo dejó en MOVED, no dividas
		if unit.state == Unit.State.MOVED or unit.grid_position == pos_before:
			await get_tree().create_timer(0.15).timeout
			continue
		if unit.unit_type == "Drone":
			await _try_divide(unit, target)
		await get_tree().create_timer(0.15).timeout

func _get_ability_enemy_targets() -> Array[Unit]:
	var result: Array[Unit] = []
	result.append_array(_get_visible_enemies(false))
	result.append_array(_get_visible_enemies(true))
	return result

func _scorch_damage(shade: Shade, target: Unit) -> int:
	var def := AbilityRegistry.get_ability("SCORCH")
	if def == null:
		return 0
	var element_active: bool = GameManager.Element.keys()[game_manager.current_element] == shade.shade_element
	for effect in def.effects:
		var dmg := effect.preview_damage(shade, target, element_active, combat_system)
		if dmg >= 0:
			return dmg
	return 0
func _find_best_scorch(shade: Shade) -> Dictionary:
	var targets = _get_ability_enemy_targets()
	if targets.is_empty():
		return {}
	var fire_turn: bool = game_manager.current_element == GameManager.Element.FIRE
	var tiles = movement_system.get_reachable_cells(shade)
	if not tiles.has(shade.grid_position):
		tiles.append(shade.grid_position)
	var best: Dictionary = {}
	var best_score := 0.0
	for tile in tiles:
		if not _is_tile_free_for(shade, tile):
			continue
		for t in targets:
			var dist = grid_system.manhattan_distance(tile, t.grid_position, true)
			if dist > shade.ability_range:
				continue
			var dmg = _scorch_damage(shade, t)
			if dmg <= 0:
				continue
			var kills: bool = dmg >= t.health
			if not (fire_turn or kills or dmg >= 15):
				continue
			var cost: float = float(t.data.cost) if t.data else 1000.0
			var s: float = (dmg / 100.0) * cost
			if kills:
				s += cost * 0.3
			s += dist  # desempate: preferir quedar lejos
			if s > best_score:
				best_score = s
				best = {"tile": tile, "target": t, "score": s, "dmg": dmg}
	return best

func _try_scorch(shade: Shade) -> bool:
	var best = _find_best_scorch(shade)
	if best.is_empty():
		return false
	var tile: Vector2i = best["tile"]
	var target: Unit = best["target"]
	if tile != shade.grid_position:
		var path = movement_system.get_movement_path(shade.grid_position, tile, shade)
		if path.is_empty():
			return false
		await action_system.execute_remote(MoveAction.new(shade, path))
		if not is_instance_valid(shade) or shade.grid_position != tile:
			print("    movimiento interrumpido")
			return true
	if not is_instance_valid(target):
		return true
	var t_type: String = target.unit_type
	var t_id: int = target.unit_id
	print("  Shade FIRE %s: SCORCH a %s %s desde %s (daño estimado %d, mana %d)" % [shade.unit_id, t_type, t_id, tile, best["dmg"], shade.mana])
	await action_system.execute_remote(AbilityAction.new(shade, "SCORCH", target))
	await get_tree().create_timer(0.5).timeout
	if is_instance_valid(target):
		print("    %s %s queda con %d HP" % [t_type, t_id, target.health])
	else:
		print("    %s %s destruido" % [t_type, t_id])
	return true

func _try_ability(unit: Unit) -> bool:
	var shade := unit as Shade
	if shade == null or shade.unit_type != "Shade" or shade.mana < 2:
		return false
	match shade.shade_element:
		"FIRE":
			return await _try_scorch(shade)
		"WOOD":
			if await _try_summon(shade):
				return true
			return await _try_buff(shade, "BOOST")
		"METAL":
			return await _try_buff(shade, "SHIELD")
		"EARTH":
			return await _try_buff(shade, "MUDDLE")
		"WATER":
			return await _try_buff(shade, "MARK")
	return false

func _is_own_producer_tile(pos: Vector2i) -> bool:
	var b = game_manager.get_building_at(pos)
	return b != null and b.team == team and b.can_produce

# Positivo = yo le pego más fuerte que él a mí
func _matchup(mine: Unit, enemy: Unit) -> float:
	var a: float = combat_system._get_type_multiplier(mine.get_effective_type(), enemy.get_effective_type())
	var b: float = combat_system._get_type_multiplier(enemy.get_effective_type(), mine.get_effective_type())
	return a - b

func _get_buff_candidates(shade: Shade, ability: String) -> Array[Unit]:
	var result: Array[Unit] = []
	if ability == "MUDDLE" or ability == "MARK":
		for e in _get_ability_enemy_targets():
			if ability == "MUDDLE" and e.get_attack_multiplier() < 1.0:
				continue
			if ability == "MARK" and e.is_revealed_to_enemies():
				continue
			result.append(e)
		return result
	for u in game_manager.all_units:
		if u.team != team or u == shade or u.is_loaded:
			continue
		if ability == "BOOST":
			if u.state != Unit.State.IDLE or u.get_attack_multiplier() > 1.0:
				continue
			# Una unidad capturando no ataca ese turno, el buff se desperdiciaría
			if not u.is_shade():
				var b = game_manager.get_building_at(u.grid_position)
				if b != null and b.team != team:
					continue
		elif ability == "SHIELD":
			if u.get_defense_multiplier() > 1.0:
				continue
		result.append(u)
	return result

func _score_buff_target(ability: String, target: Unit) -> float:
	match ability:
		"BOOST":
			var best = _find_best_attack(target)
			if best.is_empty():
				return -1.0
			return best["score"]
		"SHIELD":
			return _threat_value(target)
		"MUDDLE":
			return _muddle_value(target)
		"MARK":
			return _mark_value(target)
	return -1.0

func _find_best_buff(shade: Shade, ability: String) -> Dictionary:
	var values: Dictionary = {}
	var min_score := _min_score_for(ability)
	for target in _get_buff_candidates(shade, ability):
		var v: float = _score_buff_target(ability, target)
		if v >= min_score:
			values[target] = v
	if values.is_empty():
		return {}
	var tiles = movement_system.get_reachable_cells(shade)
	if not tiles.has(shade.grid_position):
		tiles.append(shade.grid_position)
	var best: Dictionary = {}
	var best_score := 0.0
	for tile in tiles:
		if not _is_tile_free_for(shade, tile):
			continue
		for target in values:
			var dist = grid_system.manhattan_distance(tile, target.grid_position, true)
			if dist > shade.ability_range:
				continue
			var s: float = values[target]
			if tile == shade.grid_position:
				s += 1.0  # desempate: preferir no moverse
			if ability == "MUDDLE" or ability == "MARK":
				s += dist  # desempate: preferir quedar lejos del enemigo
			if _is_own_producer_tile(tile):
				s -= 50.0
			if s > best_score:
				best_score = s
				best = {"tile": tile, "target": target, "score": values[target]}
	return best

func _try_buff(shade: Shade, ability: String) -> bool:
	var best = _find_best_buff(shade, ability)
	if best.is_empty():
		return false
	var tile: Vector2i = best["tile"]
	var ally: Unit = best["target"]
	if tile != shade.grid_position:
		var path = movement_system.get_movement_path(shade.grid_position, tile, shade)
		if path.is_empty():
			return false
		await action_system.execute_remote(MoveAction.new(shade, path))
		if not is_instance_valid(shade) or shade.grid_position != tile:
			print("    movimiento interrumpido")
			return true
	if not is_instance_valid(ally):
		return true
	print("  Shade %s %s: %s a %s %s desde %s (valor %.0f, mana %d)" % [shade.shade_element, shade.unit_id, ability, ally.unit_type, ally.unit_id, tile, best["score"], shade.mana])
	await action_system.execute_remote(AbilityAction.new(shade, ability, ally))
	await get_tree().create_timer(0.3).timeout
	return true

func _threat_value(ally: Unit) -> float:
	var in_shade_layer := ally.is_shade()
	var cap: int = ally.defense * 2
	if cap <= 0:
		return 0.0
	var saved := 0.0
	for enemy in _get_visible_enemies(in_shade_layer):
		var reach: int = enemy.movement_range + enemy.attack_range
		if grid_system.manhattan_distance(enemy.grid_position, ally.grid_position, in_shade_layer) > reach:
			continue
		var dmg: int = combat_system.calculate_damage(enemy, ally)
		saved += float(mini(dmg, cap))
	var cost: float = float(ally.data.cost) if ally.data else 1000.0
	return (saved / 100.0) * cost

func _pick_weighted_by_cost(options: Array[UnitData]) -> UnitData:
	var total := 0.0
	for ud in options:
		total += pow(float(ud.cost), UPGRADE_WEIGHT_EXP)
	var roll := randf() * total
	for ud in options:
		roll -= pow(float(ud.cost), UPGRADE_WEIGHT_EXP)
		if roll <= 0.0:
			return ud
	return options.back()

func _min_score_for(ability: String) -> float:
	match ability:
		"SHIELD":
			return MIN_SHIELD_SCORE
		"MUDDLE":
			return MIN_MUDDLE_SCORE
		"MARK":
			return MIN_MARK_SCORE
	return MIN_BUFF_SCORE

func _muddle_value(enemy: Unit) -> float:
	var layer := enemy.is_shade()
	var reach: int = enemy.movement_range + enemy.attack_range
	var best := 0.0
	for ally in game_manager.all_units:
		if ally.team != team or ally.is_loaded or ally.is_shade() != layer:
			continue
		if grid_system.manhattan_distance(enemy.grid_position, ally.grid_position, layer) > reach:
			continue
		var dmg: int = combat_system.calculate_damage(enemy, ally)
		if dmg <= 0:
			continue
		var defense_total: int = ally.get_total_defense()
		var muddled: int = maxi(0, int((dmg + defense_total) / 3.0) - defense_total)
		var cost: float = float(ally.data.cost) if ally.data else 1000.0
		best = maxf(best, (float(dmg - muddled) / 100.0) * cost)
	return best

func _vision_margin(enemy: Unit) -> int:
	var in_shade_layer := enemy.is_shade()
	var margin := -1
	for u in game_manager.all_units:
		if u.team != team or u.is_loaded:
			continue
		if in_shade_layer and not u.is_shade():
			continue  # la niebla de Shades solo la despejan los Shades
		var d = grid_system.manhattan_distance(u.grid_position, enemy.grid_position, false)
		margin = maxi(margin, u.vision_range - d)
	if not in_shade_layer:
		for b in game_manager.all_buildings:
			if b.team == team and b.building_position == enemy.grid_position:
				margin = maxi(margin, 0)
	return margin

func _mark_value(enemy: Unit) -> float:
	if _vision_margin(enemy) >= enemy.movement_range:
		return -1.0  # no puede salirse de nuestra vista en un turno
	var cost: float = float(enemy.data.cost) if enemy.data else 1000.0
	return cost * 0.2

func _get_engage_target(unit: Unit) -> Vector2i:
	var best_pos := Vector2i(-1, -1)
	var best_dist := ENGAGE_RADIUS + 1
	for enemy in _get_visible_enemies(false):
		var d = grid_system.manhattan_distance(unit.grid_position, enemy.grid_position)
		if d >= best_dist:
			continue
		# Solo si el intercambio conviene: le hacemos al menos tanto daño como él a nosotros
		if combat_system.calculate_damage(unit, enemy) < combat_system.calculate_damage(enemy, unit):
			continue
		best_dist = d
		best_pos = enemy.grid_position
	return best_pos

func _get_own_hq_position() -> Vector2i:
	for b in game_manager.all_buildings:
		if b.building_type == "HQ" and b.team == team:
			return b.building_position
	return Vector2i(-1, -1)

# La amenaza visible más cercana al HQ, o null si no hay ninguna
func _get_hq_threat() -> Unit:
	var hq := _get_own_hq_position()
	if hq == Vector2i(-1, -1):
		return null
	var worst: Unit = null
	var worst_dist := 999999
	for enemy in _get_visible_enemies(false):
		var d = grid_system.manhattan_distance(enemy.grid_position, hq)
		if d > enemy.movement_range + HQ_ALERT_MARGIN:
			continue
		if d < worst_dist:
			worst_dist = d
			worst = enemy
	return worst

func _get_hq_squatter() -> Unit:
	var hq := _get_own_hq_position()
	if hq == Vector2i(-1, -1):
		return null
	for enemy in _get_visible_enemies(false):
		if enemy.grid_position == hq:
			return enemy
	return null

func _find_forced_attack(unit: Unit, target: Unit) -> Dictionary:
	if unit.is_shade() != target.is_shade():
		return {}
	var best: Dictionary = {}
	var best_move := 999999
	for tile in _attack_tiles_for(unit):
		if not _is_tile_free_for(unit, tile):
			continue
		if grid_system.manhattan_distance(tile, target.grid_position, unit.is_shade()) > unit.attack_range:
			continue
		var moved: int = grid_system.manhattan_distance(unit.grid_position, tile, unit.is_shade())
		if moved < best_move:
			best_move = moved
			best = {"tile": tile, "target": target, "score": float(combat_system.calculate_damage(unit, target))}
	return best

func _special_zone(ability: String, origin: Vector2i, dir: Vector2i, center: Vector2i) -> Array[Vector2i]:
	var zone: Array[Vector2i] = []
	match ability:
		"THRUST":
			zone.append(origin + dir)
			zone.append(origin + dir * 2)
		"BASH":
			var side := Vector2i(dir.y, dir.x)
			for o in [-1, 0, 1]:
				zone.append(origin + dir + side * o)
		"VOLLEY":
			for d in [Vector2i.ZERO, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				zone.append(center + d)
	return zone

func _special_options(ability: String, tile: Vector2i, unit: Unit) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	if ability == "VOLLEY":
		for center in grid_system.get_tiles_in_range(tile, unit.attack_range, false):
			options.append({"dir": Vector2i.ZERO, "zone": _special_zone(ability, tile, Vector2i.ZERO, center)})
	else:
		for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			options.append({"dir": dir, "zone": _special_zone(ability, tile, dir, Vector2i.ZERO)})
	return options

func _find_best_special(unit: Unit) -> Dictionary:
	var ability: String = SPECIAL_BY_TYPE.get(unit.unit_type, "")
	if ability == "":
		return {}
	var enemies = _get_visible_enemies(false)
	if enemies.is_empty():
		return {}
	var tiles: Array[Vector2i] = []
	if ability == "VOLLEY":
		tiles.append(unit.grid_position)  # VOLLEY solo sin moverse
	else:
		for t in movement_system.get_reachable_cells(unit):
			if _is_tile_free_for(unit, t):
				tiles.append(t)
	var best: Dictionary = {}
	var best_adjusted := 0.0
	for tile in tiles:
		for option in _special_options(ability, tile, unit):
			var zone: Array[Vector2i] = option["zone"]
			var hit: Array[Unit] = []
			var score := 0.0
			for enemy in enemies:
				if not zone.has(enemy.grid_position):
					continue
				hit.append(enemy)
				if _matchup(unit, enemy) < SPECIAL_MIN_MATCHUP:
					continue
				var dmg: int = int(combat_system.calculate_damage(unit, enemy) * _special_factor(ability))
				if dmg <= 0:
					continue
				var cost: float = float(enemy.data.cost) if enemy.data else 1000.0
				score += (dmg / 100.0) * cost
				if dmg >= enemy.health:
					score += cost * 0.3
			if score < MIN_SPECIAL_SCORE:
				continue
			var adjusted := score
			if tile == unit.grid_position:
				adjusted += 1.0  # desempate: preferir no moverse
			if _is_own_producer_tile(tile):
				adjusted -= PRODUCER_TILE_PENALTY
			if adjusted > best_adjusted:
				best_adjusted = adjusted
				best = {"ability": ability, "tile": tile, "dir": option["dir"], "center": option.get("center", Vector2i(-1, -1)), "targets": hit, "score": score}
	return best

## Factor de daño de la habilidad, leído de su .tres.
func _special_factor(ability: String) -> float:
	var def := AbilityRegistry.get_ability(ability)
	if def != null:
		for effect in def.effects:
			if effect is WeaponDamageEffect:
				return (effect as WeaponDamageEffect).damage_factor
	return 1.0

func _execute_special(unit: Unit, best: Dictionary) -> bool:
	var ability: String = best["ability"]
	var tile: Vector2i = best["tile"]
	if tile != unit.grid_position:
		var path = movement_system.get_movement_path(unit.grid_position, tile, unit)
		if path.is_empty():
			return false
		await action_system.execute_remote(MoveAction.new(unit, path))
		if not is_instance_valid(unit) or unit.grid_position != tile:
			print("    movimiento interrumpido")
			return true
	var targets: Array[Unit] = []
	var names: Array[String] = []
	for t in best["targets"]:
		if is_instance_valid(t):
			targets.append(t)
			names.append("%s %s" % [t.unit_type, t.unit_id])
	if targets.is_empty():
		return true
	print("  %s %s: %s desde %s dir %s -> %s (valor %.0f)" % [unit.unit_type, unit.unit_id, ability, tile, best["dir"], names, best["score"]])
	var special_action := AbilityAction.new(unit, ability, null)
	special_action.direction = best["dir"]
	special_action.target_pos = best["center"]
	await action_system.execute_remote(special_action)
	await get_tree().create_timer(0.5).timeout
	var after: Array[String] = []
	for t in targets:
		after.append(str(t.health) if is_instance_valid(t) else "destruido")
	print("    HP restante: %s" % [after])
	return true

func _attack_tiles_for(unit: Unit) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	if unit.unit_type == "Cannon":
		tiles.append(unit.grid_position)
	else:
		for t in movement_system.get_reachable_cells(unit):
			tiles.append(t)
	return tiles

func _get_cannon_target(unit: Unit) -> Vector2i:
	var best_pos := Vector2i(-1, -1)
	var best_dist := 999999
	# Enemigo visible más cercano
	for enemy in _get_visible_enemies(false):
		var d = grid_system.manhattan_distance(unit.grid_position, enemy.grid_position)
		if d < best_dist:
			best_dist = d
			best_pos = enemy.grid_position
	if best_pos != Vector2i(-1, -1):
		return best_pos
	# Si no hay, la unidad aliada más cercana (que no sea otro Cannon)
	for ally in _get_ai_units():
		if ally == unit or ally.unit_type == "Cannon":
			continue
		var d = grid_system.manhattan_distance(unit.grid_position, ally.grid_position)
		if d < best_dist:
			best_dist = d
			best_pos = ally.grid_position
	if best_pos != Vector2i(-1, -1):
		return best_pos
	return _get_enemy_hq_position()

func _play_cannon(unit: Unit, squatter: Unit) -> void:
	# 1) Atacar sin moverse (primero al ocupante del HQ)
	if is_instance_valid(squatter) and await _try_attack(unit, squatter):
		return
	if await _try_attack(unit):
		return
	# 3) Avanzar
	var target = _get_cannon_target(unit)
	if target == Vector2i(-1, -1):
		return
	await _move_toward(unit, target)

func _count_ai_drones() -> int:
	var n := 0
	for u in game_manager.all_units:
		if u.team == team and u.unit_type == "Drone":
			n += 1
	return n

func _new_unit_id() -> int:
	var id := randi_range(1, 999999)
	while game_manager.get_unit_by_id(id) != null:
		id = randi_range(1, 999999)
	return id

func _try_divide(unit: Unit, target: Vector2i) -> void:
	var drone := unit as Drone
	if drone == null or drone.health < DIVIDE_MIN_HP or _count_ai_drones() >= MAX_AI_DRONES:
		return
	var best_tile := Vector2i(-1, -1)
	var best_dist := 999999
	for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var pos: Vector2i = drone.grid_position + dir
		if not grid_system.is_in_bounds(pos) or not _is_tile_free_for(drone, pos):
			continue
		var d = grid_system.manhattan_distance(pos, target, true)
		if d < best_dist:
			best_dist = d
			best_tile = pos
	if best_tile == Vector2i(-1, -1):
		return
	var hp_before: int = drone.health
	var action := AbilityAction.new(drone, "DIVIDE", null)
	action.target_pos = best_tile
	action.new_unit_id = _new_unit_id()  # en acciones remotas el ActionSystem no lo genera
	print("  Drone %s: DIVIDE desde %s hacia %s (HP %d -> 2 x %d)" % [drone.unit_id, drone.grid_position, best_tile, hp_before, int(hp_before * 0.4)])
	await action_system.execute_remote(action)
	await get_tree().create_timer(0.3).timeout

func _try_summon(shade: Shade) -> bool:
	if shade.mana < 2:
		return false
	var ability := "SUMMON2" if shade.mana >= 3 else "SUMMON1"
	var target = _get_shade_target(shade)
	if target == Vector2i(-1, -1):
		return false
	var best_pos := Vector2i(-1, -1)
	var best_dist := 999999
	for pos in grid_system.get_tiles_in_range(shade.grid_position, shade.ability_range, true):
		if not grid_system.is_in_bounds(pos):
			continue
		if game_manager.get_unit_at(pos, false) != null:
			continue
		var d = grid_system.manhattan_distance(pos, target, true)
		if d < best_dist:
			best_dist = d
			best_pos = pos
	if best_pos == Vector2i(-1, -1):
		return false
	var action := AbilityAction.new(shade, ability, null)
	action.target_pos = best_pos
	action.new_unit_id = _new_unit_id()
	print("  Shade WOOD %s: %s en %s (mana %d)" % [shade.unit_id, ability, best_pos, shade.mana])
	await action_system.execute_remote(action)
	await get_tree().create_timer(0.3).timeout
	return true
