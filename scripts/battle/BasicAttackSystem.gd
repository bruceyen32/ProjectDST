extends RefCounted

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const RogueSkillLogic = preload("res://scripts/battle/skills/RogueSkillLogic.gd")

# ═══════════════════════════════════════════════════════════════
#  普攻執行
# ═══════════════════════════════════════════════════════════════

static func execute_basic_attack(manager, attacker, target) -> void:
	attacker.spend_ap(1)
	if attacker != null and is_instance_valid(attacker):
		attacker.face_towards_cell(target.grid_pos)
	if manager._is_linear_trajectory_basic_attack(attacker):
		await manager._play_projectile(
			manager.iso_grid.cell_to_world(attacker.grid_pos),
			manager.iso_grid.cell_to_world(target.grid_pos),
			Color(0.96, 0.92, 0.78, 1.0),
			850.0
		)
	var damage = attacker.data.get_effective_attack()
	var hit_result: Dictionary = await CombatResolver.apply_combat_damage(manager, attacker, target, damage)
	var final_target = hit_result.get("final_target", target)
	RogueSkillLogic.process_basic_attack_hit(manager, attacker, final_target)
	await manager.get_tree().create_timer(0.3).timeout

# ═══════════════════════════════════════════════════════════════
#  普攻規劃
# ═══════════════════════════════════════════════════════════════

static func get_basic_attack_plan(manager, attacker, target) -> Dictionary:
	var plan := {
		"is_valid": false,
		"move_path": [],
		"move_ap_cost": 0,
		"total_ap_cost": 0,
	}
	if attacker == null or not is_instance_valid(attacker) or attacker.data == null:
		return plan
	if target == null or not is_instance_valid(target) or not target.is_alive or target.data == null:
		return plan
	if attacker.current_ap < 1 or attacker.data.team == target.data.team:
		return plan
	if can_basic_attack_target_from_cell(manager, attacker, attacker.grid_pos, target.grid_pos):
		plan["is_valid"] = true
		plan["total_ap_cost"] = 1
		return plan

	var best_total_ap := 2147483647
	var best_move_ap := 2147483647
	var best_path_len := 2147483647
	var best_path: Array = []
	for goal in get_basic_attack_goal_cells(manager, attacker, target):
		var path = manager.iso_grid.find_path(attacker.grid_pos, goal, attacker, true)
		if goal != attacker.grid_pos and path.is_empty():
			continue
		var move_ap_cost := get_path_move_ap_cost(manager, attacker, path)
		var total_ap_cost := move_ap_cost + 1
		if total_ap_cost > attacker.current_ap:
			continue
		var path_len: int = path.size()
		if total_ap_cost < best_total_ap \
		or (total_ap_cost == best_total_ap and move_ap_cost < best_move_ap) \
		or (total_ap_cost == best_total_ap and move_ap_cost == best_move_ap and path_len < best_path_len):
			best_total_ap = total_ap_cost
			best_move_ap = move_ap_cost
			best_path_len = path_len
			best_path = path

	if best_total_ap == 2147483647:
		return plan
	plan["is_valid"] = true
	plan["move_path"] = best_path
	plan["move_ap_cost"] = best_move_ap
	plan["total_ap_cost"] = best_total_ap
	return plan

static func get_basic_attack_goal_cells(manager, attacker, target) -> Array[Vector2i]:
	var goals: Array[Vector2i] = []
	if manager.iso_grid == null or target == null or not is_instance_valid(target):
		return goals
	for x in range(manager.iso_grid.map_width):
		for y in range(manager.iso_grid.map_height):
			var cell := Vector2i(x, y)
			if cell == target.grid_pos:
				continue
			if manager.iso_grid.is_obstacle_cell(cell):
				continue
			var occupant = manager.iso_grid.get_unit_on_cell(cell)
			if occupant != null and occupant != attacker:
				continue
			if not can_basic_attack_target_from_cell(manager, attacker, cell, target.grid_pos):
				continue
			goals.append(cell)
	return goals

static func can_basic_attack_target_from_cell(manager, attacker, from_cell: Vector2i, target_cell: Vector2i) -> bool:
	if not manager._is_in_basic_attack_range_from_cell(attacker, from_cell, target_cell):
		return false
	if not has_basic_attack_line_of_sight(manager, attacker, from_cell, target_cell):
		return false
	return true

static func has_basic_attack_line_of_sight(manager, attacker, from_cell: Vector2i, target_cell: Vector2i) -> bool:
	if not manager._is_linear_trajectory_basic_attack(attacker):
		return true
	if manager._is_ranged_basic_attack(attacker):
		return manager.iso_grid.has_ranged_target_line_of_sight(from_cell, target_cell)
	# 近戰普攻不受蒸氣雲目標格封鎖，只檢查路徑中間阻擋。
	return manager.iso_grid.has_linear_trajectory_line_of_sight(from_cell, target_cell)

static func get_path_move_ap_cost(manager, unit, path: Array) -> int:
	if unit == null or not is_instance_valid(unit) or unit.data == null:
		return 2147483647
	var buffer_cost := 0
	var prev_cell: Vector2i = unit.grid_pos
	for step_variant in path:
		var step: Vector2i = step_variant
		buffer_cost += manager.iso_grid.get_step_buffer_cost(prev_cell, step)
		prev_cell = step
	if buffer_cost <= unit.movement_buffer:
		return 0
	var shortfall: int = buffer_cost - unit.movement_buffer
	var move_rate: int = maxi(1, int(unit.data.move_rate))
	return (shortfall + move_rate - 1) / move_rate

static func is_actionable_basic_attack_target(manager, target) -> bool:
	var plan := get_basic_attack_plan(manager, manager.selected_unit, target)
	return bool(plan.get("is_valid", false))
