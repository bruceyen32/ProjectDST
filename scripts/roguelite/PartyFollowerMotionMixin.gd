## PartyFollowerMotionMixin.gd
## 可複用的隊伍跟隨移動基底類別。
## CampScene、TownScene、BaseAreaScene 皆繼承此類別，確保角色跟隨與平滑移動行為一致。
##
## 虛擬方法（子類別可覆寫）：
##   _get_static_blocked_cells()   → 回傳不可站立的靜態格子（NPC 位置、設施格等）
##   _is_follow_cell_walkable()    → 判斷某格對跟隨者是否可通行（預設排除障礙與地形）
##   _on_move_start()              → 移動前掛鉤（隱藏 UI Panel）
##   _on_move_midframe() -> bool   → 每幀掛鉤，true 代表強制中止（仇恨判定等）
##   _on_move_force_stop()         → 強制中止後處理（開啟強制戰鬥面板等）
##   _on_move_redir() -> bool      → 重定向掛鉤，true 代表已自行處理（跳過預設 _start_move_to）
##   _on_move_end()                → 移動完成後掛鉤（重繪高亮、刷新提示等）

class_name PartyFollowerMotionMixin
extends Node2D

const CampPathfinderScript = preload("res://scripts/roguelite/CampPathfinder.gd")

const FOLLOW_SLOT_OFFSETS: Array[Vector2i] = [
	Vector2i(-1, 1),
	Vector2i(1, 1),
	Vector2i(-1, 0),
	Vector2i(1, 0),
	Vector2i(0, 1),
	Vector2i(-2, 1),
	Vector2i(2, 1),
	Vector2i(0, 2),
]
const MOVE_PIXELS_PER_SEC: float = 220.0

# ── 共用 @onready 節點（子類別場景必須具備相同節點路徑）──────────────────────
@onready var EventBus: Node                  = get_node_or_null("/root/EventBus")
@onready var iso_grid: IsoGrid               = $IsoGrid
@onready var input_handler: GridInputHandler = $GridInputHandler
@onready var units_layer: Node2D             = $UnitsLayer
@onready var camera: Camera2D                = $Camera2D

# ── 共用移動狀態 ──────────────────────────────────────────────────────────────
var _party_units: Array              = []
var _player_unit                     = null
var _moving: bool                    = false
var _current_tween: Tween            = null
var _active_move_tweens: Array       = []
var _last_follow_move_dir: Vector2i  = Vector2i(0, 1)
var _move_interrupted: bool          = false
var _pending_move_cell: Vector2i     = Vector2i(-1, -1)
var _pending_move_world_pos: Vector2 = Vector2.ZERO

# ══════════════════════════════════════════════════════════════════════════════
#  虛擬掛鉤（子類別覆寫）
# ══════════════════════════════════════════════════════════════════════════════

## 回傳靜態封鎖格字典（NPC 格、設施格等），跟隨者不會站在這些格子上。
func _get_static_blocked_cells() -> Dictionary:
	return {}

## 判斷某格對跟隨者是否可通行。預設：排除無效格、障礙格、地形封鎖格。
func _is_follow_cell_walkable(cell: Vector2i) -> bool:
	if not iso_grid.is_valid_cell(cell):
		return false
	if iso_grid.obstacle_cells.has(cell):
		return false
	if iso_grid._is_cell_walk_blocked_by_terrain(cell, false):
		return false
	return true

## 移動開始前呼叫（隱藏 UI 面板等）。
func _on_move_start() -> void:
	pass

## 移動中每幀呼叫。回傳 true 表示要強制中止移動（例如判定到仇恨觸發）。
func _on_move_midframe() -> bool:
	return false

## 強制中止後呼叫（例如顯示強制戰鬥面板）。
func _on_move_force_stop() -> void:
	pass

## 移動被玩家中斷且有重定向目標時呼叫。
## 回傳 true 代表子類別已自行處理，不需要預設的 _start_move_to 行為。
func _on_move_redir(_redir_cell: Vector2i, _redir_pos: Vector2) -> bool:
	return false

## 移動正常結束後呼叫（重繪高亮、刷新提示、相機跟隨等）。
func _on_move_end() -> void:
	pass

# ══════════════════════════════════════════════════════════════════════════════
#  跟隨運動輔助函式
# ══════════════════════════════════════════════════════════════════════════════

func _normalize_cell_delta(delta: Vector2i) -> Vector2i:
	return Vector2i(
		0 if delta.x == 0 else (1 if delta.x > 0 else -1),
		0 if delta.y == 0 else (1 if delta.y > 0 else -1)
	)

func _get_follow_direction(anchor_cell: Vector2i, leader_goal_cell: Vector2i) -> Vector2i:
	var move_dir := _normalize_cell_delta(leader_goal_cell - anchor_cell)
	if move_dir != Vector2i.ZERO:
		_last_follow_move_dir = move_dir
		return move_dir
	if _last_follow_move_dir != Vector2i.ZERO:
		return _last_follow_move_dir
	return Vector2i(0, 1)

func _get_follow_offset_priority(move_dir: Vector2i, follower_index: int) -> Array[Vector2i]:
	var back := Vector2i(-move_dir.x, -move_dir.y)
	var left := Vector2i(-move_dir.y, move_dir.x)
	var right := Vector2i(move_dir.y, -move_dir.x)
	if left == Vector2i.ZERO and right == Vector2i.ZERO:
		left = Vector2i(-1, 0)
		right = Vector2i(1, 0)
	var side_a := left if follower_index % 2 == 0 else right
	var side_b := right if follower_index % 2 == 0 else left
	return [
		back,
		back + side_a,
		back + side_b,
		back * 2,
		back * 2 + side_a,
		back * 2 + side_b,
		back + side_a * 2,
		back + side_b * 2,
	]

func _cell_chebyshev_distance(a: Vector2i, b: Vector2i) -> int:
	return maxi(abs(a.x - b.x), abs(a.y - b.y))

func _pick_follow_target_for_anchor(unit, reserved: Dictionary, anchor_cell: Vector2i, preferred_offsets: Array = []) -> Vector2i:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return unit.grid_pos

	var offsets: Array = preferred_offsets if not preferred_offsets.is_empty() else FOLLOW_SLOT_OFFSETS
	for offset in offsets:
		var candidate: Vector2i = anchor_cell + offset
		if not _is_follow_cell_walkable(candidate):
			continue
		if reserved.has(candidate):
			continue
		return candidate

	var best_cell: Vector2i = unit.grid_pos
	var best_score: float = INF
	for radius in range(1, 5):
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if maxi(abs(dx), abs(dy)) != radius:
					continue
				var candidate: Vector2i = anchor_cell + Vector2i(dx, dy)
				if not _is_follow_cell_walkable(candidate):
					continue
				if reserved.has(candidate):
					continue
				var score := float(unit.grid_pos.distance_squared_to(candidate)) * 1.2 + float(anchor_cell.distance_squared_to(candidate))
				if score < best_score:
					best_score = score
					best_cell = candidate
	if best_score < INF:
		return best_cell
	return unit.grid_pos

func _find_visual_cell_for_unit(unit, search_radius: int = 3) -> Vector2i:
	if unit == null or not is_instance_valid(unit):
		return Vector2i(-1, -1)
	var best_cell: Vector2i = unit.grid_pos
	var best_dist: float = INF
	for radius in range(0, search_radius + 1):
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if radius > 0 and maxi(abs(dx), abs(dy)) != radius:
					continue
				var candidate: Vector2i = unit.grid_pos + Vector2i(dx, dy)
				if not _is_follow_cell_walkable(candidate):
					continue
				var d: float = unit.position.distance_squared_to(iso_grid.cell_to_world(candidate))
				if d < best_dist:
					best_dist = d
					best_cell = candidate
	return best_cell

func _sync_unit_grid_to_visual(unit) -> Vector2i:
	var visual_cell := _find_visual_cell_for_unit(unit)
	if visual_cell == Vector2i(-1, -1):
		return visual_cell
	unit.grid_pos = visual_cell
	unit.elevation_level = iso_grid.get_cell_height(visual_cell)
	unit.z_as_relative = false
	unit.z_index = GridDepth.unit(visual_cell, unit.elevation_level)
	return visual_cell

func _has_running_follower_tweens(follower_tweens: Dictionary) -> bool:
	for tw in follower_tweens.values():
		if tw != null and is_instance_valid(tw) and tw.is_running():
			return true
	return false

func _update_dynamic_follower_motion(follower_tweens: Dictionary, follower_targets: Dictionary, leader_goal_cell: Vector2i) -> void:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return

	var reserved := _get_static_blocked_cells()
	var anchor_cell := _sync_unit_grid_to_visual(_player_unit)
	if anchor_cell == Vector2i(-1, -1):
		return
	var move_dir := _get_follow_direction(anchor_cell, leader_goal_cell)
	reserved[anchor_cell] = true
	var follower_index := 0

	for unit in _party_units:
		if unit == null or not is_instance_valid(unit) or unit == _player_unit:
			continue

		var current_cell := _sync_unit_grid_to_visual(unit)
		if current_cell == Vector2i(-1, -1):
			continue

		var preferred_offsets := _get_follow_offset_priority(move_dir, follower_index)
		var desired_cell := current_cell
		if _cell_chebyshev_distance(current_cell, anchor_cell) > 1:
			desired_cell = _pick_follow_target_for_anchor(unit, reserved, anchor_cell, preferred_offsets)

		var active_tween: Tween = follower_tweens.get(unit, null)
		var current_target: Vector2i = follower_targets.get(unit, Vector2i(-999, -999))

		var keep_current_target := false
		if current_target != Vector2i(-999, -999) and current_target != desired_cell \
				and _is_follow_cell_walkable(current_target) and not reserved.has(current_target):
			var current_offset := current_target - anchor_cell
			var current_dot := current_offset.x * move_dir.x + current_offset.y * move_dir.y
			if current_dot <= 0 and _cell_chebyshev_distance(current_target, anchor_cell) <= 2:
				keep_current_target = true

		if keep_current_target:
			desired_cell = current_target

		reserved[desired_cell] = true

		if desired_cell == current_cell:
			follower_targets[unit] = desired_cell
			if active_tween != null and is_instance_valid(active_tween) and active_tween.is_running():
				active_tween.kill()
			follower_tweens[unit] = null
			follower_index += 1
			continue

		if active_tween != null and is_instance_valid(active_tween) and active_tween.is_running() and current_target == desired_cell:
			continue

		if active_tween != null and is_instance_valid(active_tween) and active_tween.is_running():
			active_tween.kill()

		var waypoints := CampPathfinderScript.find_smooth_waypoints(iso_grid, current_cell, desired_cell, unit)
		if waypoints.is_empty():
			waypoints = [desired_cell]

		var tween: Tween = unit.create_tween()
		_active_move_tweens.append(tween)
		for wp in waypoints:
			var target_world: Vector2 = iso_grid.cell_to_world(wp)
			var dist: float = unit.position.distance_to(target_world)
			var duration: float = maxf(0.05, dist / MOVE_PIXELS_PER_SEC)
			tween.tween_property(unit, "position", target_world, duration).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_LINEAR)
		follower_tweens[unit] = tween
		follower_targets[unit] = desired_cell
		follower_index += 1

func _kill_active_move_tweens() -> void:
	for tw in _active_move_tweens:
		if tw != null and is_instance_valid(tw) and tw.is_running():
			tw.kill()
	_active_move_tweens.clear()

func _snap_party_units_to_visual_cells(snap_positions: bool = true) -> void:
	if _party_units.is_empty():
		return
	for unit in _party_units:
		if unit == null or not is_instance_valid(unit):
			continue
		iso_grid.set_unit_on_cell(unit.grid_pos, null)

	var reserved: Dictionary = _get_static_blocked_cells()
	for unit in _party_units:
		if unit == null or not is_instance_valid(unit):
			continue
		var best_cell: Vector2i = unit.grid_pos
		var best_dist: float = INF
		for radius in range(0, 4):
			for dx in range(-radius, radius + 1):
				for dy in range(-radius, radius + 1):
					if radius > 0 and maxi(abs(dx), abs(dy)) != radius:
						continue
					var candidate: Vector2i = unit.grid_pos + Vector2i(dx, dy)
					if not _is_follow_cell_walkable(candidate):
						continue
					if reserved.has(candidate):
						continue
					var d: float = unit.position.distance_squared_to(iso_grid.cell_to_world(candidate))
					if d < best_dist:
						best_dist = d
						best_cell = candidate
		if unit == _player_unit and _is_follow_cell_walkable(unit.grid_pos) and not reserved.has(unit.grid_pos):
			best_cell = unit.grid_pos
		unit.grid_pos = best_cell
		unit.elevation_level = iso_grid.get_cell_height(best_cell)
		if snap_positions:
			unit.position = iso_grid.cell_to_world(best_cell)
		unit.z_as_relative = false
		unit.z_index = GridDepth.unit(best_cell, unit.elevation_level)
		iso_grid.set_unit_on_cell(best_cell, unit)
		reserved[best_cell] = true

## 以角色當前視覺像素位置校正 grid_pos 至最近可通行格，更新格子佔位。
## 目的：中斷移動後 grid_pos 可能落後實際位置，若不校正，下一段路徑會穿過障礙。
func _correct_grid_pos_to_visual() -> void:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	var best_cell: Vector2i = _player_unit.grid_pos
	var best_dist: float = INF
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			var candidate: Vector2i = _player_unit.grid_pos + Vector2i(dx, dy)
			if not iso_grid.is_valid_cell(candidate):
				continue
			if iso_grid.obstacle_cells.has(candidate):
				continue
			if iso_grid._is_cell_walk_blocked_by_terrain(candidate, false):
				continue
			var d: float = _player_unit.position.distance_to(iso_grid.cell_to_world(candidate))
			if d < best_dist:
				best_dist = d
				best_cell = candidate
	if best_cell != _player_unit.grid_pos:
		iso_grid.set_unit_on_cell(_player_unit.grid_pos, null)
		_player_unit.grid_pos = best_cell
		iso_grid.set_unit_on_cell(best_cell, _player_unit)

