## ElementalSurfaceTestScene.gd — 元素地表驗證場景
## 驗證 3.3 地表資料：移動成本、位移免疫與滑倒風險顯示

extends Node2D

@onready var battle_manager: Node = $BattleManager
@onready var iso_grid = $BattleManager/IsoGrid
@onready var units_layer: Node2D = $BattleManager/UnitsLayer
@onready var battle_ui = $BattleManager/BattleUI
@onready var input_handler = $GridInputHandler
@onready var camera: Camera2D = $Camera2D

@export var map_size: Vector2i = Vector2i(12, 12)

const UNIT_SCENE = preload("res://scenes/units/BattleUnit.tscn")
const UNIT_DATA_CSV = "res://resources/units/unit_data.csv"
const UnitDataCsvLoader = preload("res://scripts/units/UnitDataCsvLoader.gd")

var _unit_data_by_id: Dictionary = {}

func _ready() -> void:
	_apply_map_size()
	_setup_elemental_surface_test_map()
	iso_grid.draw_base_map()
	input_handler.grid = iso_grid
	_unit_data_by_id = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	if _unit_data_by_id.is_empty():
		push_error("No unit data loaded from CSV: %s" % UNIT_DATA_CSV)
		return

	_center_camera_to_map()

	# 玩家單位帶有推擊技能，可手動驗證泥沼位移免疫。
	_spawn_unit_by_id("player_eir", Vector2i(1, 2))
	_spawn_unit_by_id("player_lena", Vector2i(1, 4))
	_spawn_unit_by_id("enemy_warrior", Vector2i(5, 5))
	_spawn_unit_by_id("enemy_archer_scout", Vector2i(9, 8))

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
	rect.color = Color.ROYAL_BLUE if unit_data.team == 0 else Color.FIREBRICK
	unit.add_child(rect)

	units_layer.add_child(unit)
	unit.z_as_relative = false
	unit.z_index = (grid_pos.x + grid_pos.y) * 4 + unit.elevation_level * 2 + 1
	return unit

func _setup_elemental_surface_test_map() -> void:
	# 基礎地表
	_add_surface_block(Vector2i(1, 7), Vector2i(3, 9), "water")
	_add_surface_block(Vector2i(4, 7), Vector2i(6, 9), "fire")
	_add_surface_block(Vector2i(7, 7), Vector2i(9, 9), "mud")

	# 滑倒與滑行地表
	_add_surface_block(Vector2i(1, 1), Vector2i(3, 3), "oil")
	_add_surface_block(Vector2i(4, 1), Vector2i(6, 3), "ice")

	# 複合地表
	_add_surface_block(Vector2i(8, 1), Vector2i(10, 3), "electrified_water")
	_add_surface_block(Vector2i(1, 10), Vector2i(3, 11), "steam")

	# 中央泥沼位移測試線：將敵人推入此區可驗證位移免疫。
	for x in range(4, 8):
		iso_grid.set_cell_surface(Vector2i(x, 5), "mud")

	# 障礙牆用於滑行/擊退碰撞測試。
	for y in range(3, 7):
		iso_grid.set_obstacle(Vector2i(10, y))

func _add_surface_block(from_cell: Vector2i, to_cell: Vector2i, surface_id: String) -> void:
	for x in range(from_cell.x, to_cell.x + 1):
		for y in range(from_cell.y, to_cell.y + 1):
			iso_grid.set_cell_surface(Vector2i(x, y), surface_id)
