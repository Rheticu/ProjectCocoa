class_name Unit
extends Node2D

@export var team: int = 1
@export var data: UnitData

var unit_id: int = -1
var movement_range: int
var attack_range: int
var vision_range: int
var attack: int
var defense: int
var unit_type: String
var ability_range: int 
var health: int = 100
var original_position: Vector2i
var grid_position: Vector2i:
	get: return Vector2i(position / 32)
	set(value):
		position = Vector2(value) * 32 + Vector2(16, 16)
		moved.emit(value)

enum State {
	IDLE,
	SELECTED,
	ACTION_MENU,
	MOVED,
}

var state: State = State.IDLE
## Estados activos: id del estado -> turnos restantes.
var statuses: Dictionary = {}

# Propiedades de compatibilidad: el código viejo sigue usando estos nombres,
# pero los datos viven en `statuses`. Se irán eliminando al migrar cada sistema.
var marked_turns: int:
	get: return get_status_turns("marked")
	set(value): set_status_turns("marked", value)
var marked2_turns: int:
	get: return get_status_turns("marked_2")
	set(value): set_status_turns("marked_2", value)
var shield_turns: int:
	get: return get_status_turns("shielded")
	set(value): set_status_turns("shielded", value)
var muddle_turns: int:
	get: return get_status_turns("muddled")
	set(value): set_status_turns("muddled", value)
var boost_turns: int:
	get: return get_status_turns("boosted")
	set(value): set_status_turns("boosted", value)
var shield2_source_turns: int:
	get: return get_status_turns("shielded_2")
	set(value): set_status_turns("shielded_2", value)
var boost2_source_turns: int:
	get: return get_status_turns("boosted_2")
	set(value): set_status_turns("boosted_2", value)
var muddle2_source_turns: int:
	get: return get_status_turns("muddled_2")
	set(value): set_status_turns("muddled_2", value)
## Estados recibidos por aura (se reconstruye en GameManager._recalculate_all_auras).
var aura_statuses: Array[String] = []

# Compatibilidad temporal (la IA todavía las lee). Solo lectura.
var aura_muddled: bool:
	get: return "muddled_2" in aura_statuses
var aura_boosted: bool:
	get: return "boosted_2" in aura_statuses
var aura_shielded: bool:
	get: return "shielded_2" in aura_statuses

var _hp_preview_tween: Tween = null
var is_loaded: bool = false
var summon_attack_bonus: float = 0.0

signal moved(new_position: Vector2i)

func _ready() -> void:
	$HealthLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var status_label = get_node_or_null("StatusLabel")
	if status_label:
		status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# El resto de tu código permanece igual...
	z_index = 7 if is_shade() else 3
	if data:
		unit_type = data.unit_type
		movement_range = data.movement_range
		attack_range = data.attack_range
		vision_range = data.vision_range
		attack = data.attack
		defense = data.defense
		ability_range = data.ability_range
		if data.sprite_team1 and team == 1:
			$Sprite2D.texture = data.sprite_team1
		elif data.sprite_team2 and team == 2:
			$Sprite2D.texture = data.sprite_team2
	update_visual()

func is_shade() -> bool:
	return false

func get_effective_type() -> String:
	return unit_type

## Estados que afectan a esta unidad ahora: propios + recibidos por aura.
func _get_active_status_defs() -> Array[StatusDef]:
	var result: Array[StatusDef] = []
	for id in statuses:
		var def := StatusRegistry.get_status(id)
		if def != null:
			result.append(def)
	for id in aura_statuses:
		var def := StatusRegistry.get_status(id)
		if def != null:
			result.append(def)
	return result

## Si hay algún debuff de ataque, gana el más bajo; si no, el buff más alto.
func get_attack_multiplier() -> float:
	var lowest := 1.0
	var highest := 1.0
	for def in _get_active_status_defs():
		lowest = minf(lowest, def.attack_multiplier)
		highest = maxf(highest, def.attack_multiplier)
	if lowest < 1.0:
		return lowest
	return highest

