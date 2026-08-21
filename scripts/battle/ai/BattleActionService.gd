class_name BattleActionService
extends RefCounted

## 玩家與 AI 都可使用的 UI 無關戰鬥行動邊界。
## 目前先由正式 AI 使用；玩家 UI 後續可逐步改接此 API。

const BasicAttackSystem = preload("res://scripts/battle/BasicAttackSystem.gd")
const SkillExecutor = preload("res://scripts/battle/skills/SkillExecutor.gd")
const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const TargetingSystem = preload("res://scripts/battle/TargetingSystem.gd")

static func get_skill_target_cells(manager, caster, skill) -> Array:
	if not can_consider_skill(manager, caster, skill):
		return []
	var cells: Array = TargetingSystem.get_skill_targetable_cells(manager, caster, skill)
	cells = SkillExecutor.filter_targetable_cells(manager, caster, skill, cells)
	return cells.filter(func(cell): return _validate_skill_target_relationship(manager, caster, skill, cell))

static func can_consider_skill(manager, caster, skill) -> bool:
	if manager == null or caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return false
	if skill == null:
		return false
	var ap_cost := int(manager.get_effective_skill_ap_cost(caster, skill)) if manager.has_method("get_effective_skill_ap_cost") else int(skill.ap_cost)
	if bool(skill.is_passive) or caster.current_ap < ap_cost:
		return false
	if caster.has_method("is_skill_on_cooldown") and caster.is_skill_on_cooldown(skill):
		return false
	if SkillExecutor.is_two_phase_skill(skill):
		return false
	if SkillExecutor.blocks_when_rooted(manager, caster, skill) \
	and StatusSystem.get_status_rounds(manager._root_rounds_by_unit, caster) > 0:
		return false
	return true

static func validate_skill_target(manager, caster, skill, target_cell: Vector2i) -> bool:
	if not can_consider_skill(manager, caster, skill):
		return false
	var legal_cells: Array = TargetingSystem.get_skill_targetable_cells(manager, caster, skill)
	legal_cells = SkillExecutor.filter_targetable_cells(manager, caster, skill, legal_cells)
	if not target_cell in legal_cells:
		return false
	return _validate_skill_target_relationship(manager, caster, skill, target_cell)

static func _validate_skill_target_relationship(manager, caster, skill, target_cell: Vector2i) -> bool:
	var target = _grid(manager).get_unit_on_cell(target_cell)
	if not TargetingSystem.can_select_single_target(manager, caster, skill, target):
		return false
	if skill.effect_pattern != SkillData.EffectPattern.SINGLE:
		return true
	if target == null:
		return bool(skill.can_target_empty_cell)
	if target.data == null:
		return false
	var same_team: bool = int(target.data.team) == int(caster.data.team)
	match skill.target_type:
		SkillData.TargetType.SINGLE_ENEMY:
			return not same_team
		SkillData.TargetType.SINGLE_ALLY:
			return same_team
		SkillData.TargetType.SELF:
			return target == caster
	return true

static func execute(manager, action: EnemyActionPlan) -> Dictionary:
	match action.action_type:
		EnemyActionPlan.ActionType.MOVE:
			return await execute_move(manager, action.actor, action.target_cell)
		EnemyActionPlan.ActionType.BASIC_ATTACK:
			return await execute_basic_attack(manager, action.actor, action.target_unit)
		EnemyActionPlan.ActionType.SKILL:
			return await execute_skill(manager, action.actor, action.skill, action.target_cell)
		EnemyActionPlan.ActionType.END_TURN:
			return {"success": true, "ended": true}
	return {"success": false, "reason": "unsupported_action"}

static func execute_move(manager, unit, target_cell: Vector2i) -> Dictionary:
	if unit == null or not is_instance_valid(unit) or not unit.is_alive:
		return {"success": false, "reason": "invalid_actor"}
	if StatusSystem.get_status_rounds(manager._root_rounds_by_unit, unit) > 0:
		return {"success": false, "reason": "rooted"}
	var reachable: Dictionary = _grid(manager).get_reachable_tiered(
		unit.grid_pos, unit.movement_buffer, unit.data.move_rate, unit.current_ap, unit
	)
	if not reachable.has(target_cell) or target_cell == unit.grid_pos:
		return {"success": false, "reason": "unreachable"}
	var path: Array = _grid(manager).find_path(unit.grid_pos, target_cell, unit, true)
	if path.is_empty():
		return {"success": false, "reason": "path_changed"}
	await manager._move_unit_with_surface_checks(unit, path)
	return {"success": is_instance_valid(unit) and unit.is_alive, "reason": ""}

static func execute_basic_attack(manager, attacker, target) -> Dictionary:
	var plan: Dictionary = BasicAttackSystem.get_basic_attack_plan(manager, attacker, target)
	if not bool(plan.get("is_valid", false)):
		return {"success": false, "reason": "invalid_basic_attack"}
	var path: Array = plan.get("move_path", [])
	if not path.is_empty():
		await manager._move_unit_with_surface_checks(attacker, path)
	if attacker == null or not is_instance_valid(attacker) or not attacker.is_alive:
		return {"success": false, "reason": "actor_interrupted"}
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return {"success": false, "reason": "target_changed"}
	if attacker.current_ap < BasicAttackSystem.BASIC_ATTACK_AP_COST \
	or not BasicAttackSystem.can_basic_attack_target_from_cell(manager, attacker, attacker.grid_pos, target.grid_pos):
		return {"success": false, "reason": "attack_changed"}
	var executed: bool = await BasicAttackSystem.execute_basic_attack(manager, attacker, target)
	return {"success": executed, "reason": "" if executed else "target_hidden"}

static func execute_skill(manager, caster, skill, target_cell: Vector2i) -> Dictionary:
	if not validate_skill_target(manager, caster, skill, target_cell):
		return {"success": false, "reason": "invalid_skill_target"}
	var ap_cost := int(manager.get_effective_skill_ap_cost(caster, skill)) if manager.has_method("get_effective_skill_ap_cost") else int(skill.ap_cost)
	if not caster.spend_ap(ap_cost):
		return {"success": false, "reason": "insufficient_ap"}
	if manager.has_method("consume_next_skill_ap_discount"):
		manager.consume_next_skill_ap_discount(caster)
	caster.face_towards_cell(target_cell)
	await manager._execute_skill(caster, skill, target_cell)
	if is_instance_valid(caster) and caster.has_method("put_skill_on_cooldown"):
		caster.put_skill_on_cooldown(skill)
	return {"success": true, "reason": ""}

static func _grid(manager):
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid
