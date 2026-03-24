## IsoGrid.gd — 等距網格地圖管理器
## 負責等距座標轉換、移動範圍計算、高亮渲染

class_name IsoGrid
extends Node2D

@onready var EventBus: Node = get_node("/root/EventBus")

const SurfaceData = preload("res://scripts/battle/SurfaceData.gd")
const SURFACE_WATER: SurfaceData = preload("res://resources/surfaces/surface_water.tres")
const SURFACE_FIRE: SurfaceData = preload("res://resources/surfaces/surface_fire.tres")
const SURFACE_MUD: SurfaceData = preload("res://resources/surfaces/surface_mud.tres")
const SURFACE_OIL: SurfaceData = preload("res://resources/surfaces/surface_oil.tres")
const SURFACE_ICE: SurfaceData = preload("res://resources/surfaces/surface_ice.tres")
const SURFACE_ELECTRIFIED_WATER: SurfaceData = preload("res://resources/surfaces/surface_electrified_water.tres")
const SURFACE_STEAM: SurfaceData = preload("res://resources/surfaces/surface_steam.tres")
const SURFACE_EXPLOSION: SurfaceData = preload("res://resources/surfaces/surface_explosion.tres")
const SURFACE_NONE := "none"

# ── 格子尺寸設定（等距菱形）─────────────────────────────────
@export var tile_width: int = 64
@export var tile_height: int = 32
@export var map_width: int = 10
@export var map_height: int = 10
@export var elevation_step: int = 18
@export_enum("4-way", "8-way") var movement_directions: int = 1
@export var fire_duration_rounds: int = 3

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
var cell_surfaces: Dictionary = {}
var surface_duration_rounds: Dictionary = {}
var surface_catalog: Dictionary = {}

# ── 高亮顏色定義 ──────────────────────────────────────────────
const COLOR_MOVE   := Color(0.2, 0.6, 1.0, 0.5)    # 藍色 = 可移動
const COLOR_ATTACK := Color(1.0, 0.2, 0.2, 0.5)    # 紅色 = 攻擊範圍
const COLOR_SKILL  := Color(0.8, 0.2, 1.0, 0.5)    # 紫色 = 技能範圍
const COLOR_SELECT := Color(1.0, 1.0, 0.0, 0.6)    # 黃色 = 選中單位
const COLOR_PATH      := Color(0.2, 1.0, 0.5, 0.4)    # 綠色 = 移動路徑
const COLOR_CURSOR    := Color(1.0, 1.0, 1.0, 0.3)    # 白色 = 游標懸停
const COLOR_MOVE_FREE := Color(0.2, 0.9, 0.3, 0.5)    # 綠 = 剩餘配額範圍（免費）
const COLOR_MOVE_1AP  := Color(0.95, 0.85, 0.1, 0.5)  # 黃 = 需追加 1 AP
const COLOR_MOVE_2AP  := Color(0.9, 0.45, 0.1, 0.5)   # 橘 = 需追加 2+ AP
const DIRS_4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DIRS_8: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

var _highlight_polys: Array = []                    # 追蹤繪製的 Polygon2D 節點
var _cursor_polys: Array = []                       # 游標高亮多邊形  
var _hovered_cell: Vector2i = Vector2i(-1, -1)     # 目前懸停格子

# ─────────────────────────────────────────────────────────────
func _ready() -> void:
	_setup_surface_catalog()
	obstacle_layer = Node2D.new()
	obstacle_layer.name = "ObstacleLayer"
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

# ═══════════════════════════════════════════════════════════════
#  格子狀態管理
# ═══════════════════════════════════════════════════════════════

func is_valid_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < map_width and cell.y >= 0 and cell.y < map_height

func is_walkable(cell: Vector2i) -> bool:
	return is_valid_cell(cell) and not obstacle_cells.has(cell) and not unit_on_cell.has(cell)

func _setup_surface_catalog() -> void:
	_register_surface(SURFACE_WATER)
	_register_surface(SURFACE_FIRE)
	_register_surface(SURFACE_MUD)
	_register_surface(SURFACE_OIL)
	_register_surface(SURFACE_ICE)
	_register_surface(SURFACE_ELECTRIFIED_WATER)
	_register_surface(SURFACE_STEAM)
	_register_surface(SURFACE_EXPLOSION)

func _register_surface(surface: SurfaceData) -> void:
	if surface == null:
		return
	surface_catalog[surface.surface_id] = surface

func set_cell_surface(cell: Vector2i, surface_id: String) -> void:
	if not is_valid_cell(cell):
		return
	if surface_id == SURFACE_NONE or surface_id.is_empty():
		cell_surfaces.erase(cell)
		surface_duration_rounds.erase(cell)
		return
	if not surface_catalog.has(surface_id):
		push_warning("Unknown surface id: %s" % surface_id)
		return
	cell_surfaces[cell] = surface_id
	if surface_id == "fire":
		surface_duration_rounds[cell] = maxi(1, fire_duration_rounds)
	else:
		surface_duration_rounds.erase(cell)

