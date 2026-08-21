## SkillRuntimeBuilder.gd — 技能執行期構建器
##
## 負責從 SkillData 解析模組鏈，建立 SkillExecutionContext，
## 並依序驅動模組生命週期。
##
## 若技能尚未遷移至模組管線（effects 為空），自動降級回職業 Logic。

class_name SkillRuntimeBuilder
extends RefCounted

const SkillExecutor = preload("res://scripts/battle/skills/SkillExecutor.gd")
const TargetingSystem = preload("res://scripts/battle/TargetingSystem.gd")

# ── 模組管線入口 ─────────────────────────────────────────────

## 執行技能：先嘗試模組管線，若無模組則 fallback 到傳統職業 Logic。
static func execute_modular(manager, caster, skill: SkillData, target_cell: Vector2i, affected_cells: Array = []) -> bool:
	if skill == null:
		return false

	# 只有 COMPLETE 狀態的技能才可以走模組管線
	if skill.implementation_status != SkillData.ImplementationStatus.COMPLETE:
		push_warning("[SkillRuntimeBuilder] Skill '%s' is not COMPLETE (status=%d), falling back to class logic." % [
			String(skill.skill_name_key), skill.implementation_status
		])
		return await SkillExecutor.execute(manager, caster, skill, target_cell)

	return await _run_module_pipeline(manager, caster, skill, target_cell, affected_cells)


## 過濾可選目標格（模組管線版本）。
static func filter_targetable_cells_modular(manager, caster, skill: SkillData, cells: Array) -> Array:
	if skill == null or skill.effects.is_empty():
		return SkillExecutor.filter_targetable_cells(manager, caster, skill, cells)

	if skill.implementation_status != SkillData.ImplementationStatus.COMPLETE:
		return SkillExecutor.filter_targetable_cells(manager, caster, skill, cells)

	var context: SkillExecutionContext = _build_context(manager, caster, skill, Vector2i(-1, -1))
	var filtered: Array = cells
	for effect in skill.effects:
		if effect == null or not effect.enabled:
			continue
		filtered = effect.filter_targetable_cells(context, filtered)
	return filtered


## 判斷是否無視視線（模組管線版本）。
static func should_ignore_line_of_sight_modular(skill: SkillData) -> bool:
	if skill == null or skill.effects.is_empty():
		return SkillExecutor.should_ignore_line_of_sight(skill)

	if skill.implementation_status != SkillData.ImplementationStatus.COMPLETE:
		return SkillExecutor.should_ignore_line_of_sight(skill)

	var context: SkillExecutionContext = SkillExecutionContext.new()
	context.skill = skill
	for effect in skill.effects:
		if effect == null or not effect.enabled:
			continue
		if effect.should_ignore_line_of_sight(context):
			return true
	return false

static func blocks_when_rooted_modular(manager, caster, skill: SkillData) -> bool:
	if skill == null or skill.effects.is_empty() or skill.implementation_status != SkillData.ImplementationStatus.COMPLETE:
		return false
	var context := _build_context(manager, caster, skill, Vector2i(-1, -1))
	for effect in skill.effects:
		if effect != null and effect.enabled and effect.blocks_when_rooted(context):
			return true
	return false

static func bypasses_generic_melee_height_filter_modular(manager, caster, skill: SkillData) -> bool:
	if skill == null or skill.effects.is_empty() or skill.implementation_status != SkillData.ImplementationStatus.COMPLETE:
		return false
	var context := _build_context(manager, caster, skill, Vector2i(-1, -1))
	for effect in skill.effects:
		if effect != null and effect.enabled and effect.bypasses_generic_melee_height_filter(context):
			return true
	return false


## 回合更新（模組管線版本）。
static func advance_round_modular(manager) -> void:
	SkillExecutor.advance_round(manager)


## 清除所有模組狀態。
static func clear_all_state_modular(manager) -> void:
	SkillExecutor.clear_all_state(manager)


## 清除指定單位狀態。
static func clear_unit_state_modular(manager, unit) -> void:
	SkillExecutor.clear_unit_state(manager, unit)


