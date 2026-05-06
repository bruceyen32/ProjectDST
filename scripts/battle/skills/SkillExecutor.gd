extends RefCounted

const WarriorSkillLogic = preload("res://scripts/battle/skills/WarriorSkillLogic.gd")
const MageSkillLogic = preload("res://scripts/battle/skills/MageSkillLogic.gd")
const RogueSkillLogic = preload("res://scripts/battle/skills/RogueSkillLogic.gd")
const ClericSkillLogic = preload("res://scripts/battle/skills/ClericSkillLogic.gd")

static func execute(manager, caster, skill, target_cell: Vector2i) -> bool:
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
	var filtered: Array = WarriorSkillLogic.filter_targetable_cells(manager, caster, skill, cells)
	filtered = RogueSkillLogic.filter_targetable_cells(manager, caster, skill, filtered)
	filtered = MageSkillLogic.filter_targetable_cells(manager, caster, skill, filtered)
	filtered = ClericSkillLogic.filter_targetable_cells(manager, caster, skill, filtered)
	return filtered

static func should_ignore_line_of_sight(skill) -> bool:
	return MageSkillLogic.should_ignore_line_of_sight(skill)

static func advance_round(manager) -> void:
	RogueSkillLogic.advance_round(manager)
	await MageSkillLogic.advance_round(manager)
	await ClericSkillLogic.advance_round(manager)

static func clear_all_state(manager) -> void:
	RogueSkillLogic.clear_all_state(manager)
	MageSkillLogic.clear_all_state(manager)
	ClericSkillLogic.clear_all_state(manager)

static func clear_unit_state(manager, unit) -> void:
	RogueSkillLogic.clear_unit_state(manager, unit)
	MageSkillLogic.clear_unit_state(manager, unit)
	ClericSkillLogic.clear_unit_state(manager, unit)

static func is_two_phase_skill(skill) -> bool:
	return MageSkillLogic.is_two_phase_skill(skill)

static func get_phase1_cells(manager, caster, skill) -> Array:
	return MageSkillLogic.get_phase1_cells(manager, caster, skill)

static func begin_phase2(manager, caster, skill, phase1_cell: Vector2i) -> Array:
	return MageSkillLogic.begin_phase2(manager, caster, skill, phase1_cell)

static func execute_two_phase(manager, caster, skill, final_cell: Vector2i) -> void:
	await MageSkillLogic.execute_two_phase(manager, caster, skill, final_cell)

static func execute_pre_damage(manager, caster, skill, target_cell: Vector2i, affected_cells: Array) -> void:
	await MageSkillLogic.execute_pre_damage(manager, caster, skill, target_cell, affected_cells)
	await ClericSkillLogic.execute_pre_damage(manager, caster, skill, target_cell, affected_cells)

static func should_skip_damage_target(manager, caster, skill, target) -> bool:
	return WarriorSkillLogic.should_skip_damage_target(manager, caster, skill, target)
