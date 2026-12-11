class_name CombatSystem
extends Node

# Tablas constantes: antes se reconstruían en cada cálculo de daño
const TYPE_MULTIPLIERS: Dictionary = {
		"Sword:Sword":1.0,"Sword:Archer":1,"Sword:Spear":0.6,"Sword:Cannon":2.0,"Sword:Junker":0.2, "Sword:Transport":1,"Sword:Dragon":1.0,
		"Archer:Sword":1,"Archer:Archer":1.0,"Archer:Spear":1.8,"Archer:Cannon":1.0,"Archer:Junker":0.5, "Archer:Transport":1,"Archer:Dragon":1.0,
		"Spear:Sword":1.8,"Spear:Archer":1.5,"Spear:Spear":1.0,"Spear:Cannon":1.2,"Spear:Junker":0.5, "Spear:Transport":1,"Spear:Dragon":1.0,
		"Cannon:Sword":1,"Cannon:Archer":1,"Cannon:Spear":1,"Cannon:Cannon":1,"Cannon:Junker":1, "Cannon:Transport":1,"Cannon:Dragon":1.0,
		"Junker:Sword":1.0,"Junker:Archer":1.0,"Junker:Spear":1.0,"Junker:Cannon":1.0,"Junker:Junker":1.0, "Junker:Transport":1,"Junker:Dragon":1.0,
		"Shade_FIRE:Shade_FIRE":1.0,"Shade_FIRE:Shade_WATER":0.66,"Shade_FIRE:Shade_EARTH":1.0,"Shade_FIRE:Shade_WOOD":1.0,"Shade_FIRE:Shade_METAL":1.5, "Shade_FIRE:Drone":2.5,
		"Shade_WATER:Shade_FIRE":1.5,"Shade_WATER:Shade_WATER":1.0,"Shade_WATER:Shade_EARTH":0.66,"Shade_WATER:Shade_WOOD":1.0,"Shade_WATER:Shade_METAL":1.0, "Shade_WATER:Drone":2.5,
		"Shade_EARTH:Shade_FIRE":0.66,"Shade_EARTH:Shade_WATER":1.5,"Shade_EARTH:Shade_EARTH":1.0,"Shade_EARTH:Shade_WOOD":1.0,"Shade_EARTH:Shade_METAL":1.0, "Shade_EARTH:Drone":2.5,
		"Shade_WOOD:Shade_FIRE":1.0,"Shade_WOOD:Shade_WATER":1.0,"Shade_WOOD:Shade_EARTH":1.5,"Shade_WOOD:Shade_WOOD":1.0,"Shade_WOOD:Shade_METAL":0.66, "Shade_WOOD:Drone":2.5,
		"Shade_METAL:Shade_FIRE":0.66,"Shade_METAL:Shade_WATER":1.0,"Shade_METAL:Shade_EARTH":1.0,"Shade_METAL:Shade_WOOD":1.5,"Shade_METAL:Shade_METAL":1.0, "Shade_METAL:Drone":2.5,
		"Drone:Drone":1.0, "Drone:Shade_FIRE":1.0,"Drone:Shade_WATER":1.0,"Drone:Shade_EARTH":1.0,"Drone:Shade_WOOD":1.0,"Drone:Shade_METAL":1.0,
		"Dragon:Sword":1.0,"Dragon:Archer":1.0,"Dragon:Spear":1.0,"Dragon:Cannon":1.0,"Dragon:Junker":1.0,"Dragon:Transport":1.0,"Dragon:Dragon":1.0,
}

const DEFENSE_BONUSES: Dictionary = {
		"PLAINS":4,"FOREST":6,"MOUNTAIN":8,"WALL":99,"ROAD":0,"RIVER":-4,"OCEAN":4,"BUILDING":10
}

@onready var game_manager = $"../GameManager"
@onready var grid_system = $"../GridSystem"

signal combat_happened(attacker: Unit, target: Unit, damage_dealt: int, counter_damage: int)
signal unit_died(unit: Unit)
signal unit_damaged(unit: Unit)

func execute_attack(attacker: Unit, target: Unit) -> void:
	var damage = calculate_damage(attacker, target)
	target.health -= damage

	var counter = 0
	if target.health > 0 and _can_counterattack(target, attacker):
		counter = calculate_damage(target, attacker)
		attacker.health -= counter

	attacker.state = Unit.State.MOVED
	attacker.update_visual()
	target.update_visual()
	combat_happened.emit(attacker, target, damage, counter)
	if not target.check_death():
		unit_damaged.emit.call_deferred(target)
	else:
		_handle_death(target)
	if attacker.check_death():
		_handle_death(attacker)