## 由 SkillExecutor 的正式清理入口呼叫；刻意與上方相容委派分開，
## 避免 SkillExecutor <-> SkillRuntimeBuilder 互相遞迴。
static func clear_all_module_state(manager) -> void:
	if manager == null or not ("all_units" in manager):
		return
	var visited: Dictionary = {}
	for unit in manager.all_units:
		if unit == null or not is_instance_valid(unit) or unit.data == null:
			continue
		for skill in unit.data.get_effective_skills():
			if skill == null:
				continue
			for effect in skill.effects:
				if effect == null or not effect.enabled:
					continue
				var effect_id: int = effect.get_instance_id()
				if visited.has(effect_id):
					continue
				visited[effect_id] = true
				effect.clear_all_state(manager)


static func clear_unit_module_state(manager, unit) -> void:
	if unit == null or not is_instance_valid(unit) or unit.data == null:
		return
	for skill in unit.data.get_effective_skills():
		if skill == null:
			continue
		for effect in skill.effects:
			if effect != null and effect.enabled:
				effect.clear_unit_state(manager, unit)


## 兩階段技能相關委派。
static func is_two_phase_skill_modular(skill: SkillData) -> bool:
	if skill == null or skill.effects.is_empty():
		return SkillExecutor.is_two_phase_skill(skill)
	if skill.implementation_status != SkillData.ImplementationStatus.COMPLETE:
		return SkillExecutor.is_two_phase_skill(skill)
	var context: SkillExecutionContext = SkillExecutionContext.new()
	context.skill = skill
	for effect in skill.effects:
		if effect == null or not effect.enabled:
			continue
		if effect.is_two_phase(context):
			return true
	return false


static func get_phase1_cells_modular(manager, caster, skill: SkillData) -> Array:
	if skill == null or skill.effects.is_empty():
		return SkillExecutor.get_phase1_cells(manager, caster, skill)
	if skill.implementation_status != SkillData.ImplementationStatus.COMPLETE:
		return SkillExecutor.get_phase1_cells(manager, caster, skill)
	var context: SkillExecutionContext = _build_context(manager, caster, skill, Vector2i(-1, -1))
	for effect in skill.effects:
		if effect == null or not effect.enabled:
			continue
		var cells: Array = effect.get_phase1_cells(context)
		if not cells.is_empty():
			return cells
	return []


static func begin_phase2_modular(manager, caster, skill: SkillData, phase1_cell: Vector2i) -> Array:
	if skill == null or skill.effects.is_empty():
		return SkillExecutor.begin_phase2(manager, caster, skill, phase1_cell)
	if skill.implementation_status != SkillData.ImplementationStatus.COMPLETE:
		return SkillExecutor.begin_phase2(manager, caster, skill, phase1_cell)
	var context: SkillExecutionContext = _build_context(manager, caster, skill, Vector2i(-1, -1))
	for effect in skill.effects:
		if effect == null or not effect.enabled:
			continue
		var cells: Array = effect.begin_phase2(context, phase1_cell)
		if not cells.is_empty():
			return cells
	return []


static func execute_two_phase_modular(manager, caster, skill: SkillData, final_cell: Vector2i) -> void:
	if skill == null or skill.effects.is_empty():
		await SkillExecutor.execute_two_phase(manager, caster, skill, final_cell)
		return
	if skill.implementation_status != SkillData.ImplementationStatus.COMPLETE:
		await SkillExecutor.execute_two_phase(manager, caster, skill, final_cell)
		return
	var context: SkillExecutionContext = _build_context(manager, caster, skill, Vector2i(-1, -1))
	for effect in skill.effects:
		if effect == null or not effect.enabled:
			continue
		await effect.execute_two_phase(context, final_cell)

static func trigger_jump_down_modular(manager, caster, origin_cell: Vector2i, landing_cell: Vector2i) -> void:
	if caster == null or not is_instance_valid(caster) or caster.data == null:
		return
	for skill in caster.data.get_effective_skills():
		if skill == null or skill.effects.is_empty() or skill.implementation_status != SkillData.ImplementationStatus.COMPLETE:
			continue
		var context := _build_context(manager, caster, skill, landing_cell)
		for effect in skill.effects:
			if effect != null and effect.enabled:
				await effect.on_jump_down(context, origin_cell, landing_cell)

