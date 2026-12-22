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
	var attack_mod = attacker.get_attack_multiplier()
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

func can_use_ability_on(caster: Unit, def: AbilityData, target: Unit) -> bool:
	if caster.state == Unit.State.MOVED:
		return false
	if caster is Shade and (caster as Shade).mana < def.mana_cost:
		return false
	var dist = grid_system.manhattan_distance(caster.grid_position, target.grid_position, def.use_wrap)
	return dist <= def.get_range(caster)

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

func apply_direct_damage(target: Unit, amount: int) -> void:
	target.health -= amount
	target.update_visual()
	if not target.check_death():
		unit_damaged.emit.call_deferred(target)
	else:
		_handle_death(target)

func calculate_damage_with_hp(attacker: Unit, target: Unit, attacker_hp: int) -> int:
	var multiplier = _get_type_multiplier(attacker.get_effective_type(), target.get_effective_type())
	var attack_mod = attacker.get_attack_multiplier()
	var terrain = grid_system.get_terrain_type(target.grid_position)
	var terrain_bonus = _get_defense_bonus(terrain)
	if target.is_shade():
		terrain_bonus = 0
	var base = multiplier * attacker.attack * (1.0 + attacker.summon_attack_bonus) * attacker_hp / 100.0
	return int(max(0.0, base * attack_mod - target.get_total_defense(terrain_bonus)))
