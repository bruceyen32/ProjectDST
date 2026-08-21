class_name IceCoffinModule
extends SkillEffectModule

const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const GameText = preload("res://scripts/localization/GameText.gd")

@export var frozen_complete_actions: int = 2

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	if context.manager == null or context.caster.data == null:
		return []
	var grid = context.get_grid()
	return cells.filter(func(cell):
		var target = grid.get_unit_on_cell(cell)
		return grid.get_cell_surface_id(cell) == "ice" and target != null and is_instance_valid(target) and target.is_alive and target.data != null and target.data.team != context.caster.data.team
	)

func execute(context: SkillExecutionContext) -> bool:
	var target = context.get_target()
	if context.manager == null or target == null or not is_instance_valid(target) or not target.is_alive:
		return false
	if context.get_grid().get_cell_surface_id(target.grid_pos) != "ice":
		return false
	StatusSystem.apply_frozen(context.manager, target, context.caster, frozen_complete_actions)
	target.show_status_text(GameText.text("battle.status.frozen", "Frozen"), Color(0.58, 0.88, 1.0, 1.0))
	context.emit_skill_used([target.grid_pos])
	return false
