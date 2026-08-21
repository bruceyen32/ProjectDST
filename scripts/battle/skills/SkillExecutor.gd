extends RefCounted

## SkillExecutor — 技能執行中心
##
## 對外暴露統一的技能執行介面。內部依技能定義的 effects 陣列
## 決定走模組管線（SkillRuntimeBuilder）或傳統職業 Logic。
##
## 呼叫方只需使用 execute_modular / filter_targetable_cells_modular 等
## 以 "_modular" 結尾的方法，SkillExecutor 會自動處理路由與降級。

const WarriorSkillLogic = preload("res://scripts/battle/skills/WarriorSkillLogic.gd")
const MageSkillLogic = preload("res://scripts/battle/skills/MageSkillLogic.gd")
const RogueSkillLogic = preload("res://scripts/battle/skills/RogueSkillLogic.gd")
const ClericSkillLogic = preload("res://scripts/battle/skills/ClericSkillLogic.gd")
const SkillRuntimeBuilder = preload("res://scripts/battle/skills/modules/SkillRuntimeBuilder.gd")
const TerrainHeightModuleScript = preload("res://scripts/battle/skills/modules/TerrainHeightModule.gd")

# ── 模組管線入口（對外 API）──────────────────────────────────

static func execute_modular(manager, caster, skill, target_cell: Vector2i, affected_cells: Array = []) -> bool:
	return await SkillRuntimeBuilder.execute_modular(manager, caster, skill, target_cell, affected_cells)

static func filter_targetable_cells_modular(manager, caster, skill, cells: Array) -> Array:
	return SkillRuntimeBuilder.filter_targetable_cells_modular(manager, caster, skill, cells)

static func should_ignore_line_of_sight_modular(skill) -> bool:
	return SkillRuntimeBuilder.should_ignore_line_of_sight_modular(skill)

static func advance_round_modular(manager) -> void:
	SkillRuntimeBuilder.advance_round_modular(manager)

static func clear_all_state_modular(manager) -> void:
	SkillRuntimeBuilder.clear_all_state_modular(manager)

static func clear_unit_state_modular(manager, unit) -> void:
	SkillRuntimeBuilder.clear_unit_state_modular(manager, unit)

static func is_two_phase_skill_modular(skill) -> bool:
	return SkillRuntimeBuilder.is_two_phase_skill_modular(skill)

static func get_phase1_cells_modular(manager, caster, skill) -> Array:
	return SkillRuntimeBuilder.get_phase1_cells_modular(manager, caster, skill)

static func begin_phase2_modular(manager, caster, skill, phase1_cell: Vector2i) -> Array:
	return SkillRuntimeBuilder.begin_phase2_modular(manager, caster, skill, phase1_cell)

static func execute_two_phase_modular(manager, caster, skill, final_cell: Vector2i) -> void:
	await SkillRuntimeBuilder.execute_two_phase_modular(manager, caster, skill, final_cell)

## 共用被動事件入口；戰鬥系統不得以技能 ID 分派事件型被動。
static func trigger_damage_taken(manager, victim, attacker, actual_damage: int) -> void:
	SkillRuntimeBuilder.trigger_damage_taken_modular(manager, victim, attacker, actual_damage)

static func trigger_turn_start(manager, unit) -> void:
	SkillRuntimeBuilder.trigger_turn_start_modular(manager, unit)

static func trigger_turn_end(manager, unit) -> void:
	SkillRuntimeBuilder.trigger_turn_end_modular(manager, unit)

static func get_temporary_ap_max_bonus(manager, unit) -> int:
	return SkillRuntimeBuilder.get_temporary_ap_max_bonus_modular(manager, unit)

# ── 傳統職業 Logic（向後相容 / 降級備援）─────────────────────
##
## 執行順序：先嘗試模組管線；若無模組定義或非 COMPLETE 狀態則回退職業 Logic。

static func execute(manager, caster, skill, target_cell: Vector2i) -> bool:
	# 嘗試模組管線（COMPLETE + 有 effects 陣列）
	if skill is SkillData and skill.implementation_status == SkillData.ImplementationStatus.COMPLETE and not skill.effects.is_empty():
		return await SkillRuntimeBuilder.execute_modular(manager, caster, skill, target_cell)

	# 回退：依序嘗試各職業 Logic
	if await WarriorSkillLogic.execute(manager, caster, skill, target_cell):
		return true
	if await RogueSkillLogic.execute(manager, caster, skill, target_cell):
		return true
	if await MageSkillLogic.execute(manager, caster, skill, target_cell):
		return true
	if await ClericSkillLogic.execute(manager, caster, skill, target_cell):
		return true
	return false

