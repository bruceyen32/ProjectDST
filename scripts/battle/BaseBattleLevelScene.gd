## BaseBattleLevelScene.gd -- Shared level scene bootstrap with optional live config editor.

class_name BaseBattleLevelScene
extends Node2D

@onready var battle_manager: Node = $BattleManager
@onready var iso_grid = $BattleManager/IsoGrid
@onready var units_layer: Node2D = $BattleManager/UnitsLayer
@onready var battle_ui = $BattleManager/BattleUI
@onready var input_handler = $GridInputHandler
@onready var camera: Camera2D = $Camera2D

const UNIT_SCENE = preload("res://scenes/units/BattleUnit.tscn")
const UNIT_DATA_CSV = "res://resources/units/unit_data.csv"
const UnitDataCsvLoader = preload("res://scripts/units/UnitDataCsvLoader.gd")
const LevelConfigRuntimeScript = preload("res://scripts/battle/LevelConfigRuntime.gd")

@export var level_config: LevelConfigData
@export var enable_level_edit_mode: bool = false
@export_enum("tile", "player_spawn", "enemy_spawn", "surface") var editor_mode: int = 0
@export_enum("normal", "obstacle", "ramp") var brush_tile_type: int = 0
@export var brush_surface_id: String = "none"
@export var brush_height: int = 0
@export var brush_ramp_uphill_dir: Vector2i = Vector2i(1, 0)
@export var brush_unit_id: String = ""

var _unit_data_by_id: Dictionary = {}

var _editor_mode_option: OptionButton
var _editor_unit_option: OptionButton
var _editor_surface_option: OptionButton
var _editor_height_input: SpinBox
var _editor_tile_type_option: OptionButton
var _editor_ramp_dir_option: OptionButton
var _editor_unit_row: Control
var _editor_surface_row: Control
var _editor_height_row: Control
var _editor_tile_type_row: Control
var _editor_ramp_row: Control
var _editor_help_label: Label
var _editor_panel: Control
var _spawn_marker_layer: Node2D
var _invalid_ramp_layer: Node2D

const PLAYER_SPAWN_MARKER_COLOR := Color(0.2, 0.65, 1.0, 0.9)
const ENEMY_SPAWN_MARKER_COLOR := Color(1.0, 0.35, 0.22, 0.9)

func _ready() -> void:
	if level_config == null:
		level_config = _get_default_level_config()
	if level_config == null:
		push_error("No level_config provided on %s" % name)
		return

	_unit_data_by_id = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	if _unit_data_by_id.is_empty():
		push_error("No unit data loaded from CSV: %s" % UNIT_DATA_CSV)
		return

	_apply_level_and_redraw()
	input_handler.grid = iso_grid
	_center_camera_to_map()

	if enable_level_edit_mode:
		if input_handler != null:
			input_handler.set_process_unhandled_input(false)
		_ensure_spawn_marker_layer()
		_setup_level_editor_ui()
		_refresh_spawn_preview_units()
		return
	elif input_handler != null:
		input_handler.set_process_unhandled_input(true)

	_spawn_units_from_config()
	battle_ui.battle_manager = battle_manager
	battle_manager.start_battle()

func _get_default_level_config() -> LevelConfigData:
	return null

func _input(event: InputEvent) -> void:
	if not enable_level_edit_mode:
		return
	if level_config == null:
		return
	if not (event is InputEventMouseButton):
		return

	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed:
		return
	if _is_pointer_on_editor_ui():
		return

	var cell = _mouse_to_cell()
	if not iso_grid.is_valid_cell(cell):
		return

	if mouse_event.button_index == MOUSE_BUTTON_LEFT:
		_apply_editor_action(cell)
		get_viewport().set_input_as_handled()
	elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
		_erase_editor_action(cell)
		get_viewport().set_input_as_handled()

func _is_pointer_on_editor_ui() -> bool:
	if _editor_panel == null:
		return false
	var hovered = get_viewport().gui_get_hovered_control()
	return hovered != null and _editor_panel.is_ancestor_of(hovered)

