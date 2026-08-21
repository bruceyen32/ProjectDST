## RogueHunterMarkModule.gd — 獵手印記的單體前置。

class_name RogueHunterMarkModule
extends SkillEffectModule

const RogueState = preload("res://scripts/battle/skills/modules/RogueSkillState.gd")

func can_execute(context: SkillExecutionContext) -> bool:
	return enabled and context.is_caster_valid() and _is_enemy(context, context.get_target())

func execute(context: SkillExecutionContext) -> bool:
	var target = context.get_target()
	if not can_execute(context):
		return true
	RogueState.apply_hunter_mark(context.manager, context.caster, target)
	context.emit_skill_used([target.grid_pos])
	return true

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	return cells.filter(func(cell): return _is_enemy(context, context.get_grid().get_unit_on_cell(cell)))

func _is_enemy(context: SkillExecutionContext, target) -> bool:
	return target != null and is_instance_valid(target) and target.is_alive \
		and target.data != null and context.caster != null and context.caster.data != null \
		and int(target.data.team) != int(context.caster.data.team)
