## IsoGrid.gd — 等距網格地圖管理器
## 負責等距座標轉換、移動範圍計算、高亮渲染

class_name IsoGrid
extends Node2D

@onready var EventBus: Node = get_node("/root/EventBus")

const GridDepthScript = preload("res://scripts/battle/GridDepth.gd")
const SurfaceData = preload("res://scripts/battle/SurfaceData.gd")
const SURFACE_WATER: SurfaceData = preload("res://resources/surfaces/surface_water.tres")
const SURFACE_FIRE: SurfaceData = preload("res://resources/surfaces/surface_fire.tres")
const SURFACE_MUD: SurfaceData = preload("res://resources/surfaces/surface_mud.tres")
const SURFACE_OIL: SurfaceData = preload("res://resources/surfaces/surface_oil.tres")
const SURFACE_ICE: SurfaceData = preload("res://resources/surfaces/surface_ice.tres")
const SURFACE_ELECTRIFIED_WATER: SurfaceData = preload("res://resources/surfaces/surface_electrified_water.tres")
const SURFACE_STEAM: SurfaceData = preload("res://resources/surfaces/surface_steam.tres")
const SURFACE_EXPLOSION: SurfaceData = preload("res://resources/surfaces/surface_explosion.tres")
const SURFACE_HOLY: SurfaceData = preload("res://resources/surfaces/surface_holy.tres")
const SURFACE_NONE := "none"
const TERRAIN_PLAINS := "plains"
const TERRAIN_BRUSH := "brush"
const TERRAIN_SAND := "sand"
const TERRAIN_SWAMP := "swamp"
const TERRAIN_DEEP_WATER := "deep_water"
const TERRAIN_CHASM := "chasm"
const TERRAIN_WALL := "wall"
const TERRAIN_MOUNTAIN := "mountain"

# ── 格子尺寸設定（等距菱形）─────────────────────────────────
@export var tile_width: int = 64
@export var tile_height: int = 32
@export var map_width: int = 10
@export var map_height: int = 10
@export var elevation_step: int = 18
@export_enum("4-way", "8-way") var movement_directions: int = 1
@export var fire_duration_rounds: int = 3
@export var ice_duration_rounds: int = 2
@export var electrified_water_duration_rounds: int = 2
@export var steam_duration_rounds: int = 3

# ── 子節點引用 ────────────────────────────────────────────────
@onready var tile_container: Node2D = $TileContainer
@onready var highlight_layer: Node2D = $HighlightLayer
var obstacle_layer: Node2D = null

# ── 格子阻擋狀態 ──────────────────────────────────────────────
# key: Vector2i，value: true = 不可通行（有障礙物或角色佔據）
var blocked_cells: Dictionary = {}
# key: Vector2i，value: BattleUnit（佔據這格的單位）
var unit_on_cell: Dictionary = {}
var obstacle_cells: Dictionary = {}
var terrain_height: Dictionary = {}
var ramp_cells: Dictionary = {}
var terrain_variant_map: Dictionary = {}
var cell_surfaces: Dictionary = {}
var surface_duration_rounds: Dictionary = {}
# A temporary ice surface made by freezing water returns to water when it expires.
# Ordinary ice has no entry here and simply clears on expiry.
var surface_expiry_restore_by_cell: Dictionary = {}
var electrified_water_overload_rounds: Dictionary = {}
var surface_catalog: Dictionary = {}
var object_map: Dictionary = {}  ## cell → object_type (int)
var temporary_block_cells: Dictionary = {}
var spawned_walls: Dictionary = {}  ## cell -> {"hp": int, "rounds": int}

# ── 高亮顏色定義 ──────────────────────────────────────────────
const COLOR_MOVE   := Color(0.2, 0.6, 1.0, 0.5)    # 藍色 = 可移動
const COLOR_ATTACK := Color(1.0, 0.2, 0.2, 0.5)    # 紅色 = 攻擊範圍
const COLOR_SKILL  := Color(0.8, 0.2, 1.0, 0.5)    # 紫色 = 技能範圍
const COLOR_SELECT := Color(1.0, 1.0, 0.0, 0.6)    # 黃色 = 選中單位
const COLOR_PATH      := Color(0.2, 1.0, 0.5, 0.4)    # 綠色 = 移動路徑
const COLOR_CURSOR    := Color(1.0, 1.0, 1.0, 0.3)    # 白色 = 游標懸停
const COLOR_MOVE_PREVIEW := Color(0.62, 0.82, 1.0, 0.38) # 淡青藍 = 移動預覽（單色）
const COLOR_MOVE_FREE := Color(0.2, 0.9, 0.3, 0.5)    # 綠 = 剩餘配額範圍（免費）
const COLOR_MOVE_1AP  := Color(0.95, 0.85, 0.1, 0.5)  # 黃 = 需追加 1 AP
const COLOR_MOVE_2AP  := Color(0.9, 0.45, 0.1, 0.5)   # 橘 = 需追加 2+ AP
const COLOR_MOVE_UNREACHABLE := Color(0.0, 0.0, 0.0, 0.3) # 黑半透 = 無法抵達（壓暗）
const COLOR_ATTACKABLE_ENEMY := Color(1.0, 0.25, 0.25, 0.45) # 淡紅 = 可攻擊到的敵人
const DIRS_4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DIRS_8: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

var _highlight_polys: Array = []                    # 追蹤繪製的 Polygon2D 節點
var _cursor_polys: Array = []                       # 游標高亮多邊形  
var _hovered_cell: Vector2i = Vector2i(-1, -1)     # 目前懸停格子
var cursor_enabled: bool = true                     # false = 不繪製懸停白框（營地模式用）
var _move_path_line: Line2D = null

# ─────────────────────────────────────────────────────────────
func _ready() -> void:
	_setup_surface_catalog()
	obstacle_layer = Node2D.new()
	obstacle_layer.name = "ObstacleLayer"
	obstacle_layer.y_sort_enabled = true
	add_child(obstacle_layer)
	move_child(obstacle_layer, highlight_layer.get_index())
	EventBus.tile_highlight_requested.connect(_on_highlight_requested)
	EventBus.tile_highlight_cleared.connect(clear_highlights)
	EventBus.cell_hovered.connect(_on_cell_hovered)

# ═══════════════════════════════════════════════════════════════
#  座標轉換函數
# ═══════════════════════════════════════════════════════════════

## 格子邏輯坐標 → 螢幕像素位置（菱形中心點）
func cell_to_world(cell: Vector2i) -> Vector2:
	var x = (cell.x - cell.y) * (tile_width / 2)
	var y = (cell.x + cell.y) * (tile_height / 2) - get_cell_height(cell) * elevation_step
	return Vector2(x, y)

## 螢幕像素位置 → 格子邏輯坐標（取整）
func world_to_cell(world: Vector2) -> Vector2i:
	var found = false
	var picked = Vector2i.ZERO
	var best_depth = -999999

	for x in range(map_width):
		for y in range(map_height):
			var cell = Vector2i(x, y)
			if Geometry2D.is_point_in_polygon(world, get_tile_polygon(cell)):
				var depth = (cell.x + cell.y) * 4 - get_cell_height(cell) * 2
				if depth > best_depth:
					best_depth = depth
					picked = cell
					found = true

	if found:
		return picked

	var fx = (world.x / (tile_width / 2.0) + world.y / (tile_height / 2.0)) / 2.0
	var fy = (world.y / (tile_height / 2.0) - world.x / (tile_width / 2.0)) / 2.0
	return Vector2i(roundi(fx), roundi(fy))