func _mouse_to_cell() -> Vector2i:
	var local_pos = iso_grid.to_local(get_global_mouse_position())
	return iso_grid.world_to_cell(local_pos)

func _apply_editor_action(cell: Vector2i) -> void:
	if editor_mode == 0:
		_paint_tile(cell)
		_apply_level_and_redraw()
		return

	if editor_mode == 3:
		_paint_surface(cell, brush_surface_id)
		_apply_level_and_redraw()
		return

	if brush_unit_id.is_empty():
		push_warning("Select a unit_id before placing spawn")
		return

	if editor_mode == 1:
		_set_spawn_point(level_config.player_spawns, brush_unit_id, cell, false)
	elif editor_mode == 2:
		_set_spawn_point(level_config.enemy_spawns, brush_unit_id, cell, true)
	_refresh_spawn_preview_units()

func _erase_editor_action(cell: Vector2i) -> void:
	if editor_mode == 0:
		# Erasing in tile mode now means hard reset to neutral baseline.
		# This avoids revealing legacy region defaults (e.g. mud/oil strips).
		_set_tile_override(cell, LevelTileData.TileType.NORMAL, 0, "none", Vector2i(1, 0))
		_apply_level_and_redraw()
		return

	if editor_mode == 3:
		_paint_surface(cell, "none")
		_apply_level_and_redraw()
		return

	if editor_mode == 1:
		_remove_spawn_at_cell(level_config.player_spawns, cell)
	elif editor_mode == 2:
		_remove_spawn_at_cell(level_config.enemy_spawns, cell)
	_refresh_spawn_preview_units()

func _paint_tile(cell: Vector2i) -> void:
	if brush_tile_type == LevelTileData.TileType.RAMP:
		_paint_ramp_tile(cell)
		return

	_set_tile_override(
		cell,
		brush_tile_type,
		clampi(brush_height, 0, 3),
		brush_surface_id.strip_edges(),
		_normalize_ramp_dir(brush_ramp_uphill_dir)
	)

func _paint_ramp_tile(cell: Vector2i) -> void:
	var tile = _find_tile_override(cell)
	var current_height = _get_effective_cell_height(cell)
	var dir = _normalize_ramp_dir(brush_ramp_uphill_dir)
	if tile != null and tile.tile_type == LevelTileData.TileType.RAMP:
		dir = _rotate_ramp_dir(tile.ramp_uphill_dir)
		brush_ramp_uphill_dir = dir
		_sync_ramp_dir_selection()

	_set_tile_override(cell, LevelTileData.TileType.RAMP, current_height, brush_surface_id.strip_edges(), dir)

func _paint_surface(cell: Vector2i, surface_id: String) -> void:
	var normalized_surface = surface_id.strip_edges()
	if normalized_surface.is_empty():
		normalized_surface = "none"

	var tile = _find_tile_override(cell)
	if tile != null:
		tile.surface_id = normalized_surface
		return

	if normalized_surface == "none":
		return

	_set_tile_override(
		cell,
		_get_effective_tile_type(cell),
		_get_effective_cell_height(cell),
		normalized_surface,
		_get_effective_ramp_dir(cell)
	)

func _get_effective_cell_height(cell: Vector2i) -> int:
	var tile = _find_tile_override(cell)
	if tile != null:
		return clampi(tile.height, 0, 3)
	if iso_grid != null and iso_grid.is_valid_cell(cell):
		return clampi(iso_grid.get_cell_height(cell), 0, 3)
	return clampi(brush_height, 0, 3)

func _get_effective_tile_type(cell: Vector2i) -> int:
	var tile = _find_tile_override(cell)
	if tile != null:
		return tile.tile_type
	if iso_grid != null and iso_grid.is_valid_cell(cell):
		if iso_grid.is_ramp_cell(cell):
			return LevelTileData.TileType.RAMP
		if iso_grid.is_obstacle_cell(cell):
			return LevelTileData.TileType.OBSTACLE
	return LevelTileData.TileType.NORMAL

