class_name EnemyActionScorer
extends RefCounted

const TargetingSystem = preload("res://scripts/battle/TargetingSystem.gd")

static func score_all(context: EnemyAIContext, actions: Array[EnemyActionPlan]) -> void:
	for action in actions:
		score(context, action)

static func score(context: EnemyAIContext, action: EnemyActionPlan) -> float:
	var parts: Dictionary = {}
	var metrics: Dictionary = {}
	match action.action_type:
		EnemyActionPlan.ActionType.BASIC_ATTACK:
			_score_basic_attack(context, action, parts, metrics)
		EnemyActionPlan.ActionType.SKILL:
			_score_skill(context, action, parts, metrics)
		EnemyActionPlan.ActionType.MOVE:
			_score_move(context, action, parts, metrics)
		EnemyActionPlan.ActionType.END_TURN:
			parts["end_turn"] = -0.25 if context.actor.current_ap > 0 else 0.0
	_apply_teamwork(context, action, parts, metrics)
	action.metrics = metrics
	var total := 0.0
	for value in parts.values():
		total += float(value)
	for modifier in context.modifiers:
		if modifier != null:
			total = modifier.adjust_score(context, action, total)
	for module in context.boss_behavior_modules:
		if module != null and module.is_active(context, context.active_boss_phase):
			total = module.adjust_score(context, context.active_boss_phase, action, total)
	action.score_breakdown = parts
	action.utility_score = total
	return total

static func _score_basic_attack(context: EnemyAIContext, action: EnemyActionPlan, parts: Dictionary, metrics: Dictionary) -> void:
	var target = action.target_unit
	if target == null or not is_instance_valid(target):
		parts["invalid"] = -10000.0
		return
	var expected := maxi(1, int(context.actor.data.get_effective_attack()) - int(target.data.get_effective_defense()))
	parts["damage"] = float(expected) * _weight(context, "damage", 1.0)
	if expected >= int(target.current_hp):
		parts["kill"] = 25.0 * _weight(context, "kill", 1.0)
	parts["ap_efficiency"] = float(expected) / float(maxi(1, action.estimated_ap_cost))
	metrics["target_mobility"] = float(target.data.move_range + target.data.speed * 0.25)
	metrics["ap_preservation"] = -float(action.estimated_ap_cost)
	_add_path_risk(context, action.move_path, parts)
	_add_target_hazard_metrics(context, target, null, metrics)

static func _score_skill(context: EnemyAIContext, action: EnemyActionPlan, parts: Dictionary, metrics: Dictionary) -> void:
	var skill = action.skill
	if skill == null:
		parts["invalid"] = -10000.0
		return
	var affected := TargetingSystem.get_skill_affected_cells(context.manager, context.actor, skill, action.target_cell)
	var enemies_hit := 0
	var allies_hit := 0
	var kill_count := 0
	var value := 0.0
	for cell in affected:
		var unit = context.get_grid().get_unit_on_cell(cell)
		if unit == null or not is_instance_valid(unit) or unit.data == null:
			continue
		var same_team := int(unit.data.team) == int(context.actor.data.team)
		if skill.damage_type == SkillData.DamageType.HEAL:
			if same_team:
				allies_hit += 1
				value += float(mini(int(skill.base_damage), int(unit.data.get_effective_max_hp()) - int(unit.current_hp)))
		else:
			if same_team:
				allies_hit += 1
				value -= 20.0
			else:
				enemies_hit += 1
				var expected := maxi(1, int(skill.base_damage + context.actor.data.get_effective_attack() * skill.damage_multiplier) - int(unit.data.get_effective_defense()))
				value += expected
				if expected >= int(unit.current_hp):
					kill_count += 1
	parts["skill_value"] = value * _weight(context, "damage", 1.0)
	parts["skill_preference"] = 5.0 * _weight(context, "skill", 1.0)
	parts["kills"] = float(kill_count) * 25.0 * _weight(context, "kill", 1.0)
	parts["friendly_fire"] = -float(allies_hit) * 18.0 if skill.damage_type != SkillData.DamageType.HEAL else 0.0
	parts["ap_efficiency"] = value / float(maxi(1, action.estimated_ap_cost))
	metrics["surface_combo"] = 1.0 if not String(skill.surface_effect).is_empty() or not String(skill.surface_effect_when_hit).is_empty() else 0.0
	metrics["ap_preservation"] = -float(action.estimated_ap_cost)
	if action.target_unit != null and is_instance_valid(action.target_unit):
		metrics["target_mobility"] = float(action.target_unit.data.move_range + action.target_unit.data.speed * 0.25)
		_add_target_hazard_metrics(context, action.target_unit, skill, metrics)
	if enemies_hit > 1:
		parts["area"] = float(enemies_hit - 1) * 8.0

