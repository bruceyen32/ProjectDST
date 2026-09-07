class_name EnemyAIController
extends Node

const BattleActionServiceScript = preload("res://scripts/battle/ai/BattleActionService.gd")
const StealthSystem = preload("res://scripts/battle/StealthSystem.gd")

var owner_unit = null
var profile: EnemyAIProfile = null
var modifiers: Array[EnemyBehaviorModifier] = []
var behavior_tag_override: String = ""
var _boss_phase_controller := BossPhaseController.new()

func configure_for_unit(data) -> void:
	if not behavior_tag_override.is_empty():
		profile = EnemyAIProfileCatalog.load_for_behavior_tag(behavior_tag_override)
		modifiers = EnemyAIProfileCatalog.get_modifiers_for_behavior_tag(behavior_tag_override, profile)
		_append_unit_modifiers_for_legacy_override(data)
	else:
		profile = EnemyAIProfileCatalog.load_for_unit(data)
		modifiers = EnemyAIProfileCatalog.get_modifiers(data, profile)

func configure_behavior_tag(behavior_tag: String) -> void:
	behavior_tag_override = behavior_tag.strip_edges().to_lower()

func run_turn(manager) -> void:
	if owner_unit == null or not is_instance_valid(owner_unit):
		manager.advance_turn()
		return
	if profile == null:
		configure_for_unit(owner_unit.data)
	var shared := _get_or_create_shared_state(manager)
	shared.blackboard.begin_round(int(manager.round_number))
	shared.blackboard.release_reservations_for(owner_unit.get_instance_id())
	_prepare_team_plan(manager, shared)
	manager._enter_state(manager.BattleState.ANIMATING)
	if manager.battle_camera and manager.battle_camera.has_method("start_follow_unit"):
		manager.battle_camera.start_follow_unit(owner_unit, true)
	await manager.get_tree().create_timer(0.25).timeout

	var decisions := 0
	var max_decisions := maxi(1, shared.difficulty_policy.max_actions_per_turn)
	while decisions < max_decisions and is_instance_valid(owner_unit) and owner_unit.is_alive and owner_unit.current_ap > 0:
		var context := EnemyAIContext.new().setup(manager, owner_unit, shared.difficulty_policy, shared.blackboard)
		context.profile = profile
		context.modifiers = modifiers
		_apply_boss_phase(manager, context)
		var actions := EnemyActionGenerator.generate(context)
		EnemyActionScorer.score_all(context, actions)
		var choice := EnemyActionPlanner.choose_best(context, actions)
		if choice == null or choice.action_type == EnemyActionPlan.ActionType.END_TURN:
			_log_decision(shared, owner_unit, actions, choice)
			break
		_publish_intent(shared, choice)
		_log_decision(shared, owner_unit, actions, choice)
		var result := await BattleActionServiceScript.execute(manager, choice)
		if not bool(result.get("success", false)):
			if shared.difficulty_policy.debug_decisions:
				print("[EnemyAI] execution failed: %s" % String(result.get("reason", "unknown")))
			break
		decisions += 1
		if not is_instance_valid(owner_unit) or not owner_unit.is_alive:
			if manager.state != manager.BattleState.BATTLE_END:
				manager._begin_next_turn()
			return

	await manager.get_tree().create_timer(0.15).timeout
	if manager.battle_camera and manager.battle_camera.has_method("stop_follow"):
		manager.battle_camera.stop_follow()
	if manager.state != manager.BattleState.BATTLE_END:
		manager.advance_turn()

func _get_or_create_shared_state(manager) -> EnemyAISharedState:
	var existing = manager.get_node_or_null("EnemyAISharedState")
	if existing is EnemyAISharedState:
		var requested_id := String(manager.ai_difficulty_id) if "ai_difficulty_id" in manager else "normal"
		var requested_debug := bool(manager.ai_debug_decisions) if "ai_debug_decisions" in manager else false
		if existing.difficulty_policy.policy_id != EnemyAIDifficultyCatalog.create_policy(requested_id).policy_id:
			existing.configure(requested_id, requested_debug)
		else:
			existing.difficulty_policy.debug_decisions = requested_debug
		return existing
	var shared := EnemyAISharedState.new()
	shared.name = "EnemyAISharedState"
	manager.add_child(shared)
	shared.configure(
		String(manager.ai_difficulty_id) if "ai_difficulty_id" in manager else "normal",
		bool(manager.ai_debug_decisions) if "ai_debug_decisions" in manager else false
	)
	return shared

