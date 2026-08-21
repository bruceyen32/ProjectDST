extends RefCounted

const TargetingSystem = preload("res://scripts/battle/TargetingSystem.gd")
const SkillExecutor = preload("res://scripts/battle/skills/SkillExecutor.gd")
const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const BasicAttackSystem = preload("res://scripts/battle/BasicAttackSystem.gd")

static func _grid(manager):
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid

# ═══════════════════════════════════════════════════════════════
#  玩家指令階段預覽刷新
# ═══════════════════════════════════════════════════════════════

static func refresh_player_command_preview(manager) -> void:
	manager._reachable_tiered = {}
	manager._reachable_cells.clear()
	manager._jump_down_cells.clear()
	manager._targetable_cells.clear()
	manager._cached_unreachable_cells.clear()
	manager._cached_basic_attack_range_cells.clear()
	manager._cached_attackable_enemy_cells.clear()
	manager._cached_attackable_enemy_cell_set.clear()
	manager._hover_preview_mode = "none"
	manager._hover_preview_target_unit_id = 0
	manager.EventBus.tile_highlight_cleared.emit()
	if manager.selected_unit == null or not is_instance_valid(manager.selected_unit):
		return
	if manager.selected_unit.data == null or manager.selected_unit.data.team != 0:
		return
	manager._reachable_tiered = build_reachable_tiered_for_selected_unit(manager)
	manager._reachable_cells.assign(manager._reachable_tiered.keys())
	manager._jump_down_cells = manager.get_jump_down_cells(manager.selected_unit)
	if not manager._reachable_tiered.is_empty():
		var g = _grid(manager)
		for cell in g.get_all_cells():
			if not manager._reachable_tiered.has(cell):
				manager._cached_unreachable_cells.append(cell)
	manager._cached_basic_attack_range_cells = get_basic_attack_range_cells_from_unit(manager, manager.selected_unit)
	manager._cached_attackable_enemy_cells = build_attackable_enemy_cells_fast(manager)
	for enemy_cell in manager._cached_attackable_enemy_cells:
		manager._cached_attackable_enemy_cell_set[enemy_cell] = true
	show_move_preview_from_cache(manager)

static func build_reachable_tiered_for_selected_unit(manager) -> Dictionary:
	if manager.selected_unit == null or not is_instance_valid(manager.selected_unit):
		return {}
	if StatusSystem.get_status_rounds(manager._root_rounds_by_unit, manager.selected_unit) > 0:
		return {}
	var g = _grid(manager)
	var tiered: Dictionary = g.get_reachable_tiered(
		manager.selected_unit.grid_pos,
		manager.selected_unit.movement_buffer,
		manager.selected_unit.data.move_rate,
		manager.selected_unit.current_ap,
		manager.selected_unit,
		true
	)
	var filtered_tiered: Dictionary = {}
	for cell in tiered.keys():
		var path = g.find_path(manager.selected_unit.grid_pos, cell, manager.selected_unit, true)
		if not path.is_empty():
			filtered_tiered[cell] = tiered[cell]
	return filtered_tiered

# ═══════════════════════════════════════════════════════════════
#  技能預覽
# ═══════════════════════════════════════════════════════════════

