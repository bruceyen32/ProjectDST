extends RefCounted

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const RogueSkillLogic = preload("res://scripts/battle/skills/RogueSkillLogic.gd")
const StealthSystem = preload("res://scripts/battle/StealthSystem.gd")
const BasicAttackSystem = preload("res://scripts/battle/BasicAttackSystem.gd")

static func _grid(manager):
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid

# ═══════════════════════════════════════════════════════════════
#  敵方 AI（簡易：移近 + 攻擊）
# ═══════════════════════════════════════════════════════════════

static func run_enemy_ai(manager, unit) -> void:
	manager._enter_state(manager.BattleState.ANIMATING)
	if manager.battle_camera and manager.battle_camera.has_method("start_follow_unit"):
		manager.battle_camera.start_follow_unit(unit, true)
	await manager.get_tree().create_timer(0.5).timeout  # 敵方思考延遲（視覺反饋）

	var decisions_taken: int = 0
	while decisions_taken < 2 and is_instance_valid(unit) and unit.is_alive and unit.current_ap > 0:
		var target = _select_target_by_behavior(manager, unit)
		if target == null:
			break

		# 技能測試關的遠程敵人會先嘗試拉開戰士，再維持射程攻擊，
		# 方便驗證戰士的追擊、突進與嘲諷互動。
		if await try_skill_test_ranged_retreat(manager, unit, target):
			decisions_taken += 1
			continue

		if await _enemy_try_basic_attack(manager, unit, target):
			decisions_taken += 1
			continue

		if await _enemy_move_toward_target(manager, unit, target):
			decisions_taken += 1
			if not is_instance_valid(unit) or not unit.is_alive:
				await manager.get_tree().create_timer(0.1).timeout
				if manager.battle_camera and manager.battle_camera.has_method("stop_follow"):
					manager.battle_camera.stop_follow()
				if manager.state != manager.BattleState.BATTLE_END:
					manager._begin_next_turn()
				return
			continue

		break

	await manager.get_tree().create_timer(0.3).timeout
	if manager.battle_camera and manager.battle_camera.has_method("stop_follow"):
		manager.battle_camera.stop_follow()
	if manager.state != manager.BattleState.BATTLE_END:
		manager.advance_turn()

static func _select_target_by_behavior(manager, unit):
	var taunt_target = manager.get_taunt_attack_target(unit)
	if taunt_target != null:
		return taunt_target
	var behavior_tag: String = ""
	if unit != null and unit.data != null:
		behavior_tag = String(unit.data.ai_behavior_tag)

	match behavior_tag:
		"anti_mobility":
			return _get_high_mobility_player_unit(manager, unit)
		"resource_lock":
			return _get_high_ap_player_unit(manager, unit)
		"trap_thrower":
			return _get_edge_exposed_player_unit(manager, unit)
		_:
			return _get_nearest_player_unit(manager, unit)

static func _get_nearest_player_unit(manager, unit):
	var player_units: Array = _get_targetable_player_units(manager, unit)
	if player_units.is_empty():
		return null
	var nearest = player_units[0]
	for pu in player_units:
		if manager._manhattan(unit.grid_pos, pu.grid_pos) < manager._manhattan(unit.grid_pos, nearest.grid_pos):
			nearest = pu
	return nearest

static func _get_high_mobility_player_unit(manager, unit):
	var player_units: Array = _get_targetable_player_units(manager, unit)
	if player_units.is_empty():
		return null

	var best = player_units[0]
	for pu in player_units:
		var pu_score: int = int(pu.data.move_range) + int(pu.data.speed)
		var best_score: int = int(best.data.move_range) + int(best.data.speed)
		if pu_score > best_score:
			best = pu
	return best

static func _get_high_ap_player_unit(manager, unit):
	var player_units: Array = _get_targetable_player_units(manager, unit)
	if player_units.is_empty():
		return null

	var best = player_units[0]
	for pu in player_units:
		if int(pu.current_ap) > int(best.current_ap):
			best = pu
	return best

static func _get_edge_exposed_player_unit(manager, unit):
	var player_units: Array = _get_targetable_player_units(manager, unit)
	if player_units.is_empty():
		return null

	var g = _grid(manager)
	if g == null:
		return _get_nearest_player_unit(manager, unit)

	var margin: int = 2
	if "map_radius" in g:
		for pu in player_units:
			if g.get_neighbors(pu.grid_pos).size() < 6:
				return pu
	else:
		var map_w: int = int(g.map_width)
		var map_h: int = int(g.map_height)
		for pu in player_units:
			var x: int = int(pu.grid_pos.x)
			var y: int = int(pu.grid_pos.y)
			if x <= margin or y <= margin or x >= map_w - 1 - margin or y >= map_h - 1 - margin:
				return pu

	return _get_nearest_player_unit(manager, unit)


