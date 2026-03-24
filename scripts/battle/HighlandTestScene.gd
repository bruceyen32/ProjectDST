## HighlandTestScene.gd — 高地與斜坡驗證場景
## 用於驗證 3 層高地可達性、四方向斜坡與繪圖層級

extends Node2D

@onready var battle_manager: Node = $BattleManager
@onready var iso_grid = $BattleManager/IsoGrid
@onready var units_layer: Node2D = $BattleManager/UnitsLayer
@onready var battle_ui = $BattleManager/BattleUI
@onready var input_handler = $GridInputHandler
@onready var camera: Camera2D = $Camera2D

@export var map_size: Vector2i = Vector2i(10, 10)

const UNIT_SCENE = preload("res://scenes/units/BattleUnit.tscn")
const UNIT_DATA_CSV = "res://resources/units/unit_data.csv"
const UnitDataCsvLoader = preload("res://scripts/units/UnitDataCsvLoader.gd")

var _unit_data_by_id: Dictionary = {}

func _ready() -> void:
	_apply_map_size()
	_setup_highland_test_terrain()
	iso_grid.draw_base_map()
	input_handler.grid = iso_grid
	_unit_data_by_id = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	if _unit_data_by_id.is_empty():
		push_error("No unit data loaded from CSV: %s" % UNIT_DATA_CSV)
		return

	_center_camera_to_map()

	# 測試圖只放玩家單位（無敵人），資料由 .tres 載入
	_spawn_unit_by_id("test_player_eir", Vector2i(2, 5))
	_spawn_unit_by_id("test_player_lena", Vector2i(5, 8))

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
	var unit = UNIT_SCENE.instantiate()
	unit.data = unit_data
	unit.grid_pos = grid_pos
	unit.elevation_level = iso_grid.get_cell_height(grid_pos)
	unit.position = iso_grid.cell_to_world(grid_pos)

	var rect = ColorRect.new()
	rect.size = Vector2(24, 32)
	rect.position = Vector2(-12, -32)
	rect.color = Color.ROYAL_BLUE
	unit.add_child(rect)

	units_layer.add_child(unit)
	unit.z_as_relative = false
	unit.z_index = (grid_pos.x + grid_pos.y) * 4 + unit.elevation_level * 2 + 1
	return unit

func _setup_highland_test_terrain() -> void:
	# Level 1 plateau
	var level_1 = [
		Vector2i(4, 4), Vector2i(4, 5), Vector2i(4, 6),
		Vector2i(5, 4), Vector2i(5, 5), Vector2i(5, 6),
		Vector2i(6, 4), Vector2i(6, 5), Vector2i(6, 6),
	]
	for cell in level_1:
		iso_grid.set_cell_height(cell, 1)

	# Level 2 plateau
	var level_2 = [
		Vector2i(7, 4), Vector2i(8, 4),
	]
	for cell in level_2:
		iso_grid.set_cell_height(cell, 2)

	# Level 3 peak (reachable)
	iso_grid.set_cell_height(Vector2i(9, 4), 3)

	# Four ramp directions (on level-0 to level-1 ring)
	# East-facing ramp: (2,5) -> (3,5 ramp) -> (4,5)
	iso_grid.set_ramp_cell(Vector2i(3, 5), Vector2i(1, 0))
	# West-facing ramp: (8,5) -> (7,5 ramp) -> (6,5)
	iso_grid.set_ramp_cell(Vector2i(7, 5), Vector2i(-1, 0))
	# South-facing ramp: (5,2) -> (5,3 ramp) -> (5,4)
	iso_grid.set_ramp_cell(Vector2i(5, 3), Vector2i(0, 1))
	# North-facing ramp: (5,8) -> (5,7 ramp) -> (5,6)
	iso_grid.set_ramp_cell(Vector2i(5, 7), Vector2i(0, -1))

	# Upper-level ramps to keep all 3 levels reachable
	# L1 -> L2: (5,4) -> (6,4 ramp) -> (7,4)
	iso_grid.set_ramp_cell(Vector2i(6, 4), Vector2i(1, 0))
	# L2 -> L3: (7,4) -> (8,4 ramp) -> (9,4)
	iso_grid.set_ramp_cell(Vector2i(8, 4), Vector2i(1, 0))
