class_name FogSystem
extends Node

@onready var game_manager = $"../GameManager"
@onready var grid_system = $"../GridSystem"

var _fog_layer: TileMapLayer
var _shade_fog_layer: TileMapLayer
var _shade_overlay: TileMapLayer
var _visible_tiles: Dictionary = {}
var _shade_visible_tiles: Dictionary = {}
var _last_known_building_team: Dictionary = {}  # building_position -> team

## false = modo sin niebla: todo es visible y el juego opera sin reglas de visión.
var enabled: bool = true

func initialize(fog_layer: TileMapLayer, shade_fog_layer: TileMapLayer, shade_overlay: TileMapLayer) -> void:
	_fog_layer = fog_layer
	_shade_fog_layer = shade_fog_layer
	_shade_overlay = shade_overlay
	_fog_layer.collision_enabled = false
	_shade_fog_layer.collision_enabled = false
	_shade_overlay.collision_enabled = false
	_shade_fog_layer.visible = false
	_shade_overlay.visible = false

func recalculate(viewing_team: int) -> void:
	# Punto de confirmación: aquí se valida si cada captura en curso sigue vigente
	# y se refrescan las etiquetas (también con la niebla desactivada).
	for building in game_manager.all_buildings:
		building.validate_capture()
	if not enabled:
		_apply_no_fog(viewing_team)
		return
	if not _fog_layer:
		return
	# Calcular tiles visibles para AMBOS equipos
	for team in [1, 2]:
		var tiles: Dictionary = {}
		for unit in game_manager.all_units:
			if unit.team != team or unit.is_loaded:
				continue
			for tile in grid_system.get_tiles_in_range(unit.grid_position, unit.vision_range, false):
				tiles[tile] = true
		for building in game_manager.all_buildings:
			if building.team == team:
				tiles[building.building_position] = true
		for unit in game_manager.all_units:
			if unit.team != team and unit.is_revealed_to_enemies() and not unit.is_shade():
				tiles[unit.grid_position] = true
				if unit.reveals_adjacent_tiles():
					for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
						var adj = unit.grid_position + dir
						if grid_system.is_in_bounds(adj):
							tiles[adj] = true
		_visible_tiles[team] = tiles
		var shade_tiles: Dictionary = {}
		for unit in game_manager.all_units:
			if unit.team != team or not unit.is_shade():
				continue
			for tile in grid_system.get_tiles_in_range(unit.grid_position, unit.vision_range, false):
				shade_tiles[tile] = true
				tiles[tile] = true
		# Shades enemigos marcados: se revelan en la niebla de Shades
		for unit in game_manager.all_units:
			if unit.team == team or not unit.is_shade() or not unit.is_revealed_to_enemies():
				continue
			shade_tiles[unit.grid_position] = true
			if unit.reveals_adjacent_tiles():
				for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
					var adj = unit.grid_position + dir
					adj.x = posmod(adj.x, grid_system.map_size.x)  # los Shades hacen wrap horizontal
					if grid_system.is_in_bounds(adj):
						shade_tiles[adj] = true
		_shade_visible_tiles[team] = shade_tiles
	# Solo aplicar visualmente para el equipo local
	_apply_fog(viewing_team)
	_update_capture_labels(viewing_team)
	_update_unit_visibility(viewing_team)

func _apply_fog(viewing_team: int) -> void:
	for x in range(grid_system.map_size.x):
		for y in range(grid_system.map_size.y):
			var pos = Vector2i(x, y)
			if _visible_tiles.get(viewing_team, {}).has(pos):
				_fog_layer.erase_cell(pos)
			else:
				_fog_layer.set_cell(pos, 0, Vector2i(0, 0))
			if _shade_fog_layer:
				if _shade_visible_tiles.get(viewing_team, {}).has(pos):
					_shade_fog_layer.erase_cell(pos)
				else:
					_shade_fog_layer.set_cell(pos, 0, Vector2i(0, 0))

	for building in game_manager.all_buildings:
		var pos = building.building_position
		var tile_visible = _visible_tiles.get(viewing_team, {}).has(pos)  # ← nombre diferente

		# HQ siempre visible (si es HQ)
		if building.building_type == "HQ":
			building.show_as_team(building.team)
			continue

		# Para otros edificios
		if tile_visible:
			_last_known_building_team[pos] = building.team
			building.update_visual()
		else:
			var known_team = _last_known_building_team.get(pos, -1)
			if known_team == -1:
				building.show_as_team(0)
			else:
				building.show_as_team(known_team)

# Etiqueta de puntos de captura: solo si el edificio tiene una captura en curso y
# la casilla es visible para el equipo que mira (o la niebla está desactivada).
func _update_capture_labels(viewing_team: int) -> void:
	for building in game_manager.all_buildings:
		if not building.has_node("CaptureLabel"):
			continue
		var label: Label = building.get_node("CaptureLabel")
		var tile_visible: bool = (not enabled) or _visible_tiles.get(viewing_team, {}).has(building.building_position)
		if tile_visible and building.capture_points < building.max_capture_points:
			label.text = str(building.capture_points)
			label.visible = true
		else:
			label.visible = false

func _update_unit_visibility(viewing_team: int) -> void:
	var shade_view = game_manager.shade_view_enabled
	if not enabled:
		# Sin niebla: todo es visible en su propia capa.
		for unit in game_manager.all_units:
			if unit.is_loaded:
				unit.visible = false
			elif unit.is_shade():
				unit.visible = shade_view
			else:
				unit.visible = true
		return
	for unit in game_manager.all_units:
		if unit.is_loaded:
			unit.visible = false
			continue
		if unit.team == viewing_team:
			if unit.is_shade():
				unit.visible = shade_view
			else:
				unit.visible = true
			continue
		if unit.is_shade():
			unit.visible = shade_view and _shade_visible_tiles.get(viewing_team, {}).has(unit.grid_position)
		else:
			unit.visible = _visible_tiles.get(viewing_team, {}).has(unit.grid_position)

func is_visible(pos: Vector2i, team: int) -> bool:
	if not enabled:
		return true
	return _visible_tiles.get(team, {}).has(pos)

func update_shade_view(shade_enabled: bool, viewing_team: int) -> void:
	_shade_overlay.visible = shade_enabled
	_shade_fog_layer.visible = shade_enabled and enabled
	_fog_layer.visible = (not shade_enabled) and enabled
	_update_unit_visibility(viewing_team)

func is_shade_visible(pos: Vector2i, team: int) -> bool:
	if not enabled:
		return true
	return _shade_visible_tiles.get(team, {}).has(pos)

func _apply_no_fog(viewing_team: int) -> void:
	if _fog_layer:
		_fog_layer.clear()
		_fog_layer.visible = false
	if _shade_fog_layer:
		_shade_fog_layer.clear()
		_shade_fog_layer.visible = false
	for building in game_manager.all_buildings:
		if building.building_type == "HQ":
			building.show_as_team(building.team)
		else:
			building.update_visual()
	_update_capture_labels(viewing_team)
	_update_unit_visibility(viewing_team)
