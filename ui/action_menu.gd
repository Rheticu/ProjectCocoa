class_name ActionMenu
extends VBoxContainer

signal move_pressed()
signal attack_pressed()
signal cancel_pressed()
signal capture_pressed()
signal ability_pressed(ability: String)
signal end_turn_pressed()
signal load_pressed()
signal unload_pressed()


@onready var move_btn = $Move
@onready var attack_btn = $Attack
@onready var cancel_btn = $Cancel
@onready var capture_btn = $Capture
@onready var options_btn = $Options
@onready var end_turn_btn = $EndTurn
@onready var load_btn = $Load
@onready var unload_btn = $Unload

var _ability_buttons: Array[Button] = []

func _ready() -> void:
	move_btn.pressed.connect(func(): move_pressed.emit())
	attack_btn.pressed.connect(func(): attack_pressed.emit())
	cancel_btn.pressed.connect(func(): cancel_pressed.emit())
	capture_btn.pressed.connect(func(): capture_pressed.emit())
	end_turn_btn.pressed.connect(func(): end_turn_pressed.emit())
	load_btn.pressed.connect(func(): load_pressed.emit())
	unload_btn.pressed.connect(func(): unload_pressed.emit())

func _clear_ability_buttons() -> void:
	for b in _ability_buttons:
		remove_child(b)
		b.queue_free()
	_ability_buttons.clear()

func _add_ability_button(def: AbilityData) -> void:
	var btn := capture_btn.duplicate(0) as Button
	btn.text = def.display_name
	var ability_id := def.id
	btn.pressed.connect(func(): ability_pressed.emit(ability_id))
	add_child(btn)
	move_child(btn, options_btn.get_index())
	btn.visible = true
	_ability_buttons.append(btn)

func show_for_unit(
	unit: Unit,
	building: Building,
	has_targets: bool = false,
	usable_abilities: Dictionary = {},
	can_load: bool = false,
	can_unload: bool = false
) -> void:
	_clear_ability_buttons()

	attack_btn.visible = has_targets
	capture_btn.visible = false
	options_btn.visible = false
	end_turn_btn.visible = false
	load_btn.visible = can_load
	unload_btn.visible = can_unload

	move_btn.visible = not can_load
	cancel_btn.visible = true

	for def in unit.get_abilities():
		if usable_abilities.get(def.id, false):
			_add_ability_button(def)

	if building != null and building.team != unit.team:
		if unit.unit_type in ["Sword", "Archer", "Spear"]:
			capture_btn.visible = true

func show_for_empty_tile() -> void:
	_clear_ability_buttons()
	attack_btn.visible = false
	capture_btn.visible = false
	move_btn.visible = false
	options_btn.visible = true
	cancel_btn.visible = true
	end_turn_btn.visible = true
	load_btn.visible = false
	unload_btn.visible = false
