class_name WaterNetworkMoveModule
extends SkillEffectModule

@export var max_steps: int = 4

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	if context.manager == null or not context.is_caster_valid(): return []
	var grid: Variant = context.get_grid()
	if grid == null or not _is_water(grid, context.caster.grid_pos): return []
	var reachable := _water_reachable(grid, context.caster.grid_pos)
	return cells.filter(func(cell): return reachable.has(cell) and grid.get_unit_on_cell(cell) == null)

func execute(context: SkillExecutionContext) -> bool:
	var grid: Variant = context.get_grid()
	if grid == null or not _water_reachable(grid, context.caster.grid_pos).has(context.target_cell): return false
	var origin: Vector2i = context.caster.grid_pos
	grid.set_unit_on_cell(origin, null)
	grid.set_unit_on_cell(context.target_cell, context.caster)
	await context.caster.move_to_cell(context.target_cell, grid.cell_to_world(context.target_cell), grid.get_cell_height(context.target_cell))
	await context.manager._apply_surface_on_enter_effects(context.caster, false)
	context.emit_skill_used([context.target_cell])
	return false

func _water_reachable(grid, origin: Vector2i) -> Dictionary:
	var out := {origin: 0}
	var queue: Array[Vector2i] = [origin]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		var steps: int = int(out[cell])
		if steps >= max_steps: continue
		for neighbor in grid.get_neighbors(cell):
			if not out.has(neighbor) and _is_water(grid, neighbor):
				out[neighbor] = steps + 1
				queue.append(neighbor)
	return out

func _is_water(grid, cell: Vector2i) -> bool:
	var id := String(grid.get_cell_surface_id(cell))
	return id == "water" or id == "electrified_water"