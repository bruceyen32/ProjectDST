class_name EnemyActionGenerator
extends RefCounted

const BattleActionServiceScript = preload("res://scripts/battle/ai/BattleActionService.gd")
const BasicAttackSystem = preload("res://scripts/battle/BasicAttackSystem.gd")
const SkillExecutor = preload("res://scripts/battle/skills/SkillExecutor.gd")

static func generate(context: EnemyAIContext) -> Array[EnemyActionPlan]:
	var candidates: Array[EnemyActionPlan] = []
	if context == null or context.actor == null or not is_instance_valid(context.actor):
		return candidates
	_generate_basic_attacks(context, candidates)
	if context.difficulty_policy == null or context.difficulty_policy.allow_skill_optimization:
		_generate_skills(context, candidates)
	_generate_moves(context, candidates)
	_generate_custom_actions(context, candidates)
	var end_turn := EnemyActionPlan.new()
	end_turn.actor = context.actor
	end_turn.action_type = EnemyActionPlan.ActionType.END_TURN
	end_turn.target_cell = context.actor.grid_pos
	candidates.append(end_turn)
	var allowed: Array[EnemyActionPlan] = []
	for action in candidates:
		if _is_allowed_by_modifiers(context, action):
			allowed.append(action)
	return allowed

static func _generate_basic_attacks(context: EnemyAIContext, out: Array[EnemyActionPlan]) -> void:
	var forced_target = context.get_taunt_target()
	var targets: Array = [forced_target] if forced_target != null else context.get_player_units()
	for target in targets:
		var raw_plan := BasicAttackSystem.get_basic_attack_plan(context.manager, context.actor, target)
		if not bool(raw_plan.get("is_valid", false)):
			continue
		var action := EnemyActionPlan.new()
		action.action_type = EnemyActionPlan.ActionType.BASIC_ATTACK
		action.actor = context.actor
		action.target_unit = target
		action.target_cell = target.grid_pos
		action.move_path.assign(raw_plan.get("move_path", []))
		action.estimated_ap_cost = int(raw_plan.get("total_ap_cost", BasicAttackSystem.BASIC_ATTACK_AP_COST))
		out.append(action)

static func _generate_skills(context: EnemyAIContext, out: Array[EnemyActionPlan]) -> void:
	var actor = context.actor
	var forced_target = context.get_taunt_target()
	var has_visible_player := not context.get_player_units().is_empty()
	for skill in actor.data.get_effective_skills():
		if skill == null or bool(skill.is_passive) or SkillExecutor.is_two_phase_skill(skill):
			continue
		if not has_visible_player and skill.damage_type != SkillData.DamageType.HEAL:
			continue
		var cells := BattleActionServiceScript.get_skill_target_cells(context.manager, actor, skill)
		cells.sort_custom(func(a, b):
			return _rough_skill_cell_priority(context, skill, a) > _rough_skill_cell_priority(context, skill, b)
		)
		var cell_limit := context.difficulty_policy.candidate_limit if context.difficulty_policy != null else 10
		var cells_added := 0
		for cell_variant in cells:
			if cells_added >= cell_limit:
				break
			var cell: Vector2i = cell_variant
			var target = context.get_grid().get_unit_on_cell(cell)
			# Area skills may still catch a hidden unit incidentally, but the AI
			# must not deliberately center an action on its exact hidden cell.
			if target != null and context.is_visible_hostile(target) == false and target.data != null and int(target.data.team) != int(actor.data.team):
				continue
			if forced_target != null and skill.target_type == SkillData.TargetType.SINGLE_ENEMY and target != forced_target:
				continue
			var action := EnemyActionPlan.new()
			action.action_type = EnemyActionPlan.ActionType.SKILL
			action.actor = actor
			action.target_unit = target
			action.target_cell = cell
			action.skill = skill
			action.estimated_ap_cost = int(skill.ap_cost)
			out.append(action)
			cells_added += 1