func _get_effective_ramp_dir(cell: Vector2i) -> Vector2i:
	var tile = _find_tile_override(cell)
	if tile != null and tile.tile_type == LevelTileData.TileType.RAMP:
		return _normalize_ramp_dir(tile.ramp_uphill_dir)
	if iso_grid != null and iso_grid.is_valid_cell(cell) and iso_grid.is_ramp_cell(cell):
		return _normalize_ramp_dir(iso_grid.get_ramp_uphill_dir(cell))
	return _normalize_ramp_dir(brush_ramp_uphill_dir)

func _rotate_ramp_dir(dir: Vector2i) -> Vector2i:
	var normalized = _normalize_ramp_dir(dir)
	match normalized:
		Vector2i(1, 0):
			return Vector2i(0, 1)
		Vector2i(0, 1):
			return Vector2i(-1, 0)
		Vector2i(-1, 0):
			return Vector2i(0, -1)
		_:
			return Vector2i(1, 0)

func _set_tile_override(cell: Vector2i, tile_type: int, height: int, surface_id: String, ramp_dir: Vector2i) -> void:
	var tile = _find_tile_override(cell)
	if tile == null:
		tile = LevelTileData.new()
		tile.cell = cell
		level_config.tiles.append(tile)
	tile.tile_type = tile_type
	tile.height = height
	tile.surface_id = "none" if surface_id.is_empty() else surface_id
	tile.ramp_uphill_dir = ramp_dir

func _find_tile_override(cell: Vector2i):
	for tile in level_config.tiles:
		if tile != null and tile.cell == cell:
			return tile
	return null

func _remove_tile_override(cell: Vector2i) -> void:
	for i in range(level_config.tiles.size() - 1, -1, -1):
		var tile = level_config.tiles[i]
		if tile != null and tile.cell == cell:
			level_config.tiles.remove_at(i)

func _normalize_ramp_dir(dir: Vector2i) -> Vector2i:
	if abs(dir.x) + abs(dir.y) == 1:
		return dir
	return Vector2i(1, 0)

func _set_spawn_point(spawn_list: Array, unit_id: String, cell: Vector2i, allow_duplicate_unit_id: bool) -> void:
	# Keep cells unique; if a spawn already occupies this cell, replace that entry.
	_remove_spawn_at_cell(spawn_list, cell)

	if not allow_duplicate_unit_id:
		for spawn in spawn_list:
			if spawn != null and spawn.unit_id == unit_id:
				spawn.cell = cell
				return

	var new_spawn = LevelSpawnData.new()
	new_spawn.unit_id = unit_id
	new_spawn.cell = cell
	spawn_list.append(new_spawn)

func _remove_spawn_at_cell(spawn_list: Array, cell: Vector2i) -> void:
	for i in range(spawn_list.size() - 1, -1, -1):
		var spawn = spawn_list[i]
		if spawn != null and spawn.cell == cell:
			spawn_list.remove_at(i)

func _apply_level_and_redraw() -> void:
	LevelConfigRuntimeScript.apply_to_grid(iso_grid, level_config)
	iso_grid.draw_base_map()
	_draw_invalid_ramp_overlays()

func _spawn_units_from_config() -> void:
	for spawn in level_config.player_spawns:
		if spawn != null:
			_spawn_unit_by_id(spawn.unit_id, spawn.cell)
	for spawn in level_config.enemy_spawns:
		if spawn != null:
			_spawn_unit_by_id(spawn.unit_id, spawn.cell)

func _refresh_spawn_preview_units() -> void:
	_ensure_spawn_marker_layer()
	_clear_spawn_markers()
	_draw_spawn_markers(level_config.player_spawns, true)
	_draw_spawn_markers(level_config.enemy_spawns, false)

	for child in units_layer.get_children():
		child.queue_free()
	for spawn in level_config.player_spawns:
		if spawn != null:
			_spawn_unit_by_id(spawn.unit_id, spawn.cell)
	for spawn in level_config.enemy_spawns:
		if spawn != null:
			_spawn_unit_by_id(spawn.unit_id, spawn.cell)