func _prepare_team_plan(context_manager, shared: EnemyAISharedState) -> void:
	if shared.difficulty_policy.coordination_mode < AIDifficultyPolicy.CoordinationMode.FOCUS_AND_RESERVATION:
		return
	if shared.blackboard.focus_target_id <= 0:
		_select_focus_target(context_manager, shared)
	elif not _is_living_visible_player_id(context_manager, shared.blackboard.focus_target_id):
		shared.blackboard.focus_target_id = 0
		_select_focus_target(context_manager, shared)
	for unit in context_manager.all_units:
		if unit != null and is_instance_valid(unit) and unit.is_alive and unit.data != null \
		and int(unit.data.team) == 1 and EnemyAIProfileCatalog.load_for_unit(unit.data).is_protection_target:
			shared.blackboard.protected_unit_ids[unit.get_instance_id()] = true

func _append_unit_modifiers_for_legacy_override(data) -> void:
	if data == null:
		return
	if "ai_config" in data and data.ai_config is EnemyAIUnitConfig \
	and (data.ai_config as EnemyAIUnitConfig).profile != null:
		for modifier in (data.ai_config as EnemyAIUnitConfig).modifiers:
			_upsert_modifier(modifier)
		return
	if "ai_modifier_ids" in data:
		for raw_id in data.ai_modifier_ids:
			_upsert_modifier(EnemyBehaviorModifierCatalog.create_modifier(String(raw_id)))

func _upsert_modifier(modifier: EnemyBehaviorModifier) -> void:
	if modifier == null:
		return
	var id := modifier.modifier_id.strip_edges().to_lower()
	if not id.is_empty():
		for index in range(modifiers.size()):
			var existing := modifiers[index]
			if existing != null and existing.modifier_id.strip_edges().to_lower() == id:
				modifiers[index] = modifier.duplicate(true) as EnemyBehaviorModifier
				return
	modifiers.append(modifier.duplicate(true) as EnemyBehaviorModifier)

func _select_focus_target(context_manager, shared: EnemyAISharedState) -> void:
	var players: Array = context_manager.all_units.filter(func(unit):
		return unit != null and is_instance_valid(unit) and unit.is_alive and unit.data != null \
			and int(unit.data.team) == 0 and not StealthSystem.is_stealthed(context_manager, unit)
	)
	players.sort_custom(func(a, b):
		var a_ratio := float(a.current_hp) / float(maxi(1, a.data.get_effective_max_hp()))
		var b_ratio := float(b.current_hp) / float(maxi(1, b.data.get_effective_max_hp()))
		return a_ratio < b_ratio
	)
	if not players.is_empty():
		shared.blackboard.focus_target_id = players[0].get_instance_id()

func _is_living_visible_player_id(manager, unit_id: int) -> bool:
	for unit in manager.all_units:
		if unit != null and is_instance_valid(unit) and unit.is_alive and unit.data != null \
				and int(unit.data.team) == 0 and unit.get_instance_id() == unit_id \
				and not StealthSystem.is_stealthed(manager, unit):
			return true
	return false
func _is_living_unit_id(manager, unit_id: int) -> bool:
	for unit in manager.all_units:
		if unit != null and is_instance_valid(unit) and unit.is_alive and unit.get_instance_id() == unit_id:
			return true
	return false

func _apply_boss_phase(manager, context: EnemyAIContext) -> void:
	if profile is BossAIProfile:
		var boss_profile := profile as BossAIProfile
		var phase := _boss_phase_controller.update_phase(manager, owner_unit, boss_profile)
		if phase != null:
			context.active_behavior_overrides = phase.behavior_overrides.duplicate(true)
			context.active_boss_phase = phase
			context.boss_behavior_modules = boss_profile.behavior_modules
			if _boss_phase_controller.phase_changed:
				for module in boss_profile.behavior_modules:
					if module != null and module.is_active(context, phase):
						module.on_phase_enter(manager, owner_unit, phase)

func _publish_intent(shared: EnemyAISharedState, action: EnemyActionPlan) -> void:
	if action.action_type in [EnemyActionPlan.ActionType.MOVE, EnemyActionPlan.ActionType.BASIC_ATTACK]:
		var destination: Vector2i = owner_unit.grid_pos
		if action.action_type == EnemyActionPlan.ActionType.MOVE:
			destination = action.target_cell
		if not action.move_path.is_empty():
			destination = action.move_path.back()
		shared.blackboard.reserve_cell(destination, owner_unit.get_instance_id())
	if action.action_type == EnemyActionPlan.ActionType.SKILL and action.skill != null \
	and not String(action.skill.surface_effect).is_empty():
		shared.blackboard.planned_surface_cells[action.target_cell] = String(action.skill.surface_effect)

func _log_decision(shared: EnemyAISharedState, unit, actions: Array[EnemyActionPlan], choice: EnemyActionPlan) -> void:
	if not shared.difficulty_policy.debug_decisions:
		return
	print("[EnemyAI] %s profile=%s policy=%s candidates=%d" % [unit.name, profile.profile_id, shared.difficulty_policy.policy_id, actions.size()])
	for action in actions:
		print("  %s %s" % ["*" if action == choice else "-", action.describe()])
