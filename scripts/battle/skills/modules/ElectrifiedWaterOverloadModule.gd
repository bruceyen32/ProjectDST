class_name ElectrifiedWaterOverloadModule
extends SkillEffectModule

const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")
@export var duration_rounds: int = 1

func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null: return false
	var grid = context.get_grid()
	if grid == null: return false
	var touched := false
	for cell in context.affected_cells:
		if grid.get_cell_surface_id(cell) == "electrified_water":
			touched = SurfaceSystem.overload_connected_electrified_waters(context.manager, [cell], duration_rounds) or touched
	if touched:
		context.emit_skill_used(context.affected_cells)
	return false