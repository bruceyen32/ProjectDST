extends BaseEnemyAI

const OPENING_ROUNDS: int = 2
const OPENING_ACTION_BUDGET: int = 2
const COOLDOWN_ACTION_BUDGET: int = 1

func run_turn(manager) -> void:
	if owner_unit == null or not is_instance_valid(owner_unit):
		manager.advance_turn()
		return

	manager._enter_state(manager.BattleState.ANIMATING)
	if manager.battle_camera and manager.battle_camera.has_method("start_follow_unit"):
		manager.battle_camera.start_follow_unit(owner_unit, true)
	await manager.get_tree().create_timer(0.5).timeout

	var action_plan: Dictionary = select_action(manager)
	var decision_budget: int = int(action_plan.get("max_decisions", COOLDOWN_ACTION_BUDGET))
	var decisions_taken: int = 0
	while decisions_taken < decision_budget and is_instance_valid(owner_unit) and owner_unit.is_alive and owner_unit.current_ap > 0:
		var target = _pick_target(manager)
		if target == null:
			break

		if await EnemyAI._enemy_try_basic_attack(manager, owner_unit, target):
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
	var current_round: int = int(manager.round_number)
	if current_round <= OPENING_ROUNDS:
		return {
			"mode": "opening",
			"max_decisions": OPENING_ACTION_BUDGET,
		}
	return {
		"mode": "cooldown",
		"max_decisions": COOLDOWN_ACTION_BUDGET,
	}

func get_priority_targets(manager) -> Array:
	var player_units: Array = manager.all_units.filter(func(unit): return unit.is_alive and unit.data.team == 0)
	player_units.sort_custom(func(a, b): return manager._manhattan(owner_unit.grid_pos, a.grid_pos) < manager._manhattan(owner_unit.grid_pos, b.grid_pos))
	return player_units

func _pick_target(manager):
	var targets: Array = get_priority_targets(manager)
	if targets.is_empty():
		return null
	return targets[0]