static func process_post_hit(manager, caster, skill, target) -> void:
	await RogueSkillLogic.process_post_hit(manager, caster, skill, target)
	await MageSkillLogic.process_post_hit(manager, caster, skill, target)
	await ClericSkillLogic.process_post_hit(manager, caster, skill, target)
	WarriorSkillLogic.apply_on_hit_status(manager, caster, skill, target)

static func filter_targetable_cells(manager, caster, skill, cells: Array) -> Array:
	if skill is SkillData and skill.implementation_status == SkillData.ImplementationStatus.COMPLETE and not skill.effects.is_empty():
		return SkillRuntimeBuilder.filter_targetable_cells_modular(manager, caster, skill, cells)
	var filtered: Array = WarriorSkillLogic.filter_targetable_cells(manager, caster, skill, cells)
	filtered = RogueSkillLogic.filter_targetable_cells(manager, caster, skill, filtered)
	filtered = MageSkillLogic.filter_targetable_cells(manager, caster, skill, filtered)
	filtered = ClericSkillLogic.filter_targetable_cells(manager, caster, skill, filtered)
	return filtered

static func should_ignore_line_of_sight(skill) -> bool:
	return MageSkillLogic.should_ignore_line_of_sight(skill)

static func blocks_when_rooted(manager, caster, skill) -> bool:
	if skill is SkillData:
		return SkillRuntimeBuilder.blocks_when_rooted_modular(manager, caster, skill)
	return false

static func bypasses_generic_melee_height_filter(manager, caster, skill) -> bool:
	if skill is SkillData:
		return SkillRuntimeBuilder.bypasses_generic_melee_height_filter_modular(manager, caster, skill)
	return false

static func advance_round(manager) -> void:
	RogueSkillLogic.advance_round(manager)
	await MageSkillLogic.advance_round(manager)
	await ClericSkillLogic.advance_round(manager)
	await TerrainHeightModuleScript.new().advance_round(manager)

static func clear_all_state(manager) -> void:
	RogueSkillLogic.clear_all_state(manager)
	MageSkillLogic.clear_all_state(manager)
	ClericSkillLogic.clear_all_state(manager)
	TerrainHeightModuleScript.new().clear_all_state(manager)
	SkillRuntimeBuilder.clear_all_module_state(manager)

static func clear_unit_state(manager, unit) -> void:
	RogueSkillLogic.clear_unit_state(manager, unit)
	MageSkillLogic.clear_unit_state(manager, unit)
	ClericSkillLogic.clear_unit_state(manager, unit)
	SkillRuntimeBuilder.clear_unit_module_state(manager, unit)

static func is_two_phase_skill(skill) -> bool:
	if skill is SkillData and skill.implementation_status == SkillData.ImplementationStatus.COMPLETE and not skill.effects.is_empty():
		return SkillRuntimeBuilder.is_two_phase_skill_modular(skill)
	return MageSkillLogic.is_two_phase_skill(skill)

static func get_phase1_cells(manager, caster, skill) -> Array:
	if skill is SkillData and skill.implementation_status == SkillData.ImplementationStatus.COMPLETE and not skill.effects.is_empty():
		return SkillRuntimeBuilder.get_phase1_cells_modular(manager, caster, skill)
	return MageSkillLogic.get_phase1_cells(manager, caster, skill)

static func begin_phase2(manager, caster, skill, phase1_cell: Vector2i) -> Array:
	if skill is SkillData and skill.implementation_status == SkillData.ImplementationStatus.COMPLETE and not skill.effects.is_empty():
		return SkillRuntimeBuilder.begin_phase2_modular(manager, caster, skill, phase1_cell)
	return MageSkillLogic.begin_phase2(manager, caster, skill, phase1_cell)

static func execute_two_phase(manager, caster, skill, final_cell: Vector2i) -> void:
	if skill is SkillData and skill.implementation_status == SkillData.ImplementationStatus.COMPLETE and not skill.effects.is_empty():
		await SkillRuntimeBuilder.execute_two_phase_modular(manager, caster, skill, final_cell)
		return
	await MageSkillLogic.execute_two_phase(manager, caster, skill, final_cell)

static func trigger_jump_down(manager, caster, origin_cell: Vector2i, landing_cell: Vector2i) -> void:
	await SkillRuntimeBuilder.trigger_jump_down_modular(manager, caster, origin_cell, landing_cell)

static func execute_pre_damage(manager, caster, skill, target_cell: Vector2i, affected_cells: Array) -> void:
	await MageSkillLogic.execute_pre_damage(manager, caster, skill, target_cell, affected_cells)
	await ClericSkillLogic.execute_pre_damage(manager, caster, skill, target_cell, affected_cells)

static func should_skip_damage_target(manager, caster, skill, target) -> bool:
	return WarriorSkillLogic.should_skip_damage_target(manager, caster, skill, target)