func clear_cell_surface(cell: Vector2i) -> void:
	if is_valid_cell(cell):
		cell_surfaces.erase(cell)
		surface_duration_rounds.erase(cell)

func clear_all_surfaces() -> void:
	cell_surfaces.clear()
	surface_duration_rounds.clear()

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

func get_surface_hover_text(cell: Vector2i) -> String:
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
	if surface.blocks_line_of_sight:
		lines.append("效果: 阻擋視線")
	if not surface.tags.is_empty():
		lines.append("標籤: %s" % ",".join(surface.tags))
	return "\n".join(lines)

func set_cell_height(cell: Vector2i, height: int) -> void:
	if not is_valid_cell(cell):
		return
	terrain_height[cell] = clampi(height, 0, 3)

func get_cell_height(cell: Vector2i) -> int:
	if not is_valid_cell(cell):
		return 0
	return int(terrain_height.get(cell, 0))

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
	if get_cell_height(cell) != low_h:
		terrain_height[cell] = low_h

	var high_h = get_cell_height(high_cell)
	if high_h != low_h + 1:
		return

	ramp_cells[cell] = uphill_dir

func is_ramp_cell(cell: Vector2i) -> bool:
	return ramp_cells.has(cell)

func _ramp_allows_step(ramp_cell: Vector2i, other_cell: Vector2i) -> bool:
	if not ramp_cells.has(ramp_cell):
		return false
	var dir: Vector2i = ramp_cells[ramp_cell]
	return other_cell == ramp_cell + dir or other_cell == ramp_cell - dir

func _is_ramp_height_transition(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if ramp_cells.has(from_cell):
		var dir: Vector2i = ramp_cells[from_cell]
		return to_cell == from_cell + dir or to_cell == from_cell - dir
	if ramp_cells.has(to_cell):
		var dir_to: Vector2i = ramp_cells[to_cell]
		return from_cell == to_cell + dir_to or from_cell == to_cell - dir_to
	return false

func _get_move_directions() -> Array[Vector2i]:
	return DIRS_8 if movement_directions == 1 else DIRS_4

func can_traverse(from_cell: Vector2i, to_cell: Vector2i, ignore_unit = null) -> bool:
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

	# 對角移動防穿牆：若任一相鄰正交格是障礙物，禁止斜向穿越
	if abs(delta.x) == 1 and abs(delta.y) == 1:
		var ortho_a = from_cell + Vector2i(delta.x, 0)
		var ortho_b = from_cell + Vector2i(0, delta.y)
		if (is_valid_cell(ortho_a) and obstacle_cells.has(ortho_a)) \
		or (is_valid_cell(ortho_b) and obstacle_cells.has(ortho_b)):
			return false

	# 斜坡格有方向性：只能沿斜坡軸線進出，禁止側向進入/離開
	if is_ramp_cell(from_cell) and not _ramp_allows_step(from_cell, to_cell):
		return false
	if is_ramp_cell(to_cell) and not _ramp_allows_step(to_cell, from_cell):
		return false

	var occupant = get_unit_on_cell(to_cell)
	if occupant != null and occupant != ignore_unit:
		return false

	var from_h = get_cell_height(from_cell)
	var to_h = get_cell_height(to_cell)
	if from_h == to_h:
		return true
	if abs(from_h - to_h) != 1:
		return false
	return _is_ramp_height_transition(from_cell, to_cell)

func set_obstacle(cell: Vector2i) -> void:
	if is_valid_cell(cell):
		obstacle_cells[cell] = true
		blocked_cells[cell] = true
		_render_obstacle(cell)

func _render_obstacle(cell: Vector2i) -> void:
	var center = cell_to_world(cell)
	var hw = tile_width / 2.0
	var hh = tile_height / 2.0
	var wall_height = 26.0

	var block = Node2D.new()
	block.position = center
	block.z_as_relative = false
	block.z_index = (cell.x + cell.y) * 4 + 6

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

func find_path(origin: Vector2i, destination: Vector2i, ignore_unit = null) -> Array[Vector2i]:
	if origin == destination:
		return []
	if not is_valid_cell(destination):
		return []
	if obstacle_cells.has(destination):
		return []

	var visited: Dictionary = {origin: true}
	var came_from: Dictionary = {}
	var queue: Array[Vector2i] = [origin]
	var directions = _get_move_directions()

	while not queue.is_empty():
		var current = queue.pop_front()
		if current == destination:
			break

		for direction in directions:
			var next = current + direction
			if visited.has(next):
				continue
			if not can_traverse(current, next, ignore_unit):
				continue

			visited[next] = true
			came_from[next] = current
			queue.append(next)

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
func get_reachable_cells(origin: Vector2i, max_ap: int, ignore_unit = null) -> Array[Vector2i]:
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
			if not reachable.has(cell):
				reachable.append(cell)

		for dir in directions:
			var next = cell + dir
			if not can_traverse(cell, next, ignore_unit):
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
		max_ap: int, ignore_unit = null) -> Dictionary:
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
			if not result.has(cell) or int(result[cell]) > ap_tier:
				result[cell] = ap_tier

		for dir in directions:
			var next = cell + dir
			if not can_traverse(cell, next, ignore_unit):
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