func _center_camera_to_map() -> void:
	var p0 = iso_grid.cell_to_world(Vector2i(0, 0))
	var p1 = iso_grid.cell_to_world(Vector2i(iso_grid.map_width - 1, iso_grid.map_height - 1))
	camera.position = (p0 + p1) * 0.5
	if camera.has_method("refresh_limits"):
		camera.refresh_limits()

func _ensure_spawn_marker_layer() -> void:
	if _spawn_marker_layer != null and is_instance_valid(_spawn_marker_layer):
		return
	_spawn_marker_layer = Node2D.new()
	_spawn_marker_layer.name = "SpawnMarkerLayer"
	iso_grid.add_child(_spawn_marker_layer)
	_spawn_marker_layer.z_as_relative = false
	_spawn_marker_layer.z_index = 9999

func _ensure_invalid_ramp_layer() -> void:
	if _invalid_ramp_layer != null and is_instance_valid(_invalid_ramp_layer):
		return
	_invalid_ramp_layer = Node2D.new()
	_invalid_ramp_layer.name = "InvalidRampLayer"
	iso_grid.add_child(_invalid_ramp_layer)
	_invalid_ramp_layer.z_as_relative = false
	_invalid_ramp_layer.z_index = 600

func _clear_invalid_ramp_overlays() -> void:
	if _invalid_ramp_layer == null:
		return
	for child in _invalid_ramp_layer.get_children():
		child.queue_free()

func _draw_invalid_ramp_overlays() -> void:
	_ensure_invalid_ramp_layer()
	_clear_invalid_ramp_overlays()
	if not enable_level_edit_mode:
		return
	for tile in level_config.tiles:
		if tile == null:
			continue
		if tile.tile_type != LevelTileData.TileType.RAMP:
			continue
		if not iso_grid.is_valid_cell(tile.cell):
			continue
		if iso_grid.is_ramp_cell(tile.cell):
			continue
		_draw_invalid_ramp_marker(tile)

func _draw_invalid_ramp_marker(tile) -> void:
	if _invalid_ramp_layer == null:
		return
	var marker = Node2D.new()
	marker.position = iso_grid.cell_to_world(tile.cell)
	marker.z_as_relative = false
	marker.z_index = (tile.cell.x + tile.cell.y) * 4 - iso_grid.get_cell_height(tile.cell) * 2 + 8

	var poly = Polygon2D.new()
	poly.polygon = _build_ramp_polygon_local(_normalize_ramp_dir(tile.ramp_uphill_dir))
	poly.color = Color(0.78, 0.56, 0.28, 0.35)
	marker.add_child(poly)

	var cross = Line2D.new()
	cross.width = 2.0
	cross.default_color = Color(0.78, 0.12, 0.12, 0.8)
	cross.points = PackedVector2Array([
		Vector2(-10, -10),
		Vector2(10, 10),
		Vector2(0, 0),
		Vector2(-10, 10),
		Vector2(10, -10),
	])
	marker.add_child(cross)

	_invalid_ramp_layer.add_child(marker)

func _build_ramp_polygon_local(dir: Vector2i) -> PackedVector2Array:
	var hw = iso_grid.tile_width / 2.0
	var hh = iso_grid.tile_height / 2.0
	var v0 = Vector2(0, -hh)
	var v1 = Vector2(hw, 0)
	var v2 = Vector2(0, hh)
	var v3 = Vector2(-hw, 0)
	var step = iso_grid.elevation_step

	match dir:
		Vector2i(1, 0):
			return PackedVector2Array([v0, v1 - Vector2(0, step), v2 - Vector2(0, step), v3])
		Vector2i(-1, 0):
			return PackedVector2Array([v0 - Vector2(0, step), v1, v2, v3 - Vector2(0, step)])
		Vector2i(0, 1):
			return PackedVector2Array([v0, v1, v2 - Vector2(0, step), v3 - Vector2(0, step)])
		_:
			return PackedVector2Array([v0 - Vector2(0, step), v1 - Vector2(0, step), v2, v3])