static func _score_move(context: EnemyAIContext, action: EnemyActionPlan, parts: Dictionary, metrics: Dictionary) -> void:
	var players := context.get_player_units()
	if players.is_empty():
		parts["no_target"] = -100.0
		return
	var current_nearest: int = 999999
	var next_nearest: int = 999999
	for target in players:
		current_nearest = mini(current_nearest, context.grid_distance(context.actor.grid_pos, target.grid_pos))
		next_nearest = mini(next_nearest, context.grid_distance(action.target_cell, target.grid_pos))
	var desired: int = _desired_range(context)
	var ranged: bool = desired > 1
	var position_delta := get_positioning_delta(current_nearest, next_nearest, desired, ranged)
	parts["position"] = position_delta * 4.0 * _weight(context, "position", 1.0)
	if ranged and _is_in_safe_firing_band(current_nearest, desired):
		# 普攻後若仍在安全射程，剩餘 AP 不應驅使遠程單位無止盡後撤。
		# 高地、脫離危險地表等明確收益仍可覆蓋這個小幅慣性成本。
		parts["firing_position_stability"] = -0.5
	var current_height := int(context.get_grid().get_cell_height(context.actor.grid_pos))
	var next_height := int(context.get_grid().get_cell_height(action.target_cell))
	parts["height"] = float(next_height - current_height) * 2.0 * _weight(context, "position", 1.0)
	metrics["retreat_value"] = float(next_nearest - current_nearest) if ranged and current_nearest <= 1 else 0.0
	metrics["ap_preservation"] = -float(action.estimated_ap_cost)
	_add_surface_risk(context, action.target_cell, parts)

## 遠程單位在安全射程內維持陣地；只在被貼身或射程外時才因距離本身而走位。
static func get_positioning_delta(current_distance: int, next_distance: int, desired_range: int, ranged: bool) -> float:
	if ranged and _is_in_safe_firing_band(current_distance, desired_range):
		if next_distance < _minimum_safe_firing_distance():
			return -float(_minimum_safe_firing_distance() - next_distance)
		if next_distance > desired_range:
			return -float(next_distance - desired_range)
		return 0.0
	return float(absi(current_distance - desired_range) - absi(next_distance - desired_range))

static func _is_in_safe_firing_band(distance: int, desired_range: int) -> bool:
	return distance >= _minimum_safe_firing_distance() and distance <= desired_range

static func _minimum_safe_firing_distance() -> int:
	return 2

static func _apply_teamwork(context: EnemyAIContext, action: EnemyActionPlan, parts: Dictionary, metrics: Dictionary) -> void:
	if context.blackboard == null or context.difficulty_policy == null:
		return
	if context.difficulty_policy.coordination_mode >= AIDifficultyPolicy.CoordinationMode.FOCUS_AND_RESERVATION:
		if action.target_unit != null and is_instance_valid(action.target_unit) \
		and action.target_unit.get_instance_id() == context.blackboard.focus_target_id:
			parts["focus"] = 8.0 * _weight(context, "teamwork", 1.0)
	metrics["protection_value"] = _protection_value(context, action.target_cell)
	if context.difficulty_policy.coordination_mode >= AIDifficultyPolicy.CoordinationMode.COMBO_PLANNING \
	and context.blackboard.planned_surface_cells.has(action.target_cell):
		metrics["surface_combo"] = float(metrics.get("surface_combo", 0.0)) + 1.0

static func _add_surface_risk(context: EnemyAIContext, cell: Vector2i, parts: Dictionary) -> void:
	var surface = context.get_grid().get_cell_surface_data(cell)
	if surface == null:
		return
	var risk := float(surface.step_damage)
	if context.difficulty_policy != null and context.difficulty_policy.use_expected_surface_risk:
		risk += float(surface.slip_chance) * 8.0
		risk += float(surface.paralysis_chance) * 12.0
	parts["surface_risk"] = -risk * _weight(context, "survival", 1.0)

static func _add_path_risk(context: EnemyAIContext, path: Array[Vector2i], parts: Dictionary) -> void:
	var risk := 0.0
	for cell in path:
		var surface = context.get_grid().get_cell_surface_data(cell)
		if surface == null:
			continue
		risk += float(surface.step_damage)
		if context.difficulty_policy != null and context.difficulty_policy.use_expected_surface_risk:
			risk += float(surface.slip_chance) * 8.0
			risk += float(surface.paralysis_chance) * 12.0
	if risk > 0.0:
		parts["path_risk"] = -risk * _weight(context, "survival", 1.0)

static func _add_target_hazard_metrics(context: EnemyAIContext, target, skill, metrics: Dictionary) -> void:
	var hazard := 0.0
	if skill != null and int(skill.knockback_force) != 0:
		var direction := Vector2i(
			sign(target.grid_pos.x - context.actor.grid_pos.x),
			sign(target.grid_pos.y - context.actor.grid_pos.y)
		)
		var desired_cell: Vector2i = target.grid_pos + direction * signi(int(skill.knockback_force))
		if context.get_grid().is_valid_cell(desired_cell):
			var terrain := String(context.get_grid().get_cell_terrain_variant(desired_cell))
			if terrain in ["chasm", "deep_water"]:
				hazard = 2.0
			elif context.get_grid().is_obstacle_cell(desired_cell):
				hazard = 1.0
			else:
				var fall_height := int(context.get_grid().get_cell_height(target.grid_pos)) - int(context.get_grid().get_cell_height(desired_cell))
				if fall_height >= 2:
					hazard = 1.5
	metrics["hazard_push"] = hazard

static func _protection_value(context: EnemyAIContext, cell: Vector2i) -> float:
	if context.blackboard == null or context.blackboard.protected_unit_ids.is_empty():
		return 0.0
	var best := 0.0
	for unit_id in context.blackboard.protected_unit_ids.keys():
		var protected = context.get_unit_by_instance_id(int(unit_id))
		if protected != null:
			best = maxf(best, 4.0 - float(context.grid_distance(cell, protected.grid_pos)))
	return best

static func _weight(context: EnemyAIContext, key: String, fallback: float) -> float:
	var value := fallback
	if context.profile != null:
		value = float(context.profile.utility_weights.get(key, fallback))
	value += float(context.active_behavior_overrides.get(key, 0.0))
	return value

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
