## LargeMapTestScene.gd -- Large map validation scene (default 24x24).
## Designed for camera panning, non-square map sizing, and long-distance combat checks.

extends Node2D

@onready var battle_manager: Node = $BattleManager
@onready var iso_grid = $BattleManager/IsoGrid
@onready var units_layer: Node2D = $BattleManager/UnitsLayer
@onready var battle_ui = $BattleManager/BattleUI
@onready var input_handler = $GridInputHandler
@onready var camera: Camera2D = $Camera2D

@export var map_size: Vector2i = Vector2i(24, 24)

const UNIT_SCENE = preload("res://scenes/units/BattleUnit.tscn")
const UNIT_DATA_CSV = "res://resources/units/unit_data.csv"
const UnitDataCsvLoader = preload("res://scripts/units/UnitDataCsvLoader.gd")

var _unit_data_by_id: Dictionary = {}

func _ready() -> void:
	_apply_map_size()
	_setup_large_map_terrain()
	iso_grid.draw_base_map()
	input_handler.grid = iso_grid
	_unit_data_by_id = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	if _unit_data_by_id.is_empty():
		push_error("No unit data loaded from CSV: %s" % UNIT_DATA_CSV)
		return

	_center_camera_to_map()

	# Spread units to force long-range movement and camera panning checks.
	_spawn_unit_by_id("player_eir", Vector2i(2, 2))
	_spawn_unit_by_id("player_lena", Vector2i(4, 3))
	_spawn_unit_by_id("enemy_warrior", Vector2i(map_size.x - 4, map_size.y - 5))
	_spawn_unit_by_id("enemy_archer_scout", Vector2i(map_size.x - 3, map_size.y - 3))

	battle_ui.battle_manager = battle_manager
	battle_manager.start_battle()

func _apply_map_size() -> void:
	iso_grid.map_width = maxi(1, map_size.x)
	iso_grid.map_height = maxi(1, map_size.y)

func _center_camera_to_map() -> void:
	var p0 = iso_grid.cell_to_world(Vector2i(0, 0))
	var p1 = iso_grid.cell_to_world(Vector2i(iso_grid.map_width - 1, iso_grid.map_height - 1))
	camera.position = (p0 + p1) * 0.5
	if camera.has_method("refresh_limits"):
		camera.refresh_limits()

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

	var rect = ColorRect.new()
	rect.size = Vector2(24, 32)
	rect.position = Vector2(-12, -32)
	rect.color = Color.ROYAL_BLUE if unit_data.team == 0 else Color.FIREBRICK
	unit.add_child(rect)

	units_layer.add_child(unit)
	unit.z_as_relative = false
	unit.z_index = (grid_pos.x + grid_pos.y) * 4 + unit.elevation_level * 2 + 1
	return unit

func _setup_large_map_terrain() -> void:
	# Central mud belt for displacement and movement-cost checks.
	for x in range(3, iso_grid.map_width - 3):
		iso_grid.set_cell_surface(Vector2i(x, iso_grid.map_height / 2), "mud")

	# Left oil field for slip/ignite tests.
	for x in range(2, min(8, iso_grid.map_width - 1)):
		for y in range(6, min(12, iso_grid.map_height - 1)):
			iso_grid.set_cell_surface(Vector2i(x, y), "oil")

	# Right fire field for DoT tests.
	for x in range(max(iso_grid.map_width - 9, 1), iso_grid.map_width - 2):
		for y in range(max(iso_grid.map_height - 10, 1), iso_grid.map_height - 4):
			iso_grid.set_cell_surface(Vector2i(x, y), "fire")

	# Obstacle pillars to test panning and line traversal.
	for y in range(4, iso_grid.map_height - 4, 3):
		iso_grid.set_obstacle(Vector2i(iso_grid.map_width / 2 - 2, y))
		iso_grid.set_obstacle(Vector2i(iso_grid.map_width / 2 + 2, y))