func _clear_spawn_markers() -> void:
	if _spawn_marker_layer == null:
		return
	for child in _spawn_marker_layer.get_children():
		child.queue_free()

func _draw_spawn_markers(spawns: Array, is_player: bool) -> void:
	for spawn in spawns:
		if spawn == null or not iso_grid.is_valid_cell(spawn.cell):
			continue
		_draw_spawn_marker(spawn.cell, is_player)

func _draw_spawn_marker(cell: Vector2i, is_player: bool) -> void:
	if _spawn_marker_layer == null:
		return

	var color = PLAYER_SPAWN_MARKER_COLOR if is_player else ENEMY_SPAWN_MARKER_COLOR
	var marker = Node2D.new()
	marker.position = iso_grid.cell_to_world(cell)
	marker.z_as_relative = false
	marker.z_index = (cell.x + cell.y) * 4 + 24

	var shape = Polygon2D.new()
	if is_player:
		shape.polygon = PackedVector2Array([
			Vector2(0, -16),
			Vector2(12, 8),
			Vector2(-12, 8),
		])
	else:
		shape.polygon = PackedVector2Array([
			Vector2(-10, -10),
			Vector2(10, -10),
			Vector2(10, 10),
			Vector2(-10, 10),
		])
	shape.color = color
	marker.add_child(shape)

	var outline = Line2D.new()
	outline.width = 2.0
	outline.default_color = Color(0.05, 0.06, 0.08, 0.95)
	if is_player:
		outline.points = PackedVector2Array([
			Vector2(0, -16),
			Vector2(12, 8),
			Vector2(-12, 8),
		])
	else:
		outline.points = PackedVector2Array([
			Vector2(-10, -10),
			Vector2(10, -10),
			Vector2(10, 10),
			Vector2(-10, 10),
		])
	outline.closed = true
	marker.add_child(outline)

	_spawn_marker_layer.add_child(marker)

func _spawn_unit_by_id(unit_id: String, grid_pos: Vector2i) -> void:
	if not _unit_data_by_id.has(unit_id):
		push_warning("Unit id not found in CSV: %s" % unit_id)
		return
	_spawn_unit(_unit_data_by_id[unit_id], grid_pos)

func _spawn_unit(unit_data, grid_pos: Vector2i):
	if not iso_grid.is_valid_cell(grid_pos):
		return null
	var unit = UNIT_SCENE.instantiate()
	unit.data = unit_data
	unit.grid_pos = grid_pos
	unit.elevation_level = iso_grid.get_cell_height(grid_pos)
	unit.position = iso_grid.cell_to_world(grid_pos)

	units_layer.add_child(unit)
	unit.z_as_relative = false
	unit.z_index = (grid_pos.x + grid_pos.y) * 4 + unit.elevation_level * 2 + 1
	return unit