static func _generate_moves(context: EnemyAIContext, out: Array[EnemyActionPlan]) -> void:
	var actor = context.actor
	var grid = context.get_grid()
	var reachable: Dictionary = grid.get_reachable_tiered(
		actor.grid_pos, actor.movement_buffer, actor.data.move_rate, actor.current_ap, actor
	)
	var cells: Array = reachable.keys()
	cells.erase(actor.grid_pos)
	if cells.is_empty():
		return
	var targets := context.get_player_units()
	var profile_limit: int = context.profile.movement_candidate_limit if context.profile != null else 8
	cells.sort_custom(func(a, b):
		return _rough_move_priority(context, a, targets) > _rough_move_priority(context, b, targets)
	)
	var added := 0
	for cell_variant in cells:
		if added >= profile_limit:
			break
		var cell: Vector2i = cell_variant
		if context.blackboard != null and context.blackboard.is_cell_reserved_by_other(cell, actor.get_instance_id()):
			continue
		var path: Array = grid.find_path(actor.grid_pos, cell, actor, true)
		if path.is_empty():
			continue
		var action := EnemyActionPlan.new()
		action.action_type = EnemyActionPlan.ActionType.MOVE
		action.actor = actor
		action.target_cell = cell
		action.move_path.assign(path)
		action.estimated_ap_cost = int(reachable.get(cell, 0))
		out.append(action)
		added += 1

static func _rough_move_priority(context: EnemyAIContext, cell: Vector2i, targets: Array) -> float:
	if targets.is_empty():
		return 0.0
	var current_nearest: int = 999999
	var nearest: int = 999999
	for target in targets:
		current_nearest = mini(current_nearest, context.grid_distance(context.actor.grid_pos, target.grid_pos))
		nearest = mini(nearest, context.grid_distance(cell, target.grid_pos))
	var ranged: bool = _desired_range(context) > 1
	var desired: int = _desired_range(context)
	var range_fit := get_move_range_priority(current_nearest, nearest, desired, ranged)
	var elevation: int = int(context.get_grid().get_cell_height(cell))
	return float(range_fit * 10 + elevation)

## 與計分器一致：安全射程內的遠程單位不把最大射程當作唯一理想格。
## 讓高地、危險地表等因素可在安全帶中選格，而非因剩餘 AP 一直往後退。
static func get_move_range_priority(current_distance: int, candidate_distance: int, desired_range: int, ranged: bool) -> float:
	if ranged and current_distance >= 2 and current_distance <= desired_range:
		if candidate_distance < 2:
			return -float(2 - candidate_distance)
		if candidate_distance > desired_range:
			return -float(candidate_distance - desired_range)
		return 0.0
	return -float(absi(candidate_distance - desired_range))

static func _rough_skill_cell_priority(context: EnemyAIContext, skill, cell: Vector2i) -> float:
	var target = context.get_grid().get_unit_on_cell(cell)
	if target != null and is_instance_valid(target) and target.data != null:
		var same_team := int(target.data.team) == int(context.actor.data.team)
		if skill.damage_type == SkillData.DamageType.HEAL:
			return 1000.0 + float(target.data.get_effective_max_hp() - target.current_hp) if same_team else -1000.0
		return 1000.0 - float(target.current_hp) if not same_team else -1000.0
	var nearest := 999999
	for player in context.get_player_units():
		nearest = mini(nearest, context.grid_distance(cell, player.grid_pos))
	return -float(nearest)

static func _desired_range(context: EnemyAIContext) -> int:
	var desired := maxi(1, int(context.actor.data.attack_range))
	if context.difficulty_policy == null or not context.difficulty_policy.allow_skill_optimization:
		return desired
	for skill in context.actor.data.get_effective_skills():
		if _is_usable_offensive_skill(context, skill):
			desired = maxi(desired, int(context.manager._get_effective_skill_range(skill)))
	return desired

static func _is_usable_offensive_skill(context: EnemyAIContext, skill) -> bool:
	if skill == null or bool(skill.is_passive) or context.actor.current_ap < int(skill.ap_cost):
		return false
	if skill.damage_type == SkillData.DamageType.HEAL:
		return false
	return skill.target_type in [SkillData.TargetType.SINGLE_ENEMY, SkillData.TargetType.AREA, SkillData.TargetType.LINE]

static func _generate_custom_actions(context: EnemyAIContext, out: Array[EnemyActionPlan]) -> void:
	for modifier in context.modifiers:
		if modifier != null and modifier.enabled:
			out.append_array(modifier.generate_actions(context))
	for module in context.boss_behavior_modules:
		if module != null and module.is_active(context, context.active_boss_phase):
			out.append_array(module.generate_actions(context, context.active_boss_phase))

static func _is_allowed_by_modifiers(context: EnemyAIContext, action: EnemyActionPlan) -> bool:
	for modifier in context.modifiers:
		if modifier != null and modifier.enabled and not modifier.can_generate_action(context, action.action_type):
			return false
	return true