static func _get_targetable_player_units(manager, observer) -> Array:
	return manager.all_units.filter(func(candidate):
		return candidate != null and is_instance_valid(candidate) and candidate.is_alive \
			and candidate.data != null and int(candidate.data.team) == 0 \
			and StealthSystem.can_hostile_single_target(manager, observer, candidate)
	)

## 僅限技能測試關：遠程敵人在仍可攻擊目前目標時，優先移至離戰士更遠的射擊格。
## 挑釁中的敵人必須維持對施放者的絕對優先權，因此不套用此測試行為。
static func try_skill_test_ranged_retreat(manager, unit, attack_target) -> bool:
	if manager == null or not manager.skill_test_mode:
		return false
	if unit == null or not is_instance_valid(unit) or not unit.is_alive or unit.data == null:
		return false
	if int(unit.data.attack_range) <= 1:
		return false
	if manager.get_taunt_attack_target(unit) != null:
		return false
	if attack_target == null or not is_instance_valid(attack_target) or not attack_target.is_alive:
		return false

	var warrior = _get_test_warrior(manager)
	if warrior == null:
		return false
	# 只在目前已可攻擊時後撤；尚未進入射程時仍應正常接近目標。
	if not manager._is_in_basic_attack_range(unit, attack_target.grid_pos):
		return false

	var current_distance: int = _cell_distance(manager, unit.grid_pos, warrior.grid_pos)
	var reachable_tiered: Dictionary = _grid(manager).get_reachable_tiered(
		unit.grid_pos, unit.movement_buffer, unit.data.move_rate, unit.current_ap, unit
	)
	var reachable: Array = reachable_tiered.keys()
	var retreat_cell := Vector2i(-9999, -9999)
	var retreat_distance: int = current_distance
	var retreat_ap_cost: int = 2147483647
	for cell in reachable:
		if not manager._is_in_basic_attack_range_from_cell(unit, cell, attack_target.grid_pos):
			continue
		if not manager._has_basic_attack_line_of_sight(unit, cell, attack_target.grid_pos):
			continue
		var distance: int = _cell_distance(manager, cell, warrior.grid_pos)
		if distance <= current_distance:
			continue
		var ap_cost: int = int(reachable_tiered.get(cell, 2147483647))
		# 預留一點 AP 給緊接著的基本攻擊，避免後撤後沒有行動力射擊。
		if ap_cost > unit.current_ap - 1:
			continue
		if distance > retreat_distance or (distance == retreat_distance and ap_cost < retreat_ap_cost):
			retreat_cell = cell
			retreat_distance = distance
			retreat_ap_cost = ap_cost

	if retreat_cell == Vector2i(-9999, -9999):
		return false
	var path: Array = _grid(manager).find_path(unit.grid_pos, retreat_cell, unit)
	if path.is_empty():
		return false
	await manager._move_unit_with_surface_checks(unit, path)
	return true

static func _get_test_warrior(manager):
	for candidate in manager.all_units:
		if candidate == null or not is_instance_valid(candidate) or not candidate.is_alive or candidate.data == null:
			continue
		if candidate.data.team == 0 and String(candidate.data.class_id) == "warrior":
			return candidate
	return null

static func _cell_distance(manager, a: Vector2i, b: Vector2i) -> int:
	var g = _grid(manager)
	if g != null and "map_radius" in g:
		return g.hex_distance(a, b)
	return abs(a.x - b.x) + abs(a.y - b.y)

