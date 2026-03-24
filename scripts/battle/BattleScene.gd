## BattleScene.gd — 主戰鬥場景初始化
## 負責程序化產生地圖、放置單位並啟動戰鬥

extends Node2D

@onready var battle_manager: Node = $BattleManager
@onready var iso_grid = $BattleManager/IsoGrid
@onready var units_layer: Node2D = $BattleManager/UnitsLayer
@onready var battle_ui = $BattleManager/BattleUI
@onready var input_handler = $GridInputHandler
@onready var camera: Camera2D = $Camera2D

@export var map_size: Vector2i = Vector2i(10, 10)

# 單位場景（從編輯器 export 或直接 preload）
const UNIT_SCENE = preload("res://scenes/units/BattleUnit.tscn")
const UNIT_DATA_CSV = "res://resources/units/unit_data.csv"
const UnitDataCsvLoader = preload("res://scripts/units/UnitDataCsvLoader.gd")

var _unit_data_by_id: Dictionary = {}

# ── 預置單位資料（由資源檔讀取，方便企劃微調）──────────────────
func _ready() -> void:
	_apply_map_size()
	iso_grid.draw_base_map()
	input_handler.grid = iso_grid
	_unit_data_by_id = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	if _unit_data_by_id.is_empty():
		push_error("No unit data loaded from CSV: %s" % UNIT_DATA_CSV)
		return

	_center_camera_to_map()

	# 放置玩家單位
	_spawn_unit_by_id("player_eir", Vector2i(1, 4))
	_spawn_unit_by_id("player_lena", Vector2i(2, 6))

	# 放置敵方單位
	_spawn_unit_by_id("enemy_archer_fast", Vector2i(7, 3))
	_spawn_unit_by_id("enemy_warrior", Vector2i(8, 5))
	_spawn_unit_by_id("enemy_archer_scout", Vector2i(6, 7))

	# 連結 UI 與 BattleManager
	battle_ui.battle_manager = battle_manager

	# 添加障礙物（主戰鬥圖）
	_add_obstacles()

	# 啟動戰鬥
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

# ── 在場景中生成一個單位節點 ──────────────────────────────────
func _spawn_unit(unit_data, grid_pos: Vector2i):
	var unit = UNIT_SCENE.instantiate()
	unit.data = unit_data
	unit.grid_pos = grid_pos
	unit.elevation_level = iso_grid.get_cell_height(grid_pos)
	unit.position = iso_grid.cell_to_world(grid_pos)

	# 繪製程序化佔位方塊（代替精靈圖）
	var rect = ColorRect.new()
	rect.size = Vector2(24, 32)
	rect.position = Vector2(-12, -32)
	rect.color = Color.ROYAL_BLUE if unit_data.team == 0 else Color.FIREBRICK
	unit.add_child(rect)

	units_layer.add_child(unit)

	# z_index 依 y 軸排序（等距遮擋）
	unit.z_as_relative = false
	unit.z_index = (grid_pos.x + grid_pos.y) * 4 + unit.elevation_level * 2 + 1

	return unit

# ── 添加場景障礙物（牆壁測試）───────────────────────────────
func _add_obstacles() -> void:
	var obstacle_cells = [
		Vector2i(4, 3),
		Vector2i(4, 4),
		Vector2i(5, 4),
		Vector2i(3, 6),
		Vector2i(3, 7),
		Vector2i(6, 6),
	]

	for cell in obstacle_cells:
		iso_grid.set_obstacle(cell)