static func refresh_skill_preview(manager, hovered_cell: Vector2i) -> void:
	manager.EventBus.tile_highlight_cleared.emit()
	if manager.pending_skill == null:
		return
	if SkillExecutor.is_two_phase_skill(manager.pending_skill):
		if manager._two_phase_in_progress:
			if not manager._targetable_cells.is_empty():
				manager.EventBus.tile_highlight_requested.emit(manager._targetable_cells, "skill")
			if manager._pending_two_phase_data != null and is_instance_valid(manager._pending_two_phase_data):
				manager.EventBus.tile_highlight_requested.emit([manager._pending_two_phase_data.grid_pos], "select")
			if hovered_cell in manager._targetable_cells:
				manager.EventBus.tile_highlight_requested.emit([hovered_cell], "select")
		else:
			var g = _grid(manager)
			var teleport_range_cells = g.get_cells_in_range(manager.selected_unit.grid_pos, manager.pending_skill.range) if "map_radius" in g else g.get_cells_in_range_8(manager.selected_unit.grid_pos, manager.pending_skill.range, 0)
			if not teleport_range_cells.is_empty():
				manager.EventBus.tile_highlight_requested.emit(teleport_range_cells, "skill")
			if not manager._targetable_cells.is_empty():
				manager.EventBus.tile_highlight_requested.emit(manager._targetable_cells, "select")
			if hovered_cell in manager._targetable_cells:
				manager.EventBus.tile_highlight_requested.emit([hovered_cell], "select")
		return
	var range_cells: Array = TargetingSystem.get_skill_range_preview_cells(manager, manager.selected_unit, manager.pending_skill)
	if not range_cells.is_empty():
		manager.EventBus.tile_highlight_requested.emit(range_cells, "skill")
	if not manager._targetable_cells.is_empty():
		manager.EventBus.tile_highlight_requested.emit(manager._targetable_cells, "select")
	if hovered_cell in manager._targetable_cells:
		var preview_cells: Array = TargetingSystem.get_skill_affected_cells(manager, manager.selected_unit, manager.pending_skill, hovered_cell)
		if not preview_cells.is_empty():
			manager.EventBus.tile_highlight_requested.emit(preview_cells, "select")

# ═══════════════════════════════════════════════════════════════
#  Hover 游標與高亮
# ═══════════════════════════════════════════════════════════════

static func sync_player_turn_cursor(manager, cell: Vector2i) -> void:
	if manager.EventBus == null or not manager.EventBus.has_method("set_cursor_mode"):
		return
	if manager.selected_unit == null or not is_instance_valid(manager.selected_unit) or manager.selected_unit.data == null or manager.selected_unit.data.team != 0:
		manager.EventBus.set_cursor_mode("move")
		return
	var g = _grid(manager)
	var hovered_unit = g.get_unit_on_cell(cell)
	if hovered_unit != null and hovered_unit != manager.selected_unit and hovered_unit.data != null and hovered_unit.data.team != manager.selected_unit.data.team and manager._cached_attackable_enemy_cell_set.has(hovered_unit.grid_pos):
		manager.EventBus.set_cursor_mode("battle")
		var target_unit_id: int = hovered_unit.get_instance_id()
		if manager._hover_preview_mode != "attack":
			show_attack_preview_for_target(manager, hovered_unit)
		else:
			# 攻擊預覽底圖在同一回合內固定，切換敵人時避免整張重繪造成卡頓
			manager._hover_preview_target_unit_id = target_unit_id
		return
	if manager._hover_preview_mode != "move":
		show_move_preview_from_cache(manager)
	manager.EventBus.set_cursor_mode("move")
	if cell in manager._reachable_cells:
		var path = g.find_path(manager.selected_unit.grid_pos, cell, manager.selected_unit, true)
		if not path.is_empty():
			path.insert(0, manager.selected_unit.grid_pos)
		g.draw_path_preview(path)
	elif cell in manager._jump_down_cells:
		g.draw_path_preview([manager.selected_unit.grid_pos, cell])
	else:
		g.clear_path_preview()

static func show_attack_preview_for_target(manager, target) -> void:
	if not is_instance_valid(target) or target.data == null:
		return
	manager._hover_preview_mode = "attack"
	manager._hover_preview_target_unit_id = target.get_instance_id()
	manager.EventBus.tile_highlight_cleared.emit()
	if not manager._cached_unreachable_cells.is_empty():
		manager.EventBus.tile_highlight_requested.emit(manager._cached_unreachable_cells, "move_unreachable")
	if not manager._cached_attackable_enemy_cells.is_empty():
		manager.EventBus.tile_highlight_requested.emit(manager._cached_attackable_enemy_cells, "attackable_enemy")
	if not manager._jump_down_cells.is_empty():
		manager.EventBus.tile_highlight_requested.emit(manager._jump_down_cells, "jump_down")
	if not manager._cached_basic_attack_range_cells.is_empty():
		manager.EventBus.tile_highlight_requested.emit(manager._cached_basic_attack_range_cells, "attack")
	manager.EventBus.tile_highlight_requested.emit([target.grid_pos], "select")