## 取得格子的菱形四邊頂點（用於繪製高亮多邊形）
func get_tile_polygon(cell: Vector2i) -> PackedVector2Array:
	var center = cell_to_world(cell)
	var hw = tile_width / 2.0
	var hh = tile_height / 2.0
	return PackedVector2Array([
		center + Vector2(0, -hh),
		center + Vector2(hw, 0),
		center + Vector2(0, hh),
		center + Vector2(-hw, 0),
	])

func get_all_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for x in range(map_width):
		for y in range(map_height):
			result.append(Vector2i(x, y))
	return result

# ═══════════════════════════════════════════════════════════════
#  格子狀態管理
# ═══════════════════════════════════════════════════════════════

func is_valid_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < map_width and cell.y >= 0 and cell.y < map_height

func is_walkable(cell: Vector2i) -> bool:
	return is_valid_cell(cell) and not obstacle_cells.has(cell) and not temporary_block_cells.has(cell) and not _is_cell_walk_blocked_by_terrain(cell, false) and not unit_on_cell.has(cell)

func _setup_surface_catalog() -> void:
	_register_surface(SURFACE_WATER)
	_register_surface(SURFACE_FIRE)
	_register_surface(SURFACE_MUD)
	_register_surface(SURFACE_OIL)
	_register_surface(SURFACE_ICE)
	_register_surface(SURFACE_ELECTRIFIED_WATER)
	_register_surface(SURFACE_STEAM)
	_register_surface(SURFACE_EXPLOSION)
	_register_surface(SURFACE_HOLY)

func _register_surface(surface: SurfaceData) -> void:
	if surface == null:
		return
	surface_catalog[surface.surface_id] = surface

func set_cell_surface(cell: Vector2i, surface_id: String, propagate_from_water: bool = true, override_duration_rounds: int = -1, expire_restore_surface_id: String = "") -> void:
	if not is_valid_cell(cell):
		return
	if get_cell_terrain_variant(cell) == TERRAIN_CHASM and surface_id != SURFACE_NONE and not surface_id.is_empty():
		return
	if surface_id == SURFACE_NONE or surface_id.is_empty():
		cell_surfaces.erase(cell)
		surface_duration_rounds.erase(cell)
		surface_expiry_restore_by_cell.erase(cell)
		electrified_water_overload_rounds.erase(cell)
		return
	if not surface_catalog.has(surface_id):
		push_warning("Unknown surface id: %s" % surface_id)
		return
	cell_surfaces[cell] = surface_id
	if override_duration_rounds > 0:
		surface_duration_rounds[cell] = override_duration_rounds
	elif surface_id == "fire":
		surface_duration_rounds[cell] = maxi(1, fire_duration_rounds)
	elif surface_id == "steam":
		surface_duration_rounds[cell] = maxi(1, steam_duration_rounds)
	elif surface_id == "electrified_water":
		surface_duration_rounds[cell] = maxi(1, electrified_water_duration_rounds)
	elif surface_id == "ice":
		surface_duration_rounds[cell] = maxi(1, ice_duration_rounds)
	else:
		surface_duration_rounds.erase(cell)
	if expire_restore_surface_id.is_empty():
		surface_expiry_restore_by_cell.erase(cell)
	else:
		surface_expiry_restore_by_cell[cell] = expire_restore_surface_id
	if surface_id != "electrified_water":
		electrified_water_overload_rounds.erase(cell)

	if surface_id == "water" and propagate_from_water:
		_propagate_electrified_water(cell)

func clear_cell_surface(cell: Vector2i) -> void:
	if is_valid_cell(cell):
		cell_surfaces.erase(cell)
		surface_duration_rounds.erase(cell)
		surface_expiry_restore_by_cell.erase(cell)
		electrified_water_overload_rounds.erase(cell)

func consume_ice_surface(cell: Vector2i) -> void:
	if get_cell_surface_id(cell) != "ice":
		return
	var restore_surface_id := String(surface_expiry_restore_by_cell.get(cell, ""))
	if restore_surface_id.is_empty():
		clear_cell_surface(cell)
	else:
		set_cell_surface(cell, restore_surface_id, false)

func clear_all_surfaces() -> void:
	cell_surfaces.clear()
	surface_duration_rounds.clear()
	surface_expiry_restore_by_cell.clear()
	electrified_water_overload_rounds.clear()
	temporary_block_cells.clear()

func reset_level_layout() -> void:
	clear_highlights()
	clear_all_surfaces()
	obstacle_cells.clear()
	terrain_height.clear()
	ramp_cells.clear()
	terrain_variant_map.clear()
	blocked_cells.clear()
	unit_on_cell.clear()
	object_map.clear()
	spawned_walls.clear()
	if obstacle_layer != null:
		for child in obstacle_layer.get_children():
			child.queue_free()

func get_cell_surface_id(cell: Vector2i) -> String:
	if not is_valid_cell(cell):
		return SURFACE_NONE
	return String(cell_surfaces.get(cell, SURFACE_NONE))

func get_surface_data(surface_id: String) -> SurfaceData:
	if surface_id == SURFACE_NONE:
		return null
	return surface_catalog.get(surface_id, null)

func get_cell_surface_data(cell: Vector2i) -> SurfaceData:
	return get_surface_data(get_cell_surface_id(cell))

func get_surface_move_multiplier(cell: Vector2i) -> float:
	var surface = get_cell_surface_data(cell)
	if surface == null:
		return 1.0
	return maxf(0.25, surface.move_cost_multiplier)

func is_displacement_blocked(cell: Vector2i) -> bool:
	var surface = get_cell_surface_data(cell)
	return surface != null and surface.displacement_immune

func get_cell_terrain_text(cell: Vector2i) -> String:
	if not is_valid_cell(cell):
		return "地形: 無效格"
	var variant = get_cell_terrain_variant(cell)
	var variant_name = _get_terrain_variant_display_name(variant)
	if is_obstacle_cell(cell):
		if has_spawned_wall(cell):
			return "地形: %s（召喚牆，不可通行）" % variant_name
		return "地形: %s（障礙物，不可通行）" % variant_name
	if is_ramp_cell(cell):
		return "地形: %s（斜坡，可通行）" % variant_name
	return "地形: %s" % variant_name

func get_cell_surface_text(cell: Vector2i) -> String:
	var surface = get_cell_surface_data(cell)
	if surface == null:
		return "地表: 一般地面"

	var lines: Array[String] = ["地表: %s" % surface.display_name]
	if not surface.description.is_empty():
		lines.append(surface.description)
	if surface.move_cost_multiplier != 1.0:
		lines.append("移動倍率 x%.1f" % surface.move_cost_multiplier)
	if surface.displacement_immune:
		lines.append("站位效果: 免疫位移")
	if surface.slip_chance > 0.0:
		lines.append("滑倒機率 %.0f%%" % (surface.slip_chance * 100.0))
	if surface.step_damage > 0:
		lines.append("踩踏傷害 %d" % surface.step_damage)
	if surface.surface_id == "fire" and surface_duration_rounds.has(cell):
		lines.append("剩餘回合 %d" % int(surface_duration_rounds[cell]))
	if surface.surface_id == "steam" and surface_duration_rounds.has(cell):
		lines.append("剩餘回合 %d" % int(surface_duration_rounds[cell]))
	if surface.surface_id == "electrified_water" and surface_duration_rounds.has(cell):
		lines.append("剩餘回合 %d" % int(surface_duration_rounds[cell]))
	if surface.surface_id == "ice" and surface_duration_rounds.has(cell):
		lines.append("剩餘回合 %d" % int(surface_duration_rounds[cell]))
	if surface.surface_id == "electrified_water" and is_electrified_water_overloaded(cell):
		lines.append("超載：入格額外 -1 AP")
	if surface.paralysis_chance > 0.0:
		lines.append("麻痺機率 %.0f%%（觸發時 -1 AP）" % (surface.paralysis_chance * 100.0))
	if surface.blocks_line_of_sight:
		lines.append("效果: 阻擋視線")
	if not surface.tags.is_empty():
		lines.append("標籤: %s" % ",".join(surface.tags))
	return "\n".join(lines)

