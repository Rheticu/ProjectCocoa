class_name AbilityAction
extends BaseAction

var ability: String = ""
var target: Unit
var target_pos: Vector2i = Vector2i(-1, -1)
var new_unit_id: int = -1
var move_path: Array[Vector2i] = []
var is_wrapped: bool = false
var direction: Vector2i = Vector2i.ZERO
## Ids de las unidades alcanzadas; los decide quien usa la habilidad.
var victim_ids: Array[int] = []
var victims_resolved: bool = false
## Id del enemigo oculto que provocó una emboscada (-1 = ninguno).
var ambush_id: int = -1

func _init(p_actor: Unit, p_ability: String, p_target: Unit,
		p_path: Array[Vector2i] = [], p_wrapped: bool = false) -> void:
	type = Type.ABILITY
	actor = p_actor
	team = p_actor.team
	ability = p_ability
	target = p_target
	move_path = p_path
	is_wrapped = p_wrapped

func to_dict() -> Dictionary:
	var path_x: Array = []
	var path_y: Array = []
	for p in move_path:
		path_x.append(p.x)
		path_y.append(p.y)
	return {
		"type": "ABILITY",
		"actor_id": actor.unit_id,
		"ability": ability,
		"target_id": target.unit_id if target != null else -1,
		"target_pos_x": target_pos.x,
		"target_pos_y": target_pos.y,
		"new_unit_id": new_unit_id,
		"path_x": path_x,
		"path_y": path_y,
		"is_wrapped": is_wrapped,
		"dir_x": direction.x,
		"dir_y": direction.y,
		"victim_ids": victim_ids,
		"ambush_id": ambush_id,
	}
