extends RefCounted

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const RogueSkillLogic = preload("res://scripts/battle/skills/RogueSkillLogic.gd")
const StealthSystem = preload("res://scripts/battle/StealthSystem.gd")

## 普攻是固定的基礎 AP 支出；所有玩家與敵方執行路徑皆應共用此值。
const BASIC_ATTACK_AP_COST := 2

static func _grid(manager):
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid

# ═══════════════════════════════════════════════════════════════
#  普攻執行
# ═══════════════════════════════════════════════════════════════

static func execute_basic_attack(manager, attacker, target) -> bool:
	if not StealthSystem.can_hostile_single_target(manager, attacker, target):
		return false
	attacker.spend_ap(BASIC_ATTACK_AP_COST)
	if attacker != null and is_instance_valid(attacker):
		attacker.face_towards_cell(target.grid_pos)
	if manager._is_linear_trajectory_basic_attack(attacker):
		await manager._play_projectile(
			_grid(manager).cell_to_world(attacker.grid_pos),
			_grid(manager).cell_to_world(target.grid_pos),
			Color(0.96, 0.92, 0.78, 1.0),
			850.0
		)
	var damage = attacker.data.get_effective_attack()
	var hit_result: Dictionary = await CombatResolver.apply_combat_damage(manager, attacker, target, damage)
	var final_target = hit_result.get("final_target", target)
	if int(hit_result.get("damage", 0)) > 0:
		StealthSystem.consume_stealth_on_attack(manager, attacker)
	StealthSystem.finish_active_attack(manager, attacker)
	RogueSkillLogic.process_basic_attack_hit(manager, attacker, final_target)
	await manager.get_tree().create_timer(0.3).timeout
	return true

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
	if not StealthSystem.can_hostile_single_target(manager, attacker, target):
		return plan
	if attacker.current_ap < BASIC_ATTACK_AP_COST or attacker.data.team == target.data.team:
		return plan
	if can_basic_attack_target_from_cell(manager, attacker, attacker.grid_pos, target.grid_pos):
		plan["is_valid"] = true
		plan["total_ap_cost"] = BASIC_ATTACK_AP_COST
		return plan

	var best_total_ap := 2147483647
	var best_move_ap := 2147483647
	var best_path_len := 2147483647
	var best_path: Array = []
	for goal in get_basic_attack_goal_cells(manager, attacker, target):
		var path = _grid(manager).find_path(attacker.grid_pos, goal, attacker, true)
		if goal != attacker.grid_pos and path.is_empty():
			continue
		var move_ap_cost := get_path_move_ap_cost(manager, attacker, path)
		var total_ap_cost := move_ap_cost + BASIC_ATTACK_AP_COST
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
	var g = _grid(manager)
	if g == null or target == null or not is_instance_valid(target):
		return []
	var goals: Array[Vector2i] = []
	for cell in g.get_all_cells():
		if cell == target.grid_pos:
			continue
		if g.is_obstacle_cell(cell):
			continue
		var occupant = g.get_unit_on_cell(cell)
		if occupant != null and occupant != attacker:
			continue
		if not can_basic_attack_target_from_cell(manager, attacker, cell, target.grid_pos):
			continue
		goals.append(cell)
	return goals

static func can_basic_attack_target_from_cell(manager, attacker, from_cell: Vector2i, target_cell: Vector2i) -> bool:
	var target = _grid(manager).get_unit_on_cell(target_cell)
	if target != null and not StealthSystem.can_hostile_single_target(manager, attacker, target):
		return false
	if not manager._is_in_basic_attack_range_from_cell(attacker, from_cell, target_cell):
		return false
	if not has_basic_attack_line_of_sight(manager, attacker, from_cell, target_cell):
		return false
	return true

static func has_basic_attack_line_of_sight(manager, attacker, from_cell: Vector2i, target_cell: Vector2i) -> bool:
	if not manager._is_linear_trajectory_basic_attack(attacker):
		return true
	if manager._is_ranged_basic_attack(attacker):
		return _grid(manager).has_ranged_target_line_of_sight(from_cell, target_cell)
	return _grid(manager).has_linear_trajectory_line_of_sight(from_cell, target_cell)

static func get_path_move_ap_cost(manager, unit, path: Array) -> int:
	if unit == null or not is_instance_valid(unit) or unit.data == null:
		return 2147483647
	var buffer_cost := 0
	var prev_cell: Vector2i = unit.grid_pos
	for step_variant in path:
		var step: Vector2i = step_variant
		buffer_cost += _grid(manager).get_step_buffer_cost(prev_cell, step)
		prev_cell = step
	if buffer_cost <= unit.movement_buffer:
		return 0
	var shortfall: int = buffer_cost - unit.movement_buffer
	var move_rate: int = maxi(1, int(unit.data.move_rate))
	return (shortfall + move_rate - 1) / move_rate

static func is_actionable_basic_attack_target(manager, target) -> bool:
	var plan := get_basic_attack_plan(manager, manager.selected_unit, target)
	return bool(plan.get("is_valid", false))
