class_name FireSurfaceReactionModule
extends SkillEffectModule

const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")

@export var fire_duration_rounds: int = 3

func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null:
		return false
	var grid = context.get_grid()
	var original_surfaces: Dictionary = {}
	for cell in context.affected_cells:
		original_surfaces[cell] = grid.get_cell_surface_id(cell)
	SurfaceSystem.process_fire_skill_surfaces(context.manager, context.skill, context.affected_cells, context.caster)
	for cell in context.affected_cells:
		if not grid.is_valid_cell(cell) or grid.is_obstacle_cell(cell):
			continue
		var original_surface := String(original_surfaces.get(cell, "none"))
		# Reactions are atomic: a cell turned into water or steam this cast is not
		# immediately painted back into fire.
		if original_surface in ["oil", "water", "electrified_water", "ice"]:
			continue
		grid.set_cell_surface(cell, "fire", false, fire_duration_rounds)
	grid.draw_base_map()
	context.emit_skill_used(context.affected_cells)
	return false
