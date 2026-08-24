## CampPathfinder.gd — 營地 / 城鎮 / 探索地圖專用尋路器
##
## 設計原則（與戰鬥 IsoGrid.find_path 的差異）：
##   • 永遠使用 8 方向移動（等距）或 6 方向移動（六角），不受 IsoGrid.movement_directions 設定影響
##   • 無 AP / 移動配額限制，一次可走完整段路徑
##   • 不阻擋於佔位單位（營地角色可以互相穿越）
##   • 維持所有地形規則：障礙物碰撞、深水/深淵不可通行、斜坡方向性、對角切角防穿牆
##   • 使用 A*（Chebyshev 距離啟發式 or hex distance）提高尋路效率
##   • find_smooth_waypoints()：路徑簡化，讓角色盡量直線移動，遇障才轉折

class_name CampPathfinder
extends RefCounted

const DIRS_8: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

# ════════════════════════════════════════════════════════════════
#  公開 API
# ════════════════════════════════════════════════════════════════

## 主要對外入口：回傳簡化後的轉折點格子列表（含終點，不含起點）。
## 無障礙時只有一個元素（終點），有障礙時才有中間轉折點。
## 角色應在每兩個相鄰轉折點之間做像素直線插值，產生平滑移動感。
static func find_smooth_waypoints(
		grid,
		origin: Vector2i,
		destination: Vector2i,
		ignore_unit = null
) -> Array[Vector2i]:
	var full_path := _find_cell_path(grid, origin, destination, ignore_unit)
	if full_path.is_empty():
		return []
	# _find_cell_path 不含起點；補回起點再做簡化
	var with_origin: Array[Vector2i] = []
	with_origin.append(origin)
	with_origin.append_array(full_path)
	return _simplify_path(grid, with_origin, _can_fly(ignore_unit))

## 向下相容別名（CampScene 舊呼叫），行為等同 _find_cell_path。
static func find_path(
		grid,
		origin: Vector2i,
		destination: Vector2i,
		ignore_unit = null
) -> Array[Vector2i]:
	return _find_cell_path(grid, origin, destination, ignore_unit)

# ════════════════════════════════════════════════════════════════
#  A* 格子尋路（內部）
# ════════════════════════════════════════════════════════════════

## 回傳完整格子路徑（不含起點 origin）。
static func _find_cell_path(
		grid,
		origin: Vector2i,
		destination: Vector2i,
		ignore_unit = null
) -> Array[Vector2i]:
	if origin == destination:
		return []
	if not grid.is_valid_cell(destination):
		return []
	if grid.obstacle_cells.has(destination):
		return []

	var can_fly: bool = _can_fly(ignore_unit)

	if "map_radius" in grid:
		return _find_cell_path_hex(grid, origin, destination, ignore_unit)

	if grid._is_cell_walk_blocked_by_terrain(destination, can_fly):
		return []

	# ── A* 初始化 ─────────────────────────────────────────────
	# open_set: Vector2i -> f_score (float)
	var open_set: Dictionary = {}
	var came_from: Dictionary = {}
	var g_score: Dictionary = {}

	g_score[origin] = 0.0
	open_set[origin] = _heuristic(origin, destination)

	while not open_set.is_empty():
		var current: Vector2i = _pick_lowest_f(open_set)

		if current == destination:
			return _reconstruct_path(came_from, destination, origin)

		open_set.erase(current)
		var g_current: float = float(g_score[current])

		for dir in DIRS_8:
			var neighbor: Vector2i = current + dir
			if not _can_traverse(grid, current, neighbor, can_fly):
				continue

			# 步進成本：爬坡 +1，地表費用乘數
			var g_new: float = g_current + float(grid.get_step_buffer_cost(current, neighbor))
			if g_score.has(neighbor) and float(g_score[neighbor]) <= g_new:
				continue

			came_from[neighbor] = current
			g_score[neighbor] = g_new
			open_set[neighbor] = g_new + _heuristic(neighbor, destination)

	return []

static func _find_cell_path_hex(grid, origin: Vector2i, destination: Vector2i, ignore_unit) -> Array[Vector2i]:
	return grid.find_path(origin, destination, ignore_unit)

# ════════════════════════════════════════════════════════════════
#  路徑簡化（Waypoint Reduction / String-Pulling）
# ════════════════════════════════════════════════════════════════

## 輸入含起點的完整格子路徑，輸出最少轉折點列表（不含起點）。
## 貪心策略：從當前錨點出發，盡量跳到最遠可直達的格子。
## 「可直達」= 兩格之間的 Bresenham 直線上每段都通過 _can_traverse。
static func _simplify_path(
		grid,
		path: Array[Vector2i],
		can_fly: bool
) -> Array[Vector2i]:
	if path.size() <= 2:
		var result: Array[Vector2i] = []
		if path.size() == 2:
			result.append(path[1])
		return result

	var waypoints: Array[Vector2i] = []
	var anchor_idx: int = 0

	while anchor_idx < path.size() - 1:
		var anchor: Vector2i = path[anchor_idx]
		# 從最遠的格子往前找第一個可直達的
		var reach_idx: int = path.size() - 1
		while reach_idx > anchor_idx + 1:
			if _line_of_walk(grid, anchor, path[reach_idx], can_fly):
				break
			reach_idx -= 1
		waypoints.append(path[reach_idx])
		anchor_idx = reach_idx

	return waypoints