func get_cell_hover_text(cell: Vector2i) -> String:
	var lines: Array[String] = []
	lines.append(get_cell_terrain_text(cell))
	lines.append("高度: %d" % get_cell_height(cell))
	var wall_text := get_spawned_wall_text(cell)
	if wall_text != "":
		lines.append(wall_text)
	lines.append(get_cell_surface_text(cell))
	return "\n".join(lines)

func get_spawned_wall_text(cell: Vector2i) -> String:
	if not has_spawned_wall(cell):
		return ""
	var wall: Dictionary = spawned_walls.get(cell, {}) as Dictionary
	if wall.is_empty():
		return ""
	var hp := int(wall.get("hp", 0))
	var rounds := int(wall.get("rounds", 0))
	return "牆體: HP %d / 剩餘回合 %d" % [hp, rounds]

func get_surface_hover_text(cell: Vector2i) -> String:
	# Backward-compatible wrapper.
	return get_cell_hover_text(cell)

func set_cell_height(cell: Vector2i, height: int) -> void:
	if not is_valid_cell(cell):
		return
	terrain_height[cell] = clampi(height, -1, 6)

func set_cell_terrain_variant(cell: Vector2i, terrain_variant: String) -> void:
	if not is_valid_cell(cell):
		return
	terrain_variant_map[cell] = _normalize_terrain_variant(terrain_variant)

func get_cell_terrain_variant(cell: Vector2i) -> String:
	if not is_valid_cell(cell):
		return TERRAIN_PLAINS
	return String(terrain_variant_map.get(cell, TERRAIN_PLAINS))

func get_terrain_ap_cost(cell: Vector2i) -> int:
	if get_cell_terrain_variant(cell) == TERRAIN_SWAMP:
		return 2
	return 1

func get_knockback_reduction(cell: Vector2i) -> int:
	if get_cell_terrain_variant(cell) == TERRAIN_SAND:
		return 1
	return 0

func is_terrain_displacement_immune(cell: Vector2i) -> bool:
	return get_cell_terrain_variant(cell) == TERRAIN_SWAMP

func _normalize_terrain_variant(terrain_variant: String) -> String:
	var normalized = terrain_variant.strip_edges()
	if normalized.is_empty():
		return TERRAIN_PLAINS
	match normalized:
		TERRAIN_PLAINS, TERRAIN_BRUSH, TERRAIN_SAND, TERRAIN_SWAMP, TERRAIN_DEEP_WATER, TERRAIN_CHASM, TERRAIN_WALL, TERRAIN_MOUNTAIN:
			return normalized
		_:
			return TERRAIN_PLAINS

func _get_terrain_variant_display_name(terrain_variant: String) -> String:
	match terrain_variant:
		TERRAIN_BRUSH:
			return "草叢"
		TERRAIN_SAND:
			return "沙地"
		TERRAIN_SWAMP:
			return "沼澤"
		TERRAIN_DEEP_WATER:
			return "深水"
		TERRAIN_CHASM:
			return "深淵"
		TERRAIN_WALL:
			return "高牆"
		TERRAIN_MOUNTAIN:
			return "山地"
		_:
			return "平原"

func _get_base_terrain_color(terrain_variant: String, is_even: bool) -> Color:
	match terrain_variant:
		TERRAIN_BRUSH:
			return Color(0.18, 0.37, 0.20, 1.0)
		TERRAIN_SAND:
			return Color(0.45, 0.39, 0.22, 1.0)
		TERRAIN_SWAMP:
			return Color(0.22, 0.26, 0.14, 1.0)
		TERRAIN_DEEP_WATER:
			return Color(0.13, 0.27, 0.43, 1.0)
		TERRAIN_CHASM:
			return Color(0.05, 0.05, 0.08, 1.0)
		TERRAIN_WALL:
			return Color(0.37, 0.39, 0.42, 1.0)
		TERRAIN_MOUNTAIN:
			return Color(0.28, 0.30, 0.27, 1.0)
		_:
			return Color(0.22, 0.31, 0.20, 1.0)

func get_cell_height(cell: Vector2i) -> int:
	if not is_valid_cell(cell):
		return 0
	return int(terrain_height.get(cell, 0))

func set_cell_object(cell: Vector2i, object_type: int) -> void:
	if is_valid_cell(cell):
		object_map[cell] = object_type

func clear_cell_object(cell: Vector2i) -> void:
	object_map.erase(cell)

func get_cell_object_type(cell: Vector2i) -> int:
	return int(object_map.get(cell, -1))

func has_cell_object(cell: Vector2i) -> bool:
	return object_map.has(cell)

func set_ramp_cell(cell: Vector2i, uphill_dir: Vector2i) -> void:
	if not is_valid_cell(cell):
		return
	if abs(uphill_dir.x) + abs(uphill_dir.y) != 1:
		return

	var low_cell = cell - uphill_dir
	var high_cell = cell + uphill_dir
	if not is_valid_cell(low_cell) or not is_valid_cell(high_cell):
		return

	var low_h = get_cell_height(low_cell)
	var cell_h = get_cell_height(cell)
	var high_h = get_cell_height(high_cell)

	# Case 1: standard ramp — entry cell is flat ground at the same height as this cell.
	var low_ok = (cell_h == low_h)
	# Case 2: chained ramp — the entry cell is itself a ramp going the same direction
	# one level lower (e.g. ramp 0→1 leading directly into this ramp 1→2).
	if not low_ok:
		low_ok = (ramp_cells.get(low_cell, Vector2i.ZERO) == uphill_dir) and (low_h == cell_h - 1)

	if not low_ok:
		return
	if high_h != cell_h + 1:
		return

	ramp_cells[cell] = uphill_dir

func is_ramp_cell(cell: Vector2i) -> bool:
	return ramp_cells.has(cell)

func get_ramp_uphill_dir(cell: Vector2i) -> Vector2i:
	if not ramp_cells.has(cell):
		return Vector2i.ZERO
	return ramp_cells[cell]

func is_obstacle_cell(cell: Vector2i) -> bool:
	if not is_valid_cell(cell):
		return false
	return obstacle_cells.has(cell)

func set_temporary_block(cell: Vector2i, rounds: int = 1) -> void:
	if not is_valid_cell(cell):
		return
	if rounds <= 0:
		return
	if obstacle_cells.has(cell):
		return
	temporary_block_cells[cell] = maxi(int(temporary_block_cells.get(cell, 0)), rounds)

func clear_temporary_block(cell: Vector2i) -> void:
	temporary_block_cells.erase(cell)

func is_temporary_blocked(cell: Vector2i) -> bool:
	if not is_valid_cell(cell):
		return false
	return temporary_block_cells.has(cell)

func advance_temporary_blocks_round() -> void:
	for cell in temporary_block_cells.keys().duplicate():
		var next_rounds := int(temporary_block_cells[cell]) - 1
		if next_rounds <= 0:
			temporary_block_cells.erase(cell)
		else:
			temporary_block_cells[cell] = next_rounds

func _ramp_allows_step(ramp_cell: Vector2i, other_cell: Vector2i) -> bool:
	if not ramp_cells.has(ramp_cell):
		return false
	var dir: Vector2i = ramp_cells[ramp_cell]
	return other_cell == ramp_cell + dir or other_cell == ramp_cell - dir