func _setup_level_editor_ui() -> void:
	var layer = CanvasLayer.new()
	add_child(layer)

	var panel = PanelContainer.new()
	panel.position = Vector2(12, 12)
	panel.custom_minimum_size = Vector2(340, 260)
	layer.add_child(panel)
	_editor_panel = panel

	var root = VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	panel.add_child(root)

	var title = Label.new()
	title.text = "Level Editor Mode"
	title.add_theme_font_size_override("font_size", 16)
	root.add_child(title)

	var mode_row = HBoxContainer.new()
	root.add_child(mode_row)
	var mode_label = Label.new()
	mode_label.text = "Mode"
	mode_row.add_child(mode_label)
	_editor_mode_option = OptionButton.new()
	_editor_mode_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_mode_option.add_item("Tile")
	_editor_mode_option.add_item("Player Spawn")
	_editor_mode_option.add_item("Enemy Spawn")
	_editor_mode_option.add_item("Surface")
	_editor_mode_option.select(editor_mode)
	_editor_mode_option.item_selected.connect(_on_editor_mode_selected)
	mode_row.add_child(_editor_mode_option)

	var unit_row = HBoxContainer.new()
	_editor_unit_row = unit_row
	root.add_child(unit_row)
	var unit_label = Label.new()
	unit_label.text = "Unit"
	unit_row.add_child(unit_label)
	_editor_unit_option = OptionButton.new()
	_editor_unit_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var unit_ids: Array[String] = []
	for id in _unit_data_by_id.keys():
		unit_ids.append(String(id))
	unit_ids.sort()
	for id in unit_ids:
		_editor_unit_option.add_item(id)
	if _editor_unit_option.item_count > 0:
		if brush_unit_id.is_empty():
			brush_unit_id = _editor_unit_option.get_item_text(0)
		var selected = unit_ids.find(brush_unit_id)
		_editor_unit_option.select(maxi(0, selected))
	_editor_unit_option.item_selected.connect(func(index: int): brush_unit_id = _editor_unit_option.get_item_text(index))
	unit_row.add_child(_editor_unit_option)

	var surface_row = HBoxContainer.new()
	_editor_surface_row = surface_row
	root.add_child(surface_row)
	var surface_label = Label.new()
	surface_label.text = "Surface"
	surface_row.add_child(surface_label)
	_editor_surface_option = OptionButton.new()
	_editor_surface_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var surface_ids = _get_available_surface_ids()
	if brush_surface_id.strip_edges().is_empty():
		brush_surface_id = "none"
	for surface_id in surface_ids:
		_editor_surface_option.add_item(surface_id)
	var selected_surface = surface_ids.find(brush_surface_id)
	_editor_surface_option.select(maxi(0, selected_surface))
	_editor_surface_option.item_selected.connect(func(index: int): brush_surface_id = _editor_surface_option.get_item_text(index))
	surface_row.add_child(_editor_surface_option)

	var height_row = HBoxContainer.new()
	_editor_height_row = height_row
	root.add_child(height_row)
	var height_label = Label.new()
	height_label.text = "Height"
	height_row.add_child(height_label)
	_editor_height_input = SpinBox.new()
	_editor_height_input.min_value = 0
	_editor_height_input.max_value = 3
	_editor_height_input.step = 1
	_editor_height_input.value = brush_height
	_editor_height_input.value_changed.connect(func(v: float): brush_height = int(v))
	height_row.add_child(_editor_height_input)

	var type_row = HBoxContainer.new()
	_editor_tile_type_row = type_row
	root.add_child(type_row)
	var type_label = Label.new()
	type_label.text = "Tile Type"
	type_row.add_child(type_label)
	_editor_tile_type_option = OptionButton.new()
	_editor_tile_type_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_tile_type_option.add_item("normal")
	_editor_tile_type_option.add_item("obstacle")
	_editor_tile_type_option.add_item("ramp")
	_editor_tile_type_option.select(brush_tile_type)
	_editor_tile_type_option.item_selected.connect(func(index: int):
		brush_tile_type = index
		_update_editor_ui_visibility()
	)
	type_row.add_child(_editor_tile_type_option)

	var ramp_row = HBoxContainer.new()
	_editor_ramp_row = ramp_row
	root.add_child(ramp_row)
	var ramp_label = Label.new()
	ramp_label.text = "Ramp Dir"
	ramp_row.add_child(ramp_label)
	_editor_ramp_dir_option = OptionButton.new()
	_editor_ramp_dir_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_ramp_dir_option.add_item("(1,0)")
	_editor_ramp_dir_option.add_item("(-1,0)")
	_editor_ramp_dir_option.add_item("(0,1)")
	_editor_ramp_dir_option.add_item("(0,-1)")
	_editor_ramp_dir_option.item_selected.connect(_on_ramp_dir_selected)
	ramp_row.add_child(_editor_ramp_dir_option)
	_sync_ramp_dir_selection()

	var button_row = HBoxContainer.new()
	root.add_child(button_row)

	var save_btn = Button.new()
	save_btn.text = "Save Config"
	save_btn.pressed.connect(_save_level_config)
	button_row.add_child(save_btn)

	var reload_btn = Button.new()
	reload_btn.text = "Reload Config"
	reload_btn.pressed.connect(_reload_level_config)
	button_row.add_child(reload_btn)

	var help = Label.new()
	_editor_help_label = help
	help.text = "Left Click: paint/place  |  Right Click: erase  |  Shift your brush with panel controls"
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(help)

	_update_editor_ui_visibility()

