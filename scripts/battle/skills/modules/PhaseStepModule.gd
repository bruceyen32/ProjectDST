class_name PhaseStepModule
extends SkillEffectModule

@export var max_range: int = 3
@export var max_obstacles_crossed: int = 1

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	if context.manager == null or not context.is_caster_valid(): return []
	var grid = context.get_grid()
	return cells.filter(func(cell):
		return grid.is_valid_cell(cell) and grid.get_unit_on_cell(cell) == null and not grid.is_obstacle_cell(cell) and _distance(grid, context.caster.grid_pos, cell) <= max_range and _crosses_at_most_one_blocker(grid, context.caster.grid_pos, cell)
	)

func execute(context: SkillExecutionContext) -> bool:
	var grid = context.get_grid()
	if grid == null or context.target_cell == context.caster.grid_pos: return false
	if not _crosses_at_most_one_blocker(grid, context.caster.grid_pos, context.target_cell): return false
	var origin: Vector2i = context.caster.grid_pos
	grid.set_unit_on_cell(origin, null)
	grid.set_unit_on_cell(context.target_cell, context.caster)
	await context.caster.move_to_cell(context.target_cell, grid.cell_to_world(context.target_cell), grid.get_cell_height(context.target_cell))
	await context.manager._apply_surface_on_enter_effects(context.caster, false)
	context.emit_skill_used([context.target_cell])
	return false

func _crosses_at_most_one_blocker(grid, origin: Vector2i, target: Vector2i) -> bool:
	var line: Array = grid.get_line_cells(origin, target)
	var blockers := 0
	for cell in line:
		if cell != origin and cell != target and grid.is_obstacle_cell(cell): blockers += 1
	return blockers <= max_obstacles_crossed

func _distance(grid, origin: Vector2i, target: Vector2i) -> int:
	return grid.hex_distance(origin, target) if "map_radius" in grid else maxi(abs(origin.x-target.x), abs(origin.y-target.y))