static func trigger_damage_taken_modular(manager, victim, attacker, actual_damage: int) -> void:
	if actual_damage <= 0 or victim == null or not is_instance_valid(victim) or victim.data == null:
		return
	for skill in victim.data.get_effective_skills():
		if skill == null or skill.effects.is_empty() or skill.implementation_status != SkillData.ImplementationStatus.COMPLETE:
			continue
		var context := _build_context(manager, victim, skill, victim.grid_pos)
		for effect in skill.effects:
			if effect != null and effect.enabled:
				effect.on_damage_taken(context, attacker, actual_damage)

static func trigger_turn_start_modular(manager, unit) -> void:
	_trigger_turn_event(manager, unit, true)

static func trigger_turn_end_modular(manager, unit) -> void:
	_trigger_turn_event(manager, unit, false)

static func get_temporary_ap_max_bonus_modular(manager, unit) -> int:
	if unit == null or not is_instance_valid(unit) or unit.data == null:
		return 0
	var total := 0
	for skill in unit.data.get_effective_skills():
		if skill == null or skill.effects.is_empty() or skill.implementation_status != SkillData.ImplementationStatus.COMPLETE:
			continue
		var context := _build_context(manager, unit, skill, unit.grid_pos)
		for effect in skill.effects:
			if effect != null and effect.enabled:
				total += effect.get_temporary_ap_max_bonus(context)
	return total

static func _trigger_turn_event(manager, unit, is_start: bool) -> void:
	if unit == null or not is_instance_valid(unit) or unit.data == null:
		return
	for skill in unit.data.get_effective_skills():
		if skill == null or skill.effects.is_empty() or skill.implementation_status != SkillData.ImplementationStatus.COMPLETE:
			continue
		var context := _build_context(manager, unit, skill, unit.grid_pos)
		for effect in skill.effects:
			if effect == null or not effect.enabled:
				continue
			if is_start:
				effect.on_turn_start(context)
			else:
				effect.on_turn_end(context)


# ── 內部輔助 ──────────────────────────────────────────────────

static func _build_context(manager, caster, skill: SkillData, target_cell: Vector2i) -> SkillExecutionContext:
	var context: SkillExecutionContext = SkillExecutionContext.new()
	var executor_context: Dictionary = {
		"manager": manager,
		"caster": caster,
		"skill": skill,
		"target_cell": target_cell,
		"affected_cells": [],
		"runtime_context": {},
	}
	context.build_from_base(executor_context)
	return context


static func _run_module_pipeline(manager, caster, skill: SkillData, target_cell: Vector2i, affected_cells: Array) -> bool:
	# ── 自動計算 affected_cells（若尚未提供）─────────────────
	if affected_cells.is_empty():
		affected_cells = TargetingSystem.get_skill_affected_cells(manager, caster, skill, target_cell)

	var context: SkillExecutionContext = SkillExecutionContext.new()
	var executor_context: Dictionary = {
		"manager": manager,
		"caster": caster,
		"skill": skill,
		"target_cell": target_cell,
		"affected_cells": affected_cells.duplicate(),
		"runtime_context": {},
	}
	context.build_from_base(executor_context)

	if skill.effects.is_empty():
		# 無模組定義但狀態為 COMPLETE → 仍走舊 Logic（過渡保護）
		return await SkillExecutor.execute(manager, caster, skill, target_cell)

	# ── Phase 1: execute_pre_damage ──────────────────────────
	for effect in skill.effects:
		if effect == null or not effect.enabled or not effect.can_execute(context):
			continue
		await effect.execute_pre_damage(context)

	# ── Phase 2: execute (主邏輯) ────────────────────────────
	for effect in skill.effects:
		if effect == null or not effect.enabled or not effect.can_execute(context):
			continue
		var terminated: bool = await effect.execute(context)
		if terminated:
			break

	await context.get_tree().create_timer(0.2).timeout
	return true
