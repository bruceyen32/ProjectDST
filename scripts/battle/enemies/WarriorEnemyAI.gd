extends BaseEnemyAI

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const StealthSystem = preload("res://scripts/battle/StealthSystem.gd")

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
		if await _try_skill_test_push(manager, target):
			decisions_taken += 1
			continue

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
	var player_units: Array = manager.all_units.filter(func(unit):
		return unit != null and is_instance_valid(unit) and unit.is_alive and unit.data != null \
			and int(unit.data.team) == 0 \
			and StealthSystem.can_hostile_single_target(manager, owner_unit, unit)
	)
	player_units.sort_custom(func(a, b): return manager._manhattan(owner_unit.grid_pos, a.grid_pos) < manager._manhattan(owner_unit.grid_pos, b.grid_pos))
	return player_units

func _pick_target(manager):
	var taunt_target = manager.get_taunt_attack_target(owner_unit)
	if taunt_target != null:
		return taunt_target
	var targets: Array = get_priority_targets(manager)
	if targets.is_empty():
		return null
	return targets[0]

func _try_skill_test_push(manager, target) -> bool:
	if not manager.skill_test_mode or owner_unit == null or owner_unit.data == null:
		return false
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return false
	if not StealthSystem.can_hostile_single_target(manager, owner_unit, target):
		return false
	var push_skill = null
	for skill in owner_unit.data.get_effective_skills():
		if skill != null and String(skill.skill_name_key) == "skill.warrior_push.name":
			push_skill = skill
			break
	if push_skill == null or owner_unit.current_ap < push_skill.ap_cost:
		return false
	if owner_unit.has_method("is_skill_on_cooldown") and owner_unit.is_skill_on_cooldown(push_skill):
		return false
	if not manager._is_in_basic_attack_range(owner_unit, target.grid_pos):
		return false
	if not manager.can_target_with_height(owner_unit.grid_pos, target.grid_pos, 0, 1):
		return false

	owner_unit.spend_ap(push_skill.ap_cost)
	owner_unit.face_towards_cell(target.grid_pos)
	var damage: int = int(push_skill.base_damage + owner_unit.data.get_effective_attack() * push_skill.damage_multiplier)
	var hit_result: Dictionary = await CombatResolver.apply_combat_damage(manager, owner_unit, target, damage, true, Color.WHITE, push_skill)
	var displaced_target = hit_result.get("final_target", target)
	if is_instance_valid(displaced_target) and displaced_target.is_alive and manager._can_displace_target(displaced_target):
		await manager._apply_knockback(displaced_target, owner_unit.grid_pos, push_skill.knockback_force, owner_unit)
	if owner_unit.has_method("put_skill_on_cooldown"):
		owner_unit.put_skill_on_cooldown(push_skill)
	manager.EventBus.unit_used_skill.emit(owner_unit, push_skill.skill_name_key, [target.grid_pos])
	return true