## AP 批發制：依三層顏色繪製移動範圍（GDD 3.6）
## tiered: { cell: ap_tier } 0=綠(免費) 1=黃(1AP) 2=橘(2+AP)
func highlight_move_tiered(tiered: Dictionary) -> void:
	var tier2: Array = []
	var tier1: Array = []
	var tier0: Array = []
	for cell in tiered:
		match int(tiered[cell]):
			0: tier0.append(cell)
			1: tier1.append(cell)
			_: tier2.append(cell)
	highlight_cells(tier2, COLOR_MOVE_2AP)
	highlight_cells(tier1, COLOR_MOVE_1AP)
	highlight_cells(tier0, COLOR_MOVE_FREE)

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
			poly.z_index = (cell.x + cell.y) * 4 - get_cell_height(cell) * 2 + 3
			highlight_layer.add_child(poly)
			_highlight_polys.append(poly)

		occluders.append(base_poly)

func clear_highlights() -> void:
	for poly in _highlight_polys:
		if is_instance_valid(poly):
			poly.queue_free()
	_highlight_polys.clear()

## 清除游標高亮
func _clear_cursor_highlight() -> void:
	for poly in _cursor_polys:
		if is_instance_valid(poly):
			poly.queue_free()
	_cursor_polys.clear()

## 根據 EventBus 訊號繪製高亮
func _on_highlight_requested(cells: Array, mode: String) -> void:
	var color := Color.WHITE
	match mode:
		"move":   color = COLOR_MOVE
		"attack": color = COLOR_ATTACK
		"skill":  color = COLOR_SKILL
		"select": color = COLOR_SELECT
		"path":   color = COLOR_PATH
	highlight_cells(cells, color)

## 游標懸停格子
func _on_cell_hovered(cell: Vector2i) -> void:
	_hovered_cell = cell
	_clear_cursor_highlight()
	var poly = get_display_polygon(cell)
	var line = Line2D.new()
	line.points = poly
	line.closed = true
	line.width = 2.0
	line.default_color = Color.WHITE
	line.z_as_relative = false
	line.z_index = (cell.x + cell.y) * 4 - get_cell_height(cell) * 2 + 2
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
			# 交替格子顏色模擬棋盤
			var is_even = (x + y) % 2 == 0
			var base_color = Color(0.25, 0.35, 0.22, 1.0) if is_even else Color(0.2, 0.28, 0.18, 1.0)
			if is_ramp_cell(cell):
				base_color = Color(0.45, 0.32, 0.18, 1.0)
			var surface = get_cell_surface_data(cell)
			if surface != null:
				base_color = base_color.lerp(surface.tint, clampf(surface.tint.a, 0.0, 1.0))
			poly.color = base_color.lightened(h * 0.12)
			poly.z_as_relative = false
			poly.z_index = (x + y) * 4 - h * 2
			tile_container.add_child(poly)

			# 繪製格子邊線（Line2D）
			var line = Line2D.new()
			line.points = get_tile_polygon(cell)
			line.closed = true
			line.width = 0.7
			line.default_color = Color(0.0, 0.0, 0.0, 0.3)
			line.z_as_relative = false
			line.z_index = (x + y) * 4 - h * 2
			tile_container.add_child(line)

	_draw_height_faces()
	_draw_ramps()

func _draw_height_faces() -> void:
	var directions = [Vector2i(1, 0), Vector2i(0, 1)]
	for x in range(map_width):
		for y in range(map_height):
			var cell = Vector2i(x, y)
			var h = get_cell_height(cell)
			if h <= 0:
				continue

			for dir in directions:
				var next = cell + dir
				var nh = get_cell_height(next)
				if h <= nh:
					continue
				# 只在斜坡高差轉換邊略過斷層牆，避免高地側面被錯誤挖空
				if is_valid_cell(next) and _is_ramp_height_transition(cell, next):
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
				face.z_index = (cell.x + cell.y) * 4 + 2
				obstacle_layer.add_child(face)

func _draw_ramps() -> void:
	for cell in ramp_cells.keys():
		var dir: Vector2i = ramp_cells[cell]

		var ramp_poly = Polygon2D.new()
		ramp_poly.polygon = _get_ramp_polygon(cell, dir)
		ramp_poly.color = Color(0.78, 0.56, 0.28, 0.95)
		ramp_poly.z_as_relative = false
		ramp_poly.z_index = (cell.x + cell.y) * 4 - get_cell_height(cell) * 2
		obstacle_layer.add_child(ramp_poly)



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

func advance_surface_round() -> void:
	var to_clear: Array = []
	for cell in cell_surfaces.keys():
		if get_cell_surface_id(cell) != "fire":
			continue
		var rounds_left = int(surface_duration_rounds.get(cell, maxi(1, fire_duration_rounds))) - 1
		if rounds_left <= 0:
			to_clear.append(cell)
		else:
			surface_duration_rounds[cell] = rounds_left
	for cell in to_clear:
		clear_cell_surface(cell)
	if not to_clear.is_empty():
		draw_base_map()