## 檢查從 from_cell 到 to_cell 的 Bresenham 直線上每一步是否全部可通行。
static func _line_of_walk(
		grid,
		from_cell: Vector2i,
		to_cell: Vector2i,
		can_fly: bool
) -> bool:
	if from_cell == to_cell:
		return true
	if "map_radius" in grid:
		return _line_of_walk_hex(grid, from_cell, to_cell, can_fly)
	var cells := _bresenham_cells(from_cell, to_cell)
	for i in range(cells.size() - 1):
		if not _can_traverse(grid, cells[i], cells[i + 1], can_fly):
			return false
	return true

static func _line_of_walk_hex(grid, from_cell: Vector2i, to_cell: Vector2i, can_fly: bool) -> bool:
	var cells: Array = grid.get_line_cells(from_cell, to_cell)
	for i in range(cells.size() - 1):
		if not _can_traverse(grid, cells[i], cells[i + 1], can_fly):
			return false
	return true

## Bresenham 格子序列（含兩端點）。
## 對角步時插入中間正交格，使切角檢查更嚴謹。
static func _bresenham_cells(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var x0: int = a.x; var y0: int = a.y
	var x1: int = b.x; var y1: int = b.y
	var dx: int = abs(x1 - x0); var dy: int = abs(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx - dy
	result.append(Vector2i(x0, y0))
	while x0 != x1 or y0 != y1:
		var e2: int = err * 2
		var moved_x: bool = false; var moved_y: bool = false
		if e2 > -dy:
			err -= dy; x0 += sx; moved_x = true
		if e2 < dx:
			err += dx; y0 += sy; moved_y = true
		if moved_x and moved_y:
			result.append(Vector2i(x0 - sx, y0))
		result.append(Vector2i(x0, y0))
	return result

# ════════════════════════════════════════════════════════════════
#  內部函數
# ════════════════════════════════════════════════════════════════

## Chebyshev 距離啟發式（適合 8 方向等距移動）
static func _heuristic(a: Vector2i, b: Vector2i) -> float:
	return float(maxi(abs(b.x - a.x), abs(b.y - a.y)))

## 從 open_set 中取出 f_score 最小的格子
static func _pick_lowest_f(open_set: Dictionary) -> Vector2i:
	var best: Vector2i = Vector2i.ZERO
	var best_f: float = INF
	for cell: Vector2i in open_set:
		var f: float = float(open_set[cell])
		if f < best_f:
			best_f = f
			best = cell
	return best

## 從 came_from 字典反向重建路徑（不含起點）
static func _reconstruct_path(
		came_from: Dictionary,
		destination: Vector2i,
		origin: Vector2i
) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	var step: Vector2i = destination
	while step != origin:
		path.push_front(step)
		step = came_from[step]
	return path

## 取得單位的飛行能力
static func _can_fly(unit) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	if unit.data == null:
		return false
	return bool(unit.data.is_flying)

static func _can_traverse(
		grid,
		from_cell: Vector2i,
		to_cell: Vector2i,
		can_fly: bool
) -> bool:
	if "map_radius" in grid:
		return _can_traverse_hex(grid, from_cell, to_cell, can_fly)
	return _can_traverse_iso(grid, from_cell, to_cell, can_fly)

## 六角格穿越判斷：無斜坡/對角邏輯，使用簡化版 HexGrid 規則
static func _can_traverse_hex(grid, from_cell: Vector2i, to_cell: Vector2i, can_fly: bool) -> bool:
	if not grid.is_valid_cell(to_cell):
		return false
	if grid.obstacle_cells.has(to_cell):
		return false
	var terrain = grid.get_terrain_variant(to_cell)
	if terrain == "deep_water" or terrain == "chasm":
		if not can_fly:
			return false
	return true

## 等距格穿越判斷——維持：障礙物碰撞、地形阻擋、斜坡方向性、對角切角防穿牆
##   忽略：單位佔位（營地角色可互相穿越）、movement_directions 設定
static func _can_traverse_iso(
		grid,
		from_cell: Vector2i,
		to_cell: Vector2i,
		can_fly: bool
) -> bool:
	if not grid.is_valid_cell(to_cell):
		return false
	if grid.obstacle_cells.has(to_cell):
		return false
	if grid._is_cell_walk_blocked_by_terrain(to_cell, can_fly):
		return false

	var delta: Vector2i = to_cell - from_cell

	# ──對角移動防穿牆：與戰鬥邏輯相同─────────────────────────
	if abs(delta.x) == 1 and abs(delta.y) == 1:
		var ortho_a := from_cell + Vector2i(delta.x, 0)
		var ortho_b := from_cell + Vector2i(0, delta.y)

		# 若兩側任一正交格是障礙物，禁止對角穿越
		if (grid.is_valid_cell(ortho_a) and grid.obstacle_cells.has(ortho_a)) \
		or (grid.is_valid_cell(ortho_b) and grid.obstacle_cells.has(ortho_b)):
			return false

		# 需至少有一條雙正交路可行（防斜坡/高地邊角穿越）
		var via_a: bool = grid._can_traverse_terrain_only(from_cell, ortho_a, can_fly) \
					   and grid._can_traverse_terrain_only(ortho_a, to_cell, can_fly)
		var via_b: bool = grid._can_traverse_terrain_only(from_cell, ortho_b, can_fly) \
					   and grid._can_traverse_terrain_only(ortho_b, to_cell, can_fly)
		if not (via_a or via_b):
			return false

	# ── 斜坡格有方向性 ────────────────────────────────────────
	if grid.is_ramp_cell(from_cell) and not grid._ramp_allows_step(from_cell, to_cell):
		return false
	if grid.is_ramp_cell(to_cell) and not grid._ramp_allows_step(to_cell, from_cell):
		return false

	return grid._can_traverse_terrain_only(from_cell, to_cell, can_fly)
