extends BaseEnemyAI

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const StealthSystem = preload("res://scripts/battle/StealthSystem.gd")
const BasicAttackSystem = preload("res://scripts/battle/BasicAttackSystem.gd")

static func _grid(manager):
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid

const EDGE_MARGIN: int = 2
const EXECUTE_KNOCKBACK_FORCE: int = 1
const EXECUTE_DECISION_BUDGET: int = 1
const SETUP_DECISION_BUDGET: int = 2

func run_turn(manager) -> void:
	if owner_unit == null or not is_instance_valid(owner_unit):
		manager.advance_turn()
		return

	manager._enter_state(manager.BattleState.ANIMATING)
	if manager.battle_camera and manager.battle_camera.has_method("start_follow_unit"):
		manager.battle_camera.start_follow_unit(owner_unit, true)
	await manager.get_tree().create_timer(0.5).timeout

	var action_plan: Dictionary = select_action(manager)
	var decision_budget: int = int(action_plan.get("max_decisions", SETUP_DECISION_BUDGET))
	var decisions_taken: int = 0
	while decisions_taken < decision_budget and is_instance_valid(owner_unit) and owner_unit.is_alive and owner_unit.current_ap > 0:
		var target = _pick_target(manager)
		if target == null:
			break

		if await EnemyAI.try_skill_test_ranged_retreat(manager, owner_unit, target):
			decisions_taken += 1
			continue

		if await _try_trap_throw(manager, target):
			decisions_taken += 1
			continue

		if await EnemyAI._enemy_move_toward_target(manager, owner_unit, target):
			decisions_taken += 1
			if not is_instance_valid(owner_unit) or not owner_unit.is_alive:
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

func select_action(manager) -> Dictionary:
	var target = _pick_target(manager)
	if target != null and _is_edge_exposed(manager, target):
		return {
			"mode": "execute",
			"max_decisions": EXECUTE_DECISION_BUDGET,
		}
	return {
		"mode": "setup",
		"max_decisions": SETUP_DECISION_BUDGET,
	}

func get_priority_targets(manager) -> Array:
	var player_units: Array = manager.all_units.filter(func(unit):
		return unit != null and is_instance_valid(unit) and unit.is_alive and unit.data != null \
			and int(unit.data.team) == 0 \
			and StealthSystem.can_hostile_single_target(manager, owner_unit, unit)
	)
	player_units.sort_custom(func(a, b):
		var a_edge_score: int = _edge_score(manager, a)
		var b_edge_score: int = _edge_score(manager, b)
		if a_edge_score == b_edge_score:
			return manager._manhattan(owner_unit.grid_pos, a.grid_pos) < manager._manhattan(owner_unit.grid_pos, b.grid_pos)
		return a_edge_score < b_edge_score
	)
	return player_units

func _pick_target(manager):
	var taunt_target = manager.get_taunt_attack_target(owner_unit)
	if taunt_target != null:
		return taunt_target
	var targets: Array = get_priority_targets(manager)
	if targets.is_empty():
		return null
	return targets[0]

func _try_trap_throw(manager, target) -> bool:
	if owner_unit.current_ap < BasicAttackSystem.BASIC_ATTACK_AP_COST:
		return false
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return false
	if not StealthSystem.can_hostile_single_target(manager, owner_unit, target):
		return false
	if not manager._can_displace_target(target):
		return false
	if not manager._is_in_basic_attack_range(owner_unit, target.grid_pos):
		return false
	if not manager._has_basic_attack_line_of_sight(owner_unit, owner_unit.grid_pos, target.grid_pos):
		return false

	owner_unit.spend_ap(BasicAttackSystem.BASIC_ATTACK_AP_COST)
	owner_unit.face_towards_cell(target.grid_pos)
	if manager._is_linear_trajectory_basic_attack(owner_unit):
		await manager._play_projectile(_grid(manager).cell_to_world(owner_unit.grid_pos), _grid(manager).cell_to_world(target.grid_pos), Color(0.96, 0.92, 0.78, 1.0), 850.0)

	var damage: int = int(owner_unit.data.get_effective_attack())
	var hit_result: Dictionary = await CombatResolver.apply_combat_damage(manager, owner_unit, target, damage, true)
	var final_target = hit_result.get("final_target", target)
	if is_instance_valid(final_target) and final_target.is_alive and manager._can_displace_target(final_target):
		await manager._apply_knockback(final_target, owner_unit.grid_pos, EXECUTE_KNOCKBACK_FORCE, owner_unit)
	await manager.get_tree().create_timer(0.3).timeout
	return true

func _is_edge_exposed(manager, target) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var g = _grid(manager)
	if g == null:
		return false
	if "map_radius" in g:
		return g.get_neighbors(target.grid_pos).size() < 6
	var map_w: int = int(g.map_width)
	var map_h: int = int(g.map_height)
	var x: int = int(target.grid_pos.x)
	var y: int = int(target.grid_pos.y)
	return x <= EDGE_MARGIN or y <= EDGE_MARGIN or x >= map_w - 1 - EDGE_MARGIN or y >= map_h - 1 - EDGE_MARGIN

func _edge_score(manager, target) -> int:
	if target == null or not is_instance_valid(target):
		return 999999
	var g = _grid(manager)
	if g == null:
		return 999999
	if "map_radius" in g:
		return g.map_radius - g.hex_distance(Vector2i.ZERO, target.grid_pos)
	var map_w: int = int(g.map_width)
	var map_h: int = int(g.map_height)
	var x: int = int(target.grid_pos.x)
	var y: int = int(target.grid_pos.y)
	var left_dist: int = x
	var top_dist: int = y
	var right_dist: int = map_w - 1 - x
	var bottom_dist: int = map_h - 1 - y
	return mini(mini(left_dist, right_dist), mini(top_dist, bottom_dist))