static func show_move_preview_from_cache(manager) -> void:
	manager._hover_preview_mode = "move"
	manager._hover_preview_target_unit_id = 0
	manager.EventBus.tile_highlight_cleared.emit()
	if not manager._cached_unreachable_cells.is_empty():
		manager.EventBus.tile_highlight_requested.emit(manager._cached_unreachable_cells, "move_unreachable")
	if not manager._cached_attackable_enemy_cells.is_empty():
		manager.EventBus.tile_highlight_requested.emit(manager._cached_attackable_enemy_cells, "attackable_enemy")
	if not manager._jump_down_cells.is_empty():
		manager.EventBus.tile_highlight_requested.emit(manager._jump_down_cells, "jump_down")

# ═══════════════════════════════════════════════════════════════
#  快取攻擊格計算
# ═══════════════════════════════════════════════════════════════

static func get_basic_attack_range_cells_from_unit(manager, attacker) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if attacker == null or not is_instance_valid(attacker) or attacker.data == null:
		return cells
	var attack_query_range: int = attacker.data.attack_range
	if manager._is_ranged_basic_attack(attacker):
		attack_query_range += manager._get_max_downhill_range_bonus(attacker.grid_pos)
	var g = _grid(manager)
	cells = g.get_cells_in_range(attacker.grid_pos, attack_query_range) if "map_radius" in g else g.get_cells_in_range_8(attacker.grid_pos, attack_query_range)
	if manager._is_ranged_basic_attack(attacker):
		cells = cells.filter(func(cell: Vector2i) -> bool:
			return manager._is_in_effective_range_with_high_ground_bonus(attacker.grid_pos, cell, attacker.data.attack_range)
		)
	else:
		cells = cells.filter(func(cell: Vector2i) -> bool:
			return manager._can_melee_target_from_cell(attacker.grid_pos, cell)
		)
	if manager._is_linear_trajectory_basic_attack(attacker):
		cells = cells.filter(func(cell: Vector2i) -> bool:
			return manager._has_basic_attack_line_of_sight(attacker, attacker.grid_pos, cell)
		)
	return cells

## 快速判斷哪些敵人可被攻擊（含移動後），不做 A* 路徑搜尋
## 利用已算好的 _reachable_tiered 逐格比對，僅做範圍 + LoS 檢查
static func build_attackable_enemy_cells_fast(manager) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if manager.selected_unit == null or not is_instance_valid(manager.selected_unit) or manager.selected_unit.data == null:
		return cells
	if manager.selected_unit.current_ap < BasicAttackSystem.BASIC_ATTACK_AP_COST:
		return cells
	var max_move_ap: int = manager.selected_unit.current_ap - BasicAttackSystem.BASIC_ATTACK_AP_COST
	for u in manager.all_units:
		if not is_instance_valid(u) or not u.is_alive or u == manager.selected_unit:
			continue
		if u.data == null or u.data.team == manager.selected_unit.data.team:
			continue
		# 先嘗試從目前位置直接攻擊（最快路徑）
		if manager._can_basic_attack_target_from_cell(manager.selected_unit, manager.selected_unit.grid_pos, u.grid_pos):
			cells.append(u.grid_pos)
			continue
		# 否則遍歷可到達格，確認是否有格能攻到此敵人
		var found := false
		for cell: Vector2i in manager._reachable_tiered.keys():
			if cell == u.grid_pos:
				continue
			var occupant = _grid(manager).get_unit_on_cell(cell)
			if occupant != null and occupant != manager.selected_unit:
				continue
			if int(manager._reachable_tiered[cell]) > max_move_ap:
				continue
			if manager._can_basic_attack_target_from_cell(manager.selected_unit, cell, u.grid_pos):
				found = true
				break
		if found:
			cells.append(u.grid_pos)
	return cells
