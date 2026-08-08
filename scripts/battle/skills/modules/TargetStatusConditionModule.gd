## TargetStatusConditionModule.gd — 依目標狀態篩選施放對象。

class_name TargetStatusConditionModule
extends SkillEffectModule

const StatusEffectModule = preload("res://scripts/battle/skills/modules/StatusEffectModule.gd")
const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")

@export var required_status_id: String = ""
@export var require_enemy: bool = true

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	if not enabled or required_status_id.is_empty() or context.manager == null or context.caster == null or context.caster.data == null:
		return cells
	var grid = context.get_grid()
	if grid == null:
		return []
	return cells.filter(func(cell):
		var target = grid.get_unit_on_cell(cell)
		if target == null or not is_instance_valid(target) or not target.is_alive or target.data == null:
			return false
		if require_enemy and target.data.team == context.caster.data.team:
			return false
		if not require_enemy and target.data.team != context.caster.data.team:
			return false
		return StatusSystem.get_status_rounds(StatusEffectModule._get_status_map(context.manager, required_status_id), target) > 0
	)