# ══════════════════════════════════════════════════════════════════════════════
#  共用移動主函式
# ══════════════════════════════════════════════════════════════════════════════

## 取得路徑後呼叫此函式開始 smooth 移動。子類別通常不需要覆寫。
func _start_move_to(world_pos: Vector2, cell: Vector2i) -> void:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	if cell == _player_unit.grid_pos:
		await _move_player_smooth([cell], world_pos)
		return
	var waypoints := CampPathfinderScript.find_smooth_waypoints(iso_grid, _player_unit.grid_pos, cell, _player_unit)
	if waypoints.is_empty():
		return
	await _move_player_smooth(waypoints, world_pos)

## 主角平滑移動核心：
##   - 領隊者（主角）執行單次合併 tween
##   - 跟隨者每幀動態重算目標，與主角同時開始移動
##   - 完成後隊友繼續跑完剩餘 tween（最多 18 幀等待）
##   - 正常結束：更新 grid 資料但不強制回格子中心
##   - 中斷重定向：校正 grid_pos 後重啟移動
func _move_player_smooth(waypoints: Array[Vector2i], final_pixel: Vector2) -> void:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	_moving = true
	_move_interrupted = false
	_current_tween = null
	_kill_active_move_tweens()
	_on_move_start()
	iso_grid.clear_highlights()

	var leader_target_cell: Vector2i = waypoints[waypoints.size() - 1]
	var last_idx: int = waypoints.size() - 1
	_current_tween = _player_unit.create_tween()
	_active_move_tweens.append(_current_tween)
	for i in range(waypoints.size()):
		var wp: Vector2i = waypoints[i]
		var target_world: Vector2 = final_pixel if i == last_idx else iso_grid.cell_to_world(wp)
		var dist: float = _player_unit.position.distance_to(target_world)
		var duration: float = maxf(0.05, dist / MOVE_PIXELS_PER_SEC)
		_current_tween.tween_property(_player_unit, "position", target_world, duration) \
			.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_LINEAR)

	for unit in _party_units:
		if unit == null or not is_instance_valid(unit):
			continue
		iso_grid.set_unit_on_cell(unit.grid_pos, null)

	var follower_tweens: Dictionary = {}
	var follower_targets: Dictionary = {}
	var force_stopped := false

	while _current_tween != null and is_instance_valid(_current_tween) and _current_tween.is_running():
		if _move_interrupted:
			_kill_active_move_tweens()
			break
		if _on_move_midframe():
			_kill_active_move_tweens()
			force_stopped = true
			break
		_update_dynamic_follower_motion(follower_tweens, follower_targets, leader_target_cell)
		await get_tree().process_frame

	# 強制中止（仇恨觸發等）
	if force_stopped:
		_snap_party_units_to_visual_cells()
		_moving = false
		_current_tween = null
		_move_interrupted = false
		_on_move_force_stop()
		return

	if _move_interrupted:
		_snap_party_units_to_visual_cells()
	else:
		_player_unit.grid_pos = leader_target_cell
		_player_unit.elevation_level = iso_grid.get_cell_height(leader_target_cell)
		_player_unit.position = final_pixel
		_player_unit.z_as_relative = false
		_player_unit.z_index = GridDepth.unit(leader_target_cell, _player_unit.elevation_level)
		# 等待跟隨者完成最後一段 tween（最多 18 幀）
		var settle_frames := 0
		while settle_frames < 18:
			_update_dynamic_follower_motion(follower_tweens, follower_targets, leader_target_cell)
			if not _has_running_follower_tweens(follower_tweens):
				break
			settle_frames += 1
			await get_tree().process_frame
		_snap_party_units_to_visual_cells(false)

	_kill_active_move_tweens()
	_moving = false
	_current_tween = null

	# 有待處理重定向目標 → 校正 grid_pos 後立即重啟移動
	if _move_interrupted and _pending_move_cell != Vector2i(-1, -1):
		_move_interrupted = false
		_correct_grid_pos_to_visual()
		var redir_pos := _pending_move_world_pos
		var redir_cell := _pending_move_cell
		_pending_move_cell = Vector2i(-1, -1)
		if not _on_move_redir(redir_cell, redir_pos):
			_start_move_to(redir_pos, redir_cell)
		return

	_move_interrupted = false
	_on_move_end()