func _on_editor_mode_selected(index: int) -> void:
	editor_mode = index
	_update_editor_ui_visibility()

func _update_editor_ui_visibility() -> void:
	if _editor_unit_row == null:
		return

	var is_tile_mode = editor_mode == 0
	var is_player_spawn_mode = editor_mode == 1
	var is_enemy_spawn_mode = editor_mode == 2
	var is_surface_mode = editor_mode == 3
	var is_spawn_mode = is_player_spawn_mode or is_enemy_spawn_mode

	_editor_unit_row.visible = is_spawn_mode
	_editor_surface_row.visible = is_tile_mode or is_surface_mode
	_editor_height_row.visible = is_tile_mode
	_editor_tile_type_row.visible = is_tile_mode
	_editor_ramp_row.visible = is_tile_mode and brush_tile_type == LevelTileData.TileType.RAMP

	if _editor_help_label != null:
		if is_tile_mode:
			_editor_help_label.text = "Tile Mode: Left Click paint | Right Click erase tile override"
		elif is_surface_mode:
			_editor_help_label.text = "Surface Mode: Left Click paint surface | Right Click clear surface"
		elif is_player_spawn_mode:
			_editor_help_label.text = "Player Spawn Mode: Left Click place/move | Right Click remove"
		else:
			_editor_help_label.text = "Enemy Spawn Mode: Left Click place/move | Right Click remove"

func _get_available_surface_ids() -> Array[String]:
	var ids: Array[String] = ["none"]
	var dir = DirAccess.open("res://resources/surfaces")
	if dir == null:
		return ids
	var files = dir.get_files()
	files.sort()
	for file in files:
		if not file.begins_with("surface_"):
			continue
		if not file.ends_with(".tres"):
			continue
		var surface_id = file.trim_prefix("surface_").trim_suffix(".tres")
		if not surface_id.is_empty() and not ids.has(surface_id):
			ids.append(surface_id)
	return ids

func _on_ramp_dir_selected(index: int) -> void:
	match index:
		0:
			brush_ramp_uphill_dir = Vector2i(1, 0)
		1:
			brush_ramp_uphill_dir = Vector2i(-1, 0)
		2:
			brush_ramp_uphill_dir = Vector2i(0, 1)
		3:
			brush_ramp_uphill_dir = Vector2i(0, -1)

func _sync_ramp_dir_selection() -> void:
	if _editor_ramp_dir_option == null:
		return
	var idx = 0
	if brush_ramp_uphill_dir == Vector2i(-1, 0):
		idx = 1
	elif brush_ramp_uphill_dir == Vector2i(0, 1):
		idx = 2
	elif brush_ramp_uphill_dir == Vector2i(0, -1):
		idx = 3
	_editor_ramp_dir_option.select(idx)

func _save_level_config() -> void:
	if level_config.resource_path.is_empty():
		push_warning("Level config has no resource_path, cannot save")
		return
	var err = ResourceSaver.save(level_config, level_config.resource_path)
	if err != OK:
		push_error("Failed to save level config: %s (error=%d)" % [level_config.resource_path, err])
		return
	print("Level config saved: %s" % level_config.resource_path)

func _reload_level_config() -> void:
	if level_config.resource_path.is_empty():
		return
	var reloaded = ResourceLoader.load(level_config.resource_path)
	if reloaded == null:
		push_error("Failed to reload level config: %s" % level_config.resource_path)
		return
	level_config = reloaded
	_apply_level_and_redraw()
	_refresh_spawn_preview_units()