static func _enemy_move_toward_target(manager, unit, target) -> bool:
	var ai_tiered = _grid(manager).get_reachable_tiered(
		unit.grid_pos, unit.movement_buffer, unit.data.move_rate, unit.current_ap, unit
	)
	var reachable: Array = ai_tiered.keys()
	if reachable.is_empty():
		return false

	# 先做全域規劃：找出「可從該格攻擊目標」的落點，避免卡在牆邊局部最短來回。
	var goals: Array[Vector2i] = _enemy_get_attack_goal_cells(manager, unit, target)
	if goals.is_empty():
		goals = _enemy_get_chase_goal_cells(manager, unit, target)

	var planned_path: Array[Vector2i] = _enemy_find_shortest_path_to_any_goal(manager, unit, goals)
	if not planned_path.is_empty():
		var reachable_lookup: Dictionary = {}
		for cell in reachable:
			reachable_lookup[cell] = true

		var move_path: Array[Vector2i] = []
		for step in planned_path:
			if not reachable_lookup.has(step):
				break
			move_path.append(step)

		if not move_path.is_empty():
			await manager._move_unit_with_surface_checks(unit, move_path)
			return true

	# 備援：維持原本的局部最短策略，避免在無可規劃路徑時卡死。
	reachable.sort_custom(func(a, b): return manager._manhattan(a, target.grid_pos) < manager._manhattan(b, target.grid_pos))
	var best: Vector2i = reachable[0]
	if best == unit.grid_pos:
		return false
	var fallback_path = _grid(manager).find_path(unit.grid_pos, best, unit)
	if fallback_path.is_empty():
		return false
	await manager._move_unit_with_surface_checks(unit, fallback_path)
	return true

static func _enemy_get_attack_goal_cells(manager, unit, target) -> Array[Vector2i]:
	var goals: Array[Vector2i] = []
	var g = _grid(manager)
	if g == null or target == null or not is_instance_valid(target):
		return goals

	for cell in g.get_all_cells():
		if cell == target.grid_pos:
			continue
		if g.is_obstacle_cell(cell):
			continue
		var occupant = g.get_unit_on_cell(cell)
		if occupant != null and occupant != unit:
			continue
		if not manager._is_in_basic_attack_range_from_cell(unit, cell, target.grid_pos):
			continue
		if not manager._has_basic_attack_line_of_sight(unit, cell, target.grid_pos):
			continue
		goals.append(cell)

	return goals

static func _enemy_get_chase_goal_cells(manager, unit, target) -> Array[Vector2i]:
	var goals: Array[Vector2i] = []
	var g = _grid(manager)
	if g == null or target == null or not is_instance_valid(target):
		return goals

	if "map_radius" in g:
		for cell in g.get_neighbors(target.grid_pos):
			if g.is_obstacle_cell(cell):
				continue
			var occupant = g.get_unit_on_cell(cell)
			if occupant != null and occupant != unit:
				continue
			goals.append(cell)
	else:
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var cell = target.grid_pos + Vector2i(dx, dy)
				if cell == target.grid_pos:
					continue
				if not g.is_valid_cell(cell):
					continue
				if g.is_obstacle_cell(cell):
					continue
				var occupant = g.get_unit_on_cell(cell)
				if occupant != null and occupant != unit:
					continue
				goals.append(cell)

	return goals

static func _enemy_find_shortest_path_to_any_goal(manager, unit, goals: Array[Vector2i]) -> Array[Vector2i]:
	var best_path: Array[Vector2i] = []
	var best_len: int = 2147483647
	for goal in goals:
		var path = _grid(manager).find_path(unit.grid_pos, goal, unit)
		if path.is_empty():
			continue
		if path.size() < best_len:
			best_len = path.size()
			best_path = path
	return best_path

static func _enemy_try_basic_attack(manager, unit, target) -> bool:
	if unit.current_ap < BasicAttackSystem.BASIC_ATTACK_AP_COST:
		return false
	if not is_instance_valid(target) or not target.is_alive:
		return false
	if not StealthSystem.can_hostile_single_target(manager, unit, target):
		return false
	if not manager._is_in_basic_attack_range(unit, target.grid_pos):
		return false
	if not manager._has_basic_attack_line_of_sight(unit, unit.grid_pos, target.grid_pos):
		return false
	unit.spend_ap(BasicAttackSystem.BASIC_ATTACK_AP_COST)
	unit.face_towards_cell(target.grid_pos)
	if manager._is_linear_trajectory_basic_attack(unit):
		await manager._play_projectile(_grid(manager).cell_to_world(unit.grid_pos), _grid(manager).cell_to_world(target.grid_pos), Color(0.96, 0.92, 0.78, 1.0), 850.0)
	var dmg = unit.data.get_effective_attack()
	var hit_result: Dictionary = await CombatResolver.apply_combat_damage(manager, unit, target, dmg)
	var final_target = hit_result.get("final_target", target)
	RogueSkillLogic.process_basic_attack_hit(manager, unit, final_target)
	await manager.get_tree().create_timer(0.3).timeout
	return true