func _is_ramp_height_transition(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if not is_valid_cell(from_cell) or not is_valid_cell(to_cell):
		return false
	var from_h: int = get_cell_height(from_cell)
	var to_h: int = get_cell_height(to_cell)
	if abs(from_h - to_h) != 1:
		return false
	if ramp_cells.has(from_cell):
		var dir: Vector2i = ramp_cells[from_cell]
		return to_cell == from_cell + dir or to_cell == from_cell - dir
	if ramp_cells.has(to_cell):
		var dir_to: Vector2i = ramp_cells[to_cell]
		return from_cell == to_cell + dir_to or from_cell == to_cell - dir_to
	return false

func _can_traverse_terrain_only(from_cell: Vector2i, to_cell: Vector2i, can_fly: bool = false) -> bool:
	if not is_valid_cell(from_cell) or not is_valid_cell(to_cell):
		return false
	if obstacle_cells.has(to_cell):
		return false
	if temporary_block_cells.has(to_cell):
		return false
	if _is_cell_walk_blocked_by_terrain(to_cell, can_fly):
		return false
	if can_fly:
		return true
	if is_ramp_cell(from_cell) and not _ramp_allows_step(from_cell, to_cell):
		return false
	if is_ramp_cell(to_cell) and not _ramp_allows_step(to_cell, from_cell):
		return false
	var from_h = get_cell_height(from_cell)
	var to_h = get_cell_height(to_cell)
	if from_h == to_h:
		return true
	if abs(from_h - to_h) != 1:
		return false
	return _is_ramp_height_transition(from_cell, to_cell)

func _get_move_directions() -> Array[Vector2i]:
	return DIRS_8 if movement_directions == 1 else DIRS_4

func _is_ally_occupant_for_mover(occupant, ignore_unit) -> bool:
	if occupant == null or ignore_unit == null:
		return false
	if not is_instance_valid(occupant) or not is_instance_valid(ignore_unit):
		return false
	if occupant == ignore_unit:
		return false
	if occupant.data == null or ignore_unit.data == null:
		return false
	return occupant.data.team == ignore_unit.data.team

func _can_unit_fly(unit) -> bool:
	if unit == null:
		return false
	if not is_instance_valid(unit):
		return false
	if unit.data == null:
		return false
	return bool(unit.data.is_flying)

func _is_cell_walk_blocked_by_terrain(cell: Vector2i, can_fly: bool) -> bool:
	var terrain_variant = get_cell_terrain_variant(cell)
	if terrain_variant == TERRAIN_DEEP_WATER or terrain_variant == TERRAIN_CHASM:
		return not can_fly
	return false

func can_traverse(from_cell: Vector2i, to_cell: Vector2i, ignore_unit = null, allow_pass_through_allies: bool = false) -> bool:
	var can_fly = _can_unit_fly(ignore_unit)
	var delta = to_cell - from_cell
	if delta == Vector2i.ZERO:
		return false
	if abs(delta.x) > 1 or abs(delta.y) > 1:
		return false
	if movement_directions == 0 and abs(delta.x) + abs(delta.y) != 1:
		return false
	if movement_directions == 1 and abs(delta.x) + abs(delta.y) > 2:
		return false

	if not is_valid_cell(to_cell):
		return false
	if obstacle_cells.has(to_cell):
		return false
	if temporary_block_cells.has(to_cell):
		return false
	if _is_cell_walk_blocked_by_terrain(to_cell, can_fly):
		return false

	# 對角移動防穿牆：若任一相鄰正交格是障礙物，禁止斜向穿越
	if abs(delta.x) == 1 and abs(delta.y) == 1:
		var ortho_a = from_cell + Vector2i(delta.x, 0)
		var ortho_b = from_cell + Vector2i(0, delta.y)
		if (is_valid_cell(ortho_a) and obstacle_cells.has(ortho_a)) \
		or (is_valid_cell(ortho_b) and obstacle_cells.has(ortho_b)):
			return false
		# 對角移動需至少存在一條可行的正交兩步路徑，避免斜坡/高地對角卡角穿越。
		var via_a: bool = _can_traverse_terrain_only(from_cell, ortho_a, can_fly) and _can_traverse_terrain_only(ortho_a, to_cell, can_fly)
		var via_b: bool = _can_traverse_terrain_only(from_cell, ortho_b, can_fly) and _can_traverse_terrain_only(ortho_b, to_cell, can_fly)
		if not (via_a or via_b):
			return false

	# 斜坡格有方向性：只能沿斜坡軸線進出，禁止側向進入/離開
	if is_ramp_cell(from_cell) and not _ramp_allows_step(from_cell, to_cell):
		return false
	if is_ramp_cell(to_cell) and not _ramp_allows_step(to_cell, from_cell):
		return false

	var occupant = get_unit_on_cell(to_cell)
	if occupant != null and occupant != ignore_unit:
		if not (allow_pass_through_allies and _is_ally_occupant_for_mover(occupant, ignore_unit)):
			return false

	return _can_traverse_terrain_only(from_cell, to_cell, can_fly)

func set_obstacle(cell: Vector2i) -> void:
	if is_valid_cell(cell):
		obstacle_cells[cell] = true
		blocked_cells[cell] = true
		_render_obstacle(cell)

func remove_obstacle(cell: Vector2i, redraw: bool = true) -> void:
	if not is_valid_cell(cell):
		return
	if not obstacle_cells.has(cell):
		return
	obstacle_cells.erase(cell)
	if unit_on_cell.has(cell):
		blocked_cells[cell] = true
	else:
		blocked_cells.erase(cell)
	if redraw:
		draw_base_map()

func set_spawned_wall(cell: Vector2i, hp: int = 2, rounds: int = 3) -> void:
	if not is_valid_cell(cell):
		return
	if hp <= 0 or rounds <= 0:
		return
	set_obstacle(cell)
	spawned_walls[cell] = {
		"hp": hp,
		"rounds": rounds,
	}

func has_spawned_wall(cell: Vector2i) -> bool:
	if not is_valid_cell(cell):
		return false
	return spawned_walls.has(cell)

func damage_spawned_wall(cell: Vector2i, damage: int) -> Dictionary:
	var result := {
		"hit": false,
		"destroyed": false,
		"hp": 0,
		"rounds": 0,
	}
	if not has_spawned_wall(cell):
		return result
	var wall: Dictionary = (spawned_walls[cell] as Dictionary).duplicate(true)
	var applied := maxi(1, damage)
	wall["hp"] = maxi(0, int(wall.get("hp", 0)) - applied)
	result["hit"] = true
	result["hp"] = int(wall.get("hp", 0))
	result["rounds"] = int(wall.get("rounds", 0))
	if int(wall.get("hp", 0)) <= 0:
		spawned_walls.erase(cell)
		remove_obstacle(cell, false)
		result["destroyed"] = true
		draw_base_map()
	else:
		spawned_walls[cell] = wall
	return result

func advance_spawned_walls_round() -> void:
	var changed := false
	for cell in spawned_walls.keys().duplicate():
		var wall: Dictionary = (spawned_walls[cell] as Dictionary).duplicate(true)
		var next_rounds := int(wall.get("rounds", 0)) - 1
		if next_rounds <= 0:
			spawned_walls.erase(cell)
			remove_obstacle(cell, false)
			changed = true
		else:
			wall["rounds"] = next_rounds
			spawned_walls[cell] = wall
	if changed:
		draw_base_map()

func _render_obstacle(cell: Vector2i) -> void:
	var center = cell_to_world(cell)
	var hw = tile_width / 2.0
	var hh = tile_height / 2.0
	var wall_height = 26.0
	var h = get_cell_height(cell)

	var block = Node2D.new()
	block.position = center
	block.z_as_relative = false
	block.z_index = GridDepthScript.obstacle(cell, h)

	var top = Polygon2D.new()
	top.polygon = PackedVector2Array([
		Vector2(0, -hh - wall_height),
		Vector2(hw, -wall_height),
		Vector2(0, hh - wall_height),
		Vector2(-hw, -wall_height),
	])
	top.color = Color(0.62, 0.66, 0.7, 1.0)
	block.add_child(top)

	var left_face = Polygon2D.new()
	left_face.polygon = PackedVector2Array([
		Vector2(-hw, -wall_height),
		Vector2(0, hh - wall_height),
		Vector2(0, hh),
		Vector2(-hw, 0),
	])
	left_face.color = Color(0.34, 0.38, 0.42, 1.0)
	block.add_child(left_face)

	var right_face = Polygon2D.new()
	right_face.polygon = PackedVector2Array([
		Vector2(hw, -wall_height),
		Vector2(0, hh - wall_height),
		Vector2(0, hh),
		Vector2(hw, 0),
	])
	right_face.color = Color(0.26, 0.3, 0.34, 1.0)
	block.add_child(right_face)

	var outline = Line2D.new()
	outline.points = PackedVector2Array([
		Vector2(0, -hh - wall_height),
		Vector2(hw, -wall_height),
		Vector2(0, hh - wall_height),
		Vector2(-hw, -wall_height),
	])
	outline.closed = true
	outline.width = 1.5
	outline.default_color = Color(0.1, 0.1, 0.12, 0.9)
	block.add_child(outline)

	obstacle_layer.add_child(block)

func set_unit_on_cell(cell: Vector2i, unit) -> void:
	if unit:
		unit_on_cell[cell] = unit
		blocked_cells[cell] = true
	else:
		unit_on_cell.erase(cell)
		if obstacle_cells.has(cell):
			blocked_cells[cell] = true
		else:
			blocked_cells.erase(cell)

func get_unit_on_cell(cell: Vector2i):
	return unit_on_cell.get(cell, null)

func _get_path_terrain_penalty(cell: Vector2i) -> int:
	var surface = get_cell_surface_data(cell)
	if surface == null:
		return 0
	var penalty = 0
	if surface.move_cost_multiplier > 1.0:
		penalty += maxi(1, ceili((surface.move_cost_multiplier - 1.0) * 10.0))
	if surface.slip_chance > 0.0:
		penalty += maxi(1, ceili(surface.slip_chance * 10.0))
	if surface.step_damage > 0:
		penalty += surface.step_damage
	return penalty

func find_path(origin: Vector2i, destination: Vector2i, ignore_unit = null, allow_pass_through_allies: bool = false) -> Array[Vector2i]:
	var can_fly = _can_unit_fly(ignore_unit)
	if origin == destination:
		return []
	if not is_valid_cell(destination):
		return []
	if obstacle_cells.has(destination):
		return []
	if temporary_block_cells.has(destination):
		return []
	if _is_cell_walk_blocked_by_terrain(destination, can_fly):
		return []
	var destination_occupant = get_unit_on_cell(destination)
	if destination_occupant != null and destination_occupant != ignore_unit:
		return []

	var best_cost: Dictionary = {origin: 0}
	var came_from: Dictionary = {}
	var open: Array[Vector2i] = [origin]
	var directions = _get_move_directions()

	while not open.is_empty():
		var best_idx := 0
		var current: Vector2i = open[0]
		var current_cost: int = int(best_cost[current])
		for i in range(1, open.size()):
			var candidate: Vector2i = open[i]
			var candidate_cost: int = int(best_cost[candidate])
			if candidate_cost < current_cost:
				best_idx = i
				current = candidate
				current_cost = candidate_cost
		open.remove_at(best_idx)

		if current == destination:
			break

		for direction in directions:
			var next = current + direction
			if not can_traverse(current, next, ignore_unit, allow_pass_through_allies):
				continue

			var step_cost = get_step_buffer_cost(current, next)
			var new_cost = current_cost + step_cost
			if best_cost.has(next) and int(best_cost[next]) <= new_cost:
				continue

			best_cost[next] = new_cost
			came_from[next] = current
			if not open.has(next):
				open.append(next)

	if not came_from.has(destination):
		return []

	var path: Array[Vector2i] = []
	var step = destination
	while step != origin:
		path.push_front(step)
		step = came_from[step]
	return path

# ═══════════════════════════════════════════════════════════════
#  BFS 尋路（AP 驅動）
# ═══════════════════════════════════════════════════════════════

## 計算從 from_cell 移動到 to_cell 消耗的移動配額格數（爬坡額外 +1）
func get_step_buffer_cost(from_cell: Vector2i, to_cell: Vector2i) -> int:
	var from_h = get_cell_height(from_cell)
	var to_h = get_cell_height(to_cell)
	var base_cost = 1
	if to_h > from_h:
		base_cost = 2  # 爬坡額外 +1
	var move_multiplier = get_surface_move_multiplier(to_cell)
	return maxi(1, ceili(float(base_cost) * move_multiplier))

## 向下相容別名
func get_step_ap_cost(from_cell: Vector2i, to_cell: Vector2i) -> int:
	return get_step_buffer_cost(from_cell, to_cell)

## 取得從 origin 出發，最多花費 max_ap AP 的所有可達格子（爬坡 +1 AP）
## ignore_unit: 排除的單位自身（不把自己視為阻擋）
func get_reachable_cells(origin: Vector2i, max_ap: int, ignore_unit = null, allow_pass_through_allies: bool = false) -> Array[Vector2i]:
	var reachable: Array[Vector2i] = []
	# 記錄抵達每格的最低 AP 花費，初始全部設為無限大
	var best_cost: Dictionary = {origin: 0}
	var queue: Array = [[origin, 0]]
	var directions = _get_move_directions()

	while queue.size() > 0:
		var current = queue.pop_front()
		var cell: Vector2i = current[0]
		var ap_spent: int = current[1]

		if ap_spent > 0:
			var occupant = get_unit_on_cell(cell)
			if (occupant == null or occupant == ignore_unit) and not reachable.has(cell):
				reachable.append(cell)

		for dir in directions:
			var next = cell + dir
			if not can_traverse(cell, next, ignore_unit, allow_pass_through_allies):
				continue
			var step_cost = get_step_buffer_cost(cell, next)
			var new_cost = ap_spent + step_cost
			if new_cost > max_ap:
				continue
			if best_cost.has(next) and best_cost[next] <= new_cost:
				continue
			best_cost[next] = new_cost
			queue.append([next, new_cost])

	return reachable

## AP 批發制可達範圍（GDD 3.6）
## 回傳 Dictionary { cell: ap_tier } 每格的層級：0=免費, 1=多 1 AP, 2=多 2+ AP
## buffer: 目前剩餘移動配額；move_rate: 每 1 AP 購買的配額格數；max_ap: 可用 AP
func get_reachable_tiered(origin: Vector2i, buffer: int, move_rate: int,
		max_ap: int, ignore_unit = null, allow_pass_through_allies: bool = false) -> Dictionary:
	var max_buf_cost: int = buffer + max_ap * move_rate
	var best_buf: Dictionary = {origin: 0}
	var queue: Array = [[origin, 0]]
	var result: Dictionary = {}
	var directions = _get_move_directions()

	while queue.size() > 0:
		var item = queue.pop_front()
		var cell: Vector2i = item[0]
		var buf_cost: int = item[1]

		if buf_cost > 0:
			var ap_tier: int = 0
			if buf_cost > buffer:
				var shortfall = buf_cost - buffer
				ap_tier = mini((shortfall + move_rate - 1) / move_rate, 2)
			var occupant = get_unit_on_cell(cell)
			if (occupant == null or occupant == ignore_unit) and (not result.has(cell) or int(result[cell]) > ap_tier):
				result[cell] = ap_tier

		for dir in directions:
			var next = cell + dir
			if not can_traverse(cell, next, ignore_unit, allow_pass_through_allies):
				continue
			var step_cost = get_step_buffer_cost(cell, next)
			var new_buf_cost = buf_cost + step_cost
			if new_buf_cost > max_buf_cost:
				continue
			if best_buf.has(next) and int(best_buf[next]) <= new_buf_cost:
				continue
			best_buf[next] = new_buf_cost
			queue.append([next, new_buf_cost])

	return result

## AP 批發制：以單一淡色繪製移動預覽（視覺簡化）
## tiered: { cell: ap_tier } 僅使用 keys 當作可移動範圍
func highlight_move_tiered(tiered: Dictionary) -> void:
	var cells: Array = tiered.keys()
	highlight_cells(cells, COLOR_MOVE_PREVIEW)

## 取得以 origin 為中心，曼哈頓距離 <= max_range 的所有格子（技能/攻擊範圍用）
func get_cells_in_range(origin: Vector2i, max_range: int, min_range: int = 1) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for dx in range(-max_range, max_range + 1):
		for dy in range(-max_range, max_range + 1):
			var dist = abs(dx) + abs(dy)
			if dist >= min_range and dist <= max_range:
				var cell = origin + Vector2i(dx, dy)
				if is_valid_cell(cell):
					result.append(cell)
	return result

## 取得以 origin 為中心，8 方向距離（Chebyshev）<= max_range 的所有格子
## 用於近戰普攻：對角也算 1 格
func get_cells_in_range_8(origin: Vector2i, max_range: int, min_range: int = 1) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for dx in range(-max_range, max_range + 1):
		for dy in range(-max_range, max_range + 1):
			var dist = maxi(abs(dx), abs(dy))
			if dist >= min_range and dist <= max_range:
				var cell = origin + Vector2i(dx, dy)
				if is_valid_cell(cell):
					result.append(cell)
	return result

## 取得以 origin 為中心，半徑 radius 的 AoE 格（含中心）
func get_aoe_cells(origin: Vector2i, radius: int) -> Array[Vector2i]:
	return get_cells_in_range(origin, radius, 0)

func get_line_cells(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not is_valid_cell(from_cell) or not is_valid_cell(to_cell):
		return result

	var steps = maxi(abs(to_cell.x - from_cell.x), abs(to_cell.y - from_cell.y))
	if steps == 0:
		result.append(from_cell)
		return result

	for i in range(steps + 1):
		var t = float(i) / float(steps)
		var x = roundi(lerpf(float(from_cell.x), float(to_cell.x), t))
		var y = roundi(lerpf(float(from_cell.y), float(to_cell.y), t))
		var cell = Vector2i(x, y)
		if is_valid_cell(cell) and (result.is_empty() or result[result.size() - 1] != cell):
			result.append(cell)
	return result

func has_linear_trajectory_line_of_sight(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if not is_valid_cell(from_cell) or not is_valid_cell(to_cell):
		return false
	if from_cell == to_cell:
		return true

	var shot_height = get_cell_height(from_cell)
	var line_cells = get_line_cells(from_cell, to_cell)
	if line_cells.size() <= 2:
		return true

	for i in range(1, line_cells.size() - 1):
		var cell = line_cells[i]
		if is_obstacle_cell(cell):
			return false
		if get_cell_height(cell) > shot_height:
			return false
		var surface = get_cell_surface_data(cell)
		if surface != null and surface.blocks_line_of_sight:
			return false
	return true

func has_ranged_target_line_of_sight(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if not has_linear_trajectory_line_of_sight(from_cell, to_cell):
		return false
	var target_surface = get_cell_surface_data(to_cell)
	if target_surface != null and target_surface.blocks_line_of_sight:
		return false
	return true

# ═══════════════════════════════════════════════════════════════
#  高亮繪製
# ═══════════════════════════════════════════════════════════════

## 取得格子的顯示多邊形：斜坡格回傳斜面，其他格回傳菱形頂面
func get_display_polygon(cell: Vector2i) -> PackedVector2Array:
	if is_ramp_cell(cell):
		return _get_ramp_polygon(cell, ramp_cells[cell])
	return get_tile_polygon(cell)

func highlight_cells(cells: Array, color: Color) -> void:
	var sorted_cells: Array = cells.duplicate()
	sorted_cells.sort_custom(func(a, b):
		var cell_a: Vector2i = a
		var cell_b: Vector2i = b
		var ha = get_cell_height(cell_a)
		var hb = get_cell_height(cell_b)
		if ha != hb:
			return ha > hb
		return (cell_a.x + cell_a.y) > (cell_b.x + cell_b.y)
	)

	var occluders: Array = []
	for cell in sorted_cells:
		var base_poly: PackedVector2Array = get_display_polygon(cell)
		var visible_parts: Array = [base_poly]

		for occ in occluders:
			var clipped_parts: Array = []
			for part in visible_parts:
				var diff = Geometry2D.clip_polygons(part, occ)
				for piece in diff:
					clipped_parts.append(piece)
			visible_parts = clipped_parts
			if visible_parts.is_empty():
				break

		for piece in visible_parts:
			var poly = Polygon2D.new()
			poly.polygon = piece
			poly.color = color
			poly.z_as_relative = false
			poly.z_index = GridDepthScript.highlight(cell, get_cell_height(cell))
			highlight_layer.add_child(poly)
			_highlight_polys.append(poly)

		occluders.append(base_poly)

func clear_highlights() -> void:
	for poly in _highlight_polys:
		if is_instance_valid(poly):
			poly.queue_free()
	_highlight_polys.clear()
	clear_path_preview()

## 清除游標高亮
func _clear_cursor_highlight() -> void:
	for poly in _cursor_polys:
		if is_instance_valid(poly):
			poly.queue_free()
	_cursor_polys.clear()

## 繪製移動路徑預覽白線
func draw_path_preview(cells: Array) -> void:
	clear_path_preview()
	if cells.is_empty():
		return
	var points := PackedVector2Array()
	var max_z := 0
	for cell in cells:
		var center := cell_to_world(cell)
		points.append(center)
		var z := GridDepthScript.obstacle(cell, get_cell_height(cell))
		if z > max_z:
			max_z = z
	var line := Line2D.new()
	line.name = "MovePathPreview"
	line.points = points
	line.width = 2.0
	line.default_color = Color.WHITE
	line.z_as_relative = false
	line.z_index = max_z + 10
	line.sharp_limit = 0.0
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	highlight_layer.add_child(line)
	_move_path_line = line

func clear_path_preview() -> void:
	if _move_path_line != null and is_instance_valid(_move_path_line):
		_move_path_line.queue_free()
	_move_path_line = null

## 根據 EventBus 訊號繪製高亮
func _on_highlight_requested(cells: Array, mode: String) -> void:
	var color := Color.WHITE
	match mode:
		"move":   color = COLOR_MOVE
		"attack": color = COLOR_ATTACK
		"skill":  color = COLOR_SKILL
		"select": color = COLOR_SELECT
		"path":   color = COLOR_PATH
		"move_unreachable": color = COLOR_MOVE_UNREACHABLE
		"jump_down": color = Color(0.66, 0.38, 0.95, 0.72)
		"attackable_enemy": color = COLOR_ATTACKABLE_ENEMY
	append_highlight_cells(cells, color)

func append_highlight_cells(cells: Array, color: Color) -> void:
	var sorted_cells: Array = cells.duplicate()
	sorted_cells.sort_custom(func(a, b):
		var cell_a: Vector2i = a
		var cell_b: Vector2i = b
		var height_a := get_cell_height(cell_a)
		var height_b := get_cell_height(cell_b)
		if height_a != height_b:
			return height_a > height_b
		return (cell_a.x + cell_a.y) > (cell_b.x + cell_b.y)
	)
	var occluders: Array = []
	for cell in sorted_cells:
		var base_poly: PackedVector2Array = get_display_polygon(cell)
		var visible_parts: Array = [base_poly]
		for occ in occluders:
			var clipped_parts: Array = []
			for part in visible_parts:
				for piece in Geometry2D.clip_polygons(part, occ):
					clipped_parts.append(piece)
			visible_parts = clipped_parts
			if visible_parts.is_empty():
				break
		for piece in visible_parts:
			var poly = Polygon2D.new()
			poly.polygon = piece
			poly.color = color
			poly.z_as_relative = false
			poly.z_index = GridDepthScript.highlight(cell, get_cell_height(cell))
			highlight_layer.add_child(poly)
			_highlight_polys.append(poly)
		occluders.append(base_poly)

## 游標懸停格子
func _on_cell_hovered(cell: Vector2i) -> void:
	_hovered_cell = cell
	if not cursor_enabled:
		return
	_clear_cursor_highlight()
	var poly = get_display_polygon(cell)
	var line = Line2D.new()
	line.points = poly
	line.closed = true
	line.width = 2.0
	line.default_color = Color.WHITE
	line.z_as_relative = false
	line.z_index = GridDepthScript.cursor(cell, get_cell_height(cell))
	highlight_layer.add_child(line)
	_cursor_polys.append(line)

# ═══════════════════════════════════════════════════════════════
#  初始地圖繪製
# ═══════════════════════════════════════════════════════════════

## 用程序化方式繪製棋盤格地圖
func draw_base_map() -> void:
	for child in tile_container.get_children():
		child.queue_free()
	for child in obstacle_layer.get_children():
		child.queue_free()

	for x in range(map_width):
		for y in range(map_height):
			var cell = Vector2i(x, y)
			var h = get_cell_height(cell)
			var poly = Polygon2D.new()
			poly.polygon = get_tile_polygon(cell)
			var is_even = (x + y) % 2 == 0
			var base_color = _get_base_terrain_color(get_cell_terrain_variant(cell), is_even)
			if is_ramp_cell(cell):
				base_color = Color(0.45, 0.32, 0.18, 1.0)
			var surface = get_cell_surface_data(cell)
			if surface != null:
				base_color = base_color.lerp(surface.tint, clampf(surface.tint.a, 0.0, 1.0))
			poly.color = base_color.lightened(h * 0.07)
			poly.z_as_relative = false
			poly.z_index = GridDepthScript.tile(cell, h)
			tile_container.add_child(poly)

			# 繪製格子邊線（Line2D）
			var line = Line2D.new()
			line.points = get_tile_polygon(cell)
			line.closed = true
			line.width = 0.7
			line.default_color = Color(0.0, 0.0, 0.0, 0.3)
			line.z_as_relative = false
			line.z_index = GridDepthScript.tile(cell, h)
			tile_container.add_child(line)

	_draw_obstacles()
	_draw_height_faces()
	_draw_ramps()
	_draw_objects()

func _draw_obstacles() -> void:
	for cell in obstacle_cells.keys():
		_render_obstacle(cell)

func _draw_height_faces() -> void:
	var directions = [Vector2i(1, 0), Vector2i(0, 1)]
	for x in range(map_width):
		for y in range(map_height):
			var cell = Vector2i(x, y)
			var h = get_cell_height(cell)
			for dir in directions:
				var next = cell + dir
				var has_next = is_valid_cell(next)
				var nh = get_cell_height(next) if has_next else 0
				# Draw only descending faces from the current cell toward +X/+Y.
				# This prevents double-draw/overlap artifacts on tall cliffs while
				# still rendering pit walls when neighbour height is -1.
				if h <= nh:
					continue
				# 只在斜坡高差轉換邊略過斷層牆，避免高地側面被錯誤挖空
				if has_next and _is_ramp_height_transition(cell, next):
					continue

				var edge = _get_edge_segment(cell, dir)
				var depth = float(h - nh) * elevation_step
				var face = Polygon2D.new()
				face.polygon = PackedVector2Array([
					edge[0],
					edge[1],
					edge[1] + Vector2(0, depth),
					edge[0] + Vector2(0, depth),
				])
				face.color = Color(0.18, 0.2, 0.22, 0.95) if dir == Vector2i(1, 0) else Color(0.22, 0.24, 0.27, 0.95)
				face.z_as_relative = false
				var near_tile_depth = GridDepthScript.tile(next, nh) if has_next else GridDepthScript.tile(cell, nh)
				var face_depth = maxi(GridDepthScript.tile(cell, h), near_tile_depth) + 1
				var diag_front = cell + Vector2i(1, 1)
				if is_valid_cell(diag_front):
					var diag_h = get_cell_height(diag_front)
					if diag_h > 0:
						var diag_depth = GridDepthScript.tile(diag_front, diag_h)
						face_depth = mini(face_depth, diag_depth - 1)
				face.z_index = face_depth
				obstacle_layer.add_child(face)

func _draw_ramps() -> void:
	for cell in ramp_cells.keys():
		var dir: Vector2i = ramp_cells[cell]

		var ramp_poly = Polygon2D.new()
		ramp_poly.polygon = _get_ramp_polygon(cell, dir)
		var ramp_color = Color(0.78, 0.56, 0.28, 0.95)
		var surface = get_cell_surface_data(cell)
		if surface != null:
			ramp_color = ramp_color.lerp(surface.tint, clampf(surface.tint.a, 0.0, 1.0))
			ramp_color.a = 0.95
		ramp_poly.color = ramp_color
		ramp_poly.z_as_relative = false
		var ramp_h = get_cell_height(cell)
		var ramp_boost = 4 if ramp_h >= 1 else 1
		ramp_poly.z_index = GridDepthScript.tile(cell, ramp_h) + ramp_boost
		obstacle_layer.add_child(ramp_poly)


func _draw_objects() -> void:
	for cell in object_map.keys():
		_render_object(cell, int(object_map[cell]))

func _render_object(cell: Vector2i, object_type: int) -> void:
	var center = cell_to_world(cell)
	var h = get_cell_height(cell)
	var s: float = 13.0  # base half-size in pixels

	var node := Node2D.new()
	node.position = center
	node.z_as_relative = false
	node.z_index = GridDepthScript.object(cell, h)

	var shape := Polygon2D.new()
	match object_type:
		0:  # Tree — green triangle
			shape.polygon = PackedVector2Array([
				Vector2(0.0, -s * 2.0),
				Vector2(s * 1.1, s * 0.6),
				Vector2(-s * 1.1, s * 0.6),
			])
			shape.color = Color(0.14, 0.52, 0.18, 0.95)
		1:  # Rock — gray pentagon
			shape.polygon = PackedVector2Array([
				Vector2(0.0, -s * 1.0),
				Vector2(s * 0.9, -s * 0.2),
				Vector2(s * 0.55, s * 0.8),
				Vector2(-s * 0.55, s * 0.8),
				Vector2(-s * 0.9, -s * 0.2),
			])
			shape.color = Color(0.52, 0.54, 0.58, 0.95)
		2:  # Building — warm-brown house silhouette
			shape.polygon = PackedVector2Array([
				Vector2(0.0, -s * 1.8),
				Vector2(s * 0.9, -s * 0.9),
				Vector2(s * 0.9, s * 0.7),
				Vector2(-s * 0.9, s * 0.7),
				Vector2(-s * 0.9, -s * 0.9),
			])
			shape.color = Color(0.52, 0.35, 0.20, 0.95)
		_:  # Fallback
			shape.polygon = PackedVector2Array([
				Vector2(0.0, -s), Vector2(s, s * 0.5), Vector2(-s, s * 0.5)
			])
			shape.color = Color(0.8, 0.5, 0.1, 0.9)

	node.add_child(shape)

	# Thin outline for readability.
	var outline := Line2D.new()
	outline.points = shape.polygon
	outline.closed = true
	outline.width = 1.2
	outline.default_color = Color(0.0, 0.0, 0.0, 0.6)
	node.add_child(outline)

	obstacle_layer.add_child(node)


func _get_ramp_polygon(cell: Vector2i, dir: Vector2i) -> PackedVector2Array:
	var center = cell_to_world(cell)
	var hw = tile_width / 2.0
	var hh = tile_height / 2.0
	var v0 = center + Vector2(0, -hh)
	var v1 = center + Vector2(hw, 0)
	var v2 = center + Vector2(0, hh)
	var v3 = center + Vector2(-hw, 0)

	match dir:
		Vector2i(1, 0):
			return PackedVector2Array([v0, v1 - Vector2(0, elevation_step), v2 - Vector2(0, elevation_step), v3])
		Vector2i(-1, 0):
			return PackedVector2Array([v0 - Vector2(0, elevation_step), v1, v2, v3 - Vector2(0, elevation_step)])
		Vector2i(0, 1):
			return PackedVector2Array([v0, v1, v2 - Vector2(0, elevation_step), v3 - Vector2(0, elevation_step)])
		_:
			return PackedVector2Array([v0 - Vector2(0, elevation_step), v1 - Vector2(0, elevation_step), v2, v3])

func _get_edge_segment(cell: Vector2i, dir: Vector2i) -> PackedVector2Array:
	var center = cell_to_world(cell)
	var hw = tile_width / 2.0
	var hh = tile_height / 2.0

	if dir == Vector2i(1, 0):
		return PackedVector2Array([center + Vector2(hw, 0), center + Vector2(0, hh)])
	if dir == Vector2i(-1, 0):
		return PackedVector2Array([center + Vector2(-hw, 0), center + Vector2(0, -hh)])
	if dir == Vector2i(0, 1):
		return PackedVector2Array([center + Vector2(0, hh), center + Vector2(-hw, 0)])
	return PackedVector2Array([center + Vector2(0, -hh), center + Vector2(hw, 0)])

## 尋找從 origin 開始連通的所有相同地表（BFS Flood Fill）
func find_connected_surfaces(origin: Vector2i, search_surface_id: String) -> Array[Vector2i]:
	if not is_valid_cell(origin):
		return []
	if get_cell_surface_id(origin) != search_surface_id:
		return []

	var visited: Dictionary = {origin: true}
	var queue: Array[Vector2i] = [origin]
	var result: Array[Vector2i] = [origin]
	var directions = _get_move_directions()

	while queue.size() > 0:
		var cell = queue.pop_front()
		for dir in directions:
			var next = cell + dir
			if visited.has(next):
				continue
			if not is_valid_cell(next):
				continue
			if get_cell_surface_id(next) != search_surface_id:
				continue

			visited[next] = true
			queue.append(next)
			result.append(next)

	return result

## 批量轉換地表
func convert_surfaces(cells: Array, from_surface_id: String, to_surface_id: String) -> void:
	for cell in cells:
		if is_valid_cell(cell) and get_cell_surface_id(cell) == from_surface_id:
			set_cell_surface(cell, to_surface_id)

func _propagate_electrified_water(origin_water_cell: Vector2i) -> void:
	if not is_valid_cell(origin_water_cell):
		return
	if get_cell_surface_id(origin_water_cell) != "water":
		return

	var inherited_rounds = _get_adjacent_electrified_duration(origin_water_cell)
	if inherited_rounds <= 0:
		return

	var connected_waters = find_connected_surfaces(origin_water_cell, "water")
	if connected_waters.is_empty():
		return
	for water_cell in connected_waters:
		set_cell_surface(water_cell, "electrified_water", false, inherited_rounds)

func _get_adjacent_electrified_duration(cell: Vector2i) -> int:
	var best_rounds := -1
	for dir in _get_move_directions():
		var neighbor = cell + dir
		if not is_valid_cell(neighbor):
			continue
		if get_cell_surface_id(neighbor) != "electrified_water":
			continue
		var rounds = int(surface_duration_rounds.get(neighbor, maxi(1, electrified_water_duration_rounds)))
		best_rounds = maxi(best_rounds, rounds)
	return best_rounds

func set_electrified_water_overload(cell: Vector2i, rounds: int = 1) -> void:
	if not is_valid_cell(cell) or get_cell_surface_id(cell) != "electrified_water":
		return
	electrified_water_overload_rounds[cell] = maxi(1, rounds)

func is_electrified_water_overloaded(cell: Vector2i) -> bool:
	return get_cell_surface_id(cell) == "electrified_water" and int(electrified_water_overload_rounds.get(cell, 0)) > 0

func advance_surface_round() -> void:
	var fire_to_clear: Array = []
	var steam_to_clear: Array = []
	var water_to_clear: Array = []
	var electrified_to_water: Array = []
	var ice_to_expire: Array = []
	for cell in electrified_water_overload_rounds.keys().duplicate():
		var rounds_left := int(electrified_water_overload_rounds[cell]) - 1
		if rounds_left <= 0:
			electrified_water_overload_rounds.erase(cell)
		else:
			electrified_water_overload_rounds[cell] = rounds_left
	for cell in cell_surfaces.keys():
		var sid := get_cell_surface_id(cell)
		if sid == "fire":
			var fire_rounds_left = int(surface_duration_rounds.get(cell, maxi(1, fire_duration_rounds))) - 1
			if fire_rounds_left <= 0:
				fire_to_clear.append(cell)
			else:
				surface_duration_rounds[cell] = fire_rounds_left
		elif sid == "steam":
			var steam_rounds_left = int(surface_duration_rounds.get(cell, maxi(1, steam_duration_rounds))) - 1
			if steam_rounds_left <= 0:
				steam_to_clear.append(cell)
			else:
				surface_duration_rounds[cell] = steam_rounds_left
		elif sid == "water" and surface_duration_rounds.has(cell):
			var water_rounds_left = int(surface_duration_rounds[cell]) - 1
			if water_rounds_left <= 0:
				water_to_clear.append(cell)
			else:
				surface_duration_rounds[cell] = water_rounds_left
		elif sid == "electrified_water":
			var elec_rounds_left = int(surface_duration_rounds.get(cell, maxi(1, electrified_water_duration_rounds))) - 1
			if elec_rounds_left <= 0:
				electrified_to_water.append(cell)
			else:
				surface_duration_rounds[cell] = elec_rounds_left
		elif sid == "ice":
			var ice_rounds_left = int(surface_duration_rounds.get(cell, maxi(1, ice_duration_rounds))) - 1
			if ice_rounds_left <= 0:
				ice_to_expire.append(cell)
			else:
				surface_duration_rounds[cell] = ice_rounds_left

	for cell in fire_to_clear:
		clear_cell_surface(cell)
	for cell in steam_to_clear:
		clear_cell_surface(cell)
	for cell in water_to_clear:
		clear_cell_surface(cell)
	for cell in electrified_to_water:
		set_cell_surface(cell, "water", false)
	for cell in ice_to_expire:
		var restore_surface_id := String(surface_expiry_restore_by_cell.get(cell, ""))
		if restore_surface_id.is_empty():
			clear_cell_surface(cell)
		else:
			set_cell_surface(cell, restore_surface_id, false)

	if not fire_to_clear.is_empty() or not steam_to_clear.is_empty() or not water_to_clear.is_empty() or not electrified_to_water.is_empty() or not ice_to_expire.is_empty():
		draw_base_map()
