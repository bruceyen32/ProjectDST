class_name FrostSurfaceModule
extends SkillEffectModule

const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")

@export var ice_duration_rounds: int = 2
@export var max_additional_frozen_water_cells: int = 4

func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null:
		return false
	var grid = context.get_grid()
	var water_cells: Array = []
	for cell in context.affected_cells:
		if grid.get_cell_surface_id(cell) == "water":
			water_cells.append(cell)
	if not water_cells.is_empty():
		SurfaceSystem.freeze_connected_waters(context.manager, water_cells, max_additional_frozen_water_cells, ice_duration_rounds)
	for cell in context.affected_cells:
		if not grid.is_valid_cell(cell) or grid.is_obstacle_cell(cell) or water_cells.has(cell):
			continue
		if grid.get_cell_surface_id(cell) == "fire":
			grid.set_cell_surface(cell, "water", false)
		else:
			grid.set_cell_surface(cell, "ice", false, ice_duration_rounds)
	grid.draw_base_map()
	context.emit_skill_used(context.affected_cells)
	return false
