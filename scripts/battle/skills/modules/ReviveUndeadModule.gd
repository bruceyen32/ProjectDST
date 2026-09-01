class_name ReviveUndeadModule
extends SkillEffectModule

@export var health_fraction: float = 0.5

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	if context.manager == null or not context.is_caster_valid():
		return []
	var revivable: Array[Vector2i] = context.manager.get_revivable_undead_cells(int(context.caster.data.team))
	return cells.filter(func(cell): return revivable.has(cell))

func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null or not context.is_caster_valid():
		return false
	if not context.manager.revive_undead_at(context.caster, context.target_cell, health_fraction):
		return false
	context.emit_skill_used([context.target_cell])
	return false