## Los multiplicadores de defensa no se apilan: cuenta el más alto.
func get_defense_multiplier() -> float:
	var best := 1.0
	for def in _get_active_status_defs():
		best = maxf(best, def.defense_multiplier)
	return best

func get_total_defense(terrain_bonus: int) -> int:
	return roundi(defense * get_defense_multiplier()) + terrain_bonus

func get_status_turns(id: String) -> int:
	return statuses.get(id, 0)

func set_status_turns(id: String, turns: int) -> void:
	if turns > 0:
		statuses[id] = turns
	else:
		statuses.erase(id)

func has_status(id: String) -> bool:
	return statuses.has(id)

func tick_buffs(current_team) -> void:
	var is_owner_turn = (team == current_team)
	for id in statuses.keys():
		var def := StatusRegistry.get_status(id)
		if def == null:
			continue
		var ticks_on_owner_turn := def.tick_on == StatusDef.TickOn.OWNER_TURN
		if ticks_on_owner_turn == is_owner_turn:
			set_status_turns(id, statuses[id] - 1)

func check_death() -> bool:
	return health <= 0

func update_visual() -> void:
	$HealthLabel.text = str(health)
	if health > 99:
		$HealthLabel.visible = false
	else:
		$HealthLabel.visible = true
	match state:
		State.SELECTED: $Sprite2D.modulate = Color(1.5, 1.5, 0.536, 1.0)
		State.MOVED:    $Sprite2D.modulate = Color(0.5, 0.5, 0.5)
		_:              $Sprite2D.modulate = Color(1.0, 1.0, 1.0)
	update_status_label()

func update_status_label() -> void:
	var status_label = get_node_or_null("StatusLabel")
	if not status_label:
		return
	var has_positive := false
	var has_negative := false
	for def in _get_active_status_defs():
		match def.polarity:
			StatusDef.Polarity.POSITIVE: has_positive = true
			StatusDef.Polarity.NEGATIVE: has_negative = true
	if has_positive and has_negative:
		status_label.bbcode_enabled = true
		status_label.text = "[color=#00ff4d]▲[/color][color=#ff1a1a]▼[/color]"
		status_label.visible = true
	elif has_positive:
		status_label.bbcode_enabled = true
		status_label.text = "[color=#00ff4d]▲[/color]"
		status_label.visible = true
	elif has_negative:
		status_label.bbcode_enabled = true
		status_label.text = "[color=#ff1a1a]▼[/color]"
		status_label.visible = true
	else:
		status_label.visible = false

func show_hp_preview(preview_hp: int) -> void:
	$HealthLabel.text = str(max(0, preview_hp))
	$HealthLabel.visible = true
	$HealthLabel.add_theme_color_override("font_color", Color(1.0, 0.1, 0.1))
	if _hp_preview_tween:
		_hp_preview_tween.kill()
	_hp_preview_tween = create_tween().set_loops()
	_hp_preview_tween.tween_property($HealthLabel, "scale", Vector2(1.4, 1.4), 0.5)
	_hp_preview_tween.tween_property($HealthLabel, "scale", Vector2(1.0, 1.0), 0.5)

func hide_hp_preview() -> void:
	if _hp_preview_tween:
		_hp_preview_tween.kill()
		_hp_preview_tween = null
	$HealthLabel.scale = Vector2(1.0, 1.0)
	$HealthLabel.modulate.a = 1.0
	$HealthLabel.remove_theme_color_override("font_color")
	update_visual()

func add_aura(id: String) -> void:
	if id not in aura_statuses:
		aura_statuses.append(id)

## ¿Algún estado hace visible a esta unidad para los enemigos?
func is_revealed_to_enemies() -> bool:
	for def in _get_active_status_defs():
		if def.reveals_unit_to_enemies:
			return true
	return false

## ¿Algún estado revela también las casillas adyacentes a esta unidad?
func reveals_adjacent_tiles() -> bool:
	for def in _get_active_status_defs():
		if def.reveals_adjacent_tiles:
			return true
	return false

func get_abilities() -> Array[AbilityData]:
	if data == null:
		return []
	return data.abilities
