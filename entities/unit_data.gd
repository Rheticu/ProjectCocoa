class_name UnitData
extends Resource

@export var unit_type: String = ""
@export var movement_range: int = 3
@export var attack_range: int = 1
@export var vision_range: int = 2
@export var attack: int = 10
@export var defense: int = 5
@export var ability_range: int = 0
@export var is_shade: bool = false
@export var shade_element: String = ""
@export var cost: int = 0
@export var sprite_team1: Texture2D
@export var sprite_team2: Texture2D
@export var abilities: Array[AbilityData] = []