func _get_aura_targets(source: Unit) -> Array[Unit]:
	var result: Array[Unit] = []
	var dirs = [Vector2i(0,-1), Vector2i(0,1), Vector2i(-1,0), Vector2i(1,0)]
	for dir in dirs:
		var adjacent_pos = source.grid_position + dir
		for unit in game_manager.all_units:
			if unit == source:
				continue
			if unit.grid_position != adjacent_pos:
				continue
			if unit.is_shade() != source.is_shade():
				continue
			result.append(unit)
	return result

func execute_ability(shade: Shade, ability: String, target: Unit, current_element: GameManager.Element) -> void:
	match ability:
		"MARK":
			shade.mana -= 2
			target.marked_turns = 4 if current_element == GameManager.Element.WATER else 2
		"SCORCH":
			shade.mana -= 2
			var multiplier = 2.5 if current_element == GameManager.Element.FIRE else 1.0
			var dmg = int(max(0.0, multiplier * shade.health/5 - target.get_total_defense(0)))
			target.health -= dmg
			target.update_visual()
			if not target.check_death():
				unit_damaged.emit.call_deferred(target)
			else:
				_handle_death(target)
		"SHIELD":
			shade.mana -= 2
			target.shield_turns = 4 if current_element == GameManager.Element.METAL else 2
		"MUDDLE":
			shade.mana -= 2
			target.muddle_turns = 4 if current_element == GameManager.Element.EARTH else 2
		"BOOST":
			shade.mana -= 2
			target.boost_turns = 4 if current_element == GameManager.Element.WOOD else 2
		"MUDDLE2":
			shade.mana -= 3
			target.muddle_turns = 4 if current_element == GameManager.Element.EARTH else 2
			target.muddle2_source_turns = 4 if current_element == GameManager.Element.EARTH else 2
			for adj in _get_aura_targets(target):
				if adj.team == target.team:
					adj.aura_muddled = true
			game_manager._recalculate_all_auras()
		"BOOST2":
			shade.mana -= 3
			target.boost_turns = 4 if current_element == GameManager.Element.WOOD else 2
			target.boost2_source_turns = 4 if current_element == GameManager.Element.WOOD else 2
			for adj in _get_aura_targets(target):
				if adj.team == target.team:
					adj.aura_boosted = true
			game_manager._recalculate_all_auras()
		"SHIELD2":
			shade.mana -= 3
			target.shield_turns = 4 if current_element == GameManager.Element.METAL else 2
			target.shield2_source_turns = 4 if current_element == GameManager.Element.METAL else 2
			for adj in _get_aura_targets(target):
				if adj.team == target.team:
					adj.aura_shielded = true
			game_manager._recalculate_all_auras()
		"SCORCH2":
			shade.mana -= 3
			var multiplier = 2.5 if current_element == GameManager.Element.FIRE else 1.0
			var dirs = [Vector2i.ZERO, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
			for dir in dirs:
				var pos = target.grid_position + dir
				for unit in game_manager.all_units:
					if unit.grid_position == pos and unit.team != shade.team and unit.is_shade() == target.is_shade():
						var dmg = int(max(0.0, multiplier * shade.health/5 - unit.get_total_defense(0)))
						unit.health -= dmg
						unit.update_visual()
						if not unit.check_death():
							unit_damaged.emit.call_deferred(unit)
						else:
							_handle_death(unit)
		"MARK2":
			shade.mana -= 3
			target.marked_turns = 4 if current_element == GameManager.Element.WATER else 2
			target.marked2_turns = 4 if current_element == GameManager.Element.WATER else 2
			game_manager._recalculate_all_auras()


	shade.state = Unit.State.MOVED
	shade.update_visual()
	target.update_visual()

func execute_thrust(attacker: Unit, targets: Array[Unit]) -> void:
	for target in targets:
		if not is_instance_valid(target):
			continue
		if not target.visible:
			continue
		var damage = int(calculate_damage(attacker, target) * 0.8)
		target.health -= damage
		target.update_visual()
		if not target.check_death():
			unit_damaged.emit.call_deferred(target)
		else:
			_handle_death(target)
	attacker.state = Unit.State.MOVED
	attacker.update_visual()

func execute_bash(attacker: Unit, targets: Array[Unit]) -> void:
	for target in targets:
		if not is_instance_valid(target):
			continue
		if not target.visible:
			continue
		var damage = int(calculate_damage(attacker, target) * 0.7)
		target.health -= damage
		target.update_visual()
		if not target.check_death():
			unit_damaged.emit.call_deferred(target)
		else:
			_handle_death(target)
	attacker.state = Unit.State.MOVED
	attacker.update_visual()

func execute_volley(attacker: Unit, targets: Array[Unit]) -> void:
	for target in targets:
		if not is_instance_valid(target):
			continue
		if not target.visible:
			continue
		var damage = int(calculate_damage(attacker, target) * 0.6)
		target.health -= damage
		target.update_visual()
		if not target.check_death():
			unit_damaged.emit.call_deferred(target)
		else:
			_handle_death(target)
	attacker.state = Unit.State.MOVED
	attacker.update_visual()

func calculate_damage(attacker: Unit, target: Unit) -> int:
	var multiplier = _get_type_multiplier(attacker.get_effective_type(), target.get_effective_type())
	var attack_mod = 1.0
	if attacker.muddle_turns > 0 or attacker.aura_muddled:
		attack_mod = 1.0 / 3.0
	elif attacker.boost_turns > 0 or attacker.aura_boosted:
		attack_mod = 2.0
	var terrain = grid_system.get_terrain_type(target.grid_position)
	var terrain_bonus = _get_defense_bonus(terrain)
	if target.is_shade():
		terrain_bonus = 0
	var base = multiplier * attacker.attack * (1.0 + attacker.summon_attack_bonus) * attacker.health / 100.0
	var final = int(max(0.0, base * attack_mod - target.get_total_defense(terrain_bonus)))
	return final

func can_attack(attacker: Unit, target: Unit) -> bool:
	if attacker.team == target.team:
		return false
	if attacker.state == Unit.State.MOVED or attacker.state == Unit.State.IDLE:
		return false
	if attacker.is_shade() != target.is_shade():
		return false
	var dist = grid_system.manhattan_distance(attacker.grid_position, target.grid_position, attacker.is_shade())
	return dist <= attacker.attack_range

func can_use_ability(shade: Shade, target: Unit) -> bool:
	if shade.mana < 2:
		return false
	if shade.state == Unit.State.MOVED:
		return false
	var dist = grid_system.manhattan_distance(shade.grid_position, target.grid_position, true)
	return dist <= shade.ability_range

func _can_counterattack(counterattacker: Unit, original_attacker: Unit) -> bool:
	var dist = grid_system.manhattan_distance(counterattacker.grid_position, original_attacker.grid_position, counterattacker.is_shade())
	return dist <= counterattacker.attack_range

func _handle_death(unit: Unit) -> void:
	if unit is TransportUnit:
		var transport = unit as TransportUnit
		if transport.carried_unit != null:
			game_manager.remove_unit(transport.carried_unit)
			transport.carried_unit.queue_free()
			transport.carried_unit = null
	unit_died.emit(unit)
	game_manager.remove_unit(unit)
	unit.queue_free()

func _get_type_multiplier(attacker_type: String, defender_type: String) -> float:
	return TYPE_MULTIPLIERS.get(attacker_type + ":" + defender_type, 0.0)

func _get_defense_bonus(terrain: String) -> int:
	return DEFENSE_BONUSES.get(terrain, 0)

func execute_overwatch_attack(attacker: Unit, target: Unit) -> void:
	var damage = calculate_damage(attacker, target)
	target.health -= damage
	target.update_visual()
	if not target.check_death():
		unit_damaged.emit.call_deferred(target)
	else:
		_handle_death(target)
	attacker.state = Unit.State.MOVED
	attacker.update_visual()

func preview_damage(attacker: Unit, target: Unit, multiplier: float = 1.0) -> Dictionary:
	var dmg_to_target = int(calculate_damage(attacker, target) * multiplier)
	var remaining_hp = target.health - dmg_to_target
	var has_counter = _can_counterattack(target, attacker) and remaining_hp > 0
	var dmg_to_attacker = 0
	if has_counter:
		dmg_to_attacker = calculate_damage_with_hp(target, attacker, remaining_hp)
	return {
		"damage": dmg_to_target,
		"counter": dmg_to_attacker,
		"has_counter": has_counter
	}

func calculate_damage_with_hp(attacker: Unit, target: Unit, attacker_hp: int) -> int:
	var multiplier = _get_type_multiplier(attacker.get_effective_type(), target.get_effective_type())
	var attack_mod = 1.0
	if attacker.muddle_turns > 0 or attacker.aura_muddled:
		attack_mod = 1.0 / 3.0
	elif attacker.boost_turns > 0 or attacker.aura_boosted:
		attack_mod = 2.0
	var terrain = grid_system.get_terrain_type(target.grid_position)
	var terrain_bonus = _get_defense_bonus(terrain)
	if target.is_shade():
		terrain_bonus = 0
	var base = multiplier * attacker.attack * (1.0 + attacker.summon_attack_bonus) * attacker_hp / 100.0
	return int(max(0.0, base * attack_mod - target.get_total_defense(terrain_bonus)))
