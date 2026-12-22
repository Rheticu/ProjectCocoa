@tool
extends EditorScript

const SHADE_ABILITIES := {
	"water": ["mark", "mark_2"],
	"fire":  ["scorch", "scorch_2"],
	"metal": ["shield", "shield_2"],
	"earth": ["muddle", "muddle_2"],
	"wood":  ["boost", "boost_2"],
}

func _run() -> void:
	for element in SHADE_ABILITIES:
		var path := "res://data/units/shade_%s_data.tres" % element
		var unit_data := load(path) as UnitData
		if unit_data == null:
			push_error("No se pudo cargar %s" % path)
			continue
		var list: Array[AbilityData] = []
		for ability_file in SHADE_ABILITIES[element]:
			var ability := load("res://data/abilities/%s.tres" % ability_file) as AbilityData
			if ability == null:
				push_error("No se encontró la habilidad %s" % ability_file)
				continue
			list.append(ability)
		unit_data.abilities = list
		var err := ResourceSaver.save(unit_data, path)
		if err != OK:
			push_error("No se pudo guardar %s (error %d)" % [path, err])
	print("Habilidades asignadas.")
