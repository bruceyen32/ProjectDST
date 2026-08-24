## FluidRingExpansionModule.gd — 將一整片相連流體地表向外擴張一圈
class_name FluidRingExpansionModule
extends SkillEffectModule

const FLUID_SURFACES := ["water", "oil", "electrified_water"]

func execute(context: SkillExecutionContext) -> bool:
	var grid = context.get_grid()
	if grid == null:
		return false
	var source_surface := String(grid.get_cell_surface_id(context.target_cell))
	if source_surface == "ice":
		grid.consume_ice_surface(context.target_cell)
		grid.draw_base_map()
		context.emit_skill_used([context.target_cell])
		return false
	if not FLUID_SURFACES.has(source_surface):
		return false
	var connected: Array = grid.find_connected_surfaces(context.target_cell, source_surface)
	var snapshot: Dictionary = {}
	for cell in connected:
		snapshot[cell] = true
	var expansion_cells: Array = []
	for cell in connected:
		for neighbor in grid.get_neighbors(cell):
			if snapshot.has(neighbor) or expansion_cells.has(neighbor):
				continue
			if not _can_expand_to(grid, neighbor):
				continue
			expansion_cells.append(neighbor)
	for cell in expansion_cells:
		var duration := _source_duration(grid, context.target_cell)
		if context.manager._count_team_passive("passive_surface_tide") > 0 and duration > 0:
			duration = mini(3, duration + 1)
		grid.set_cell_surface(cell, source_surface, false, duration, _source_restore_surface(grid, context.target_cell))
	if not expansion_cells.is_empty():
		grid.draw_base_map()
		context.emit_skill_used(expansion_cells)
	return false

func _can_expand_to(grid, cell: Vector2i) -> bool:
	if not grid.is_valid_cell(cell) or grid.is_obstacle_cell(cell):
		return false
	if grid.get_cell_terrain_variant(cell) == "chasm":
		return false
	return grid.get_cell_surface_id(cell) == "none"

func _source_duration(grid, cell: Vector2i) -> int:
	return int(grid.surface_duration_rounds.get(cell, -1))

func _source_restore_surface(grid, cell: Vector2i) -> String:
	return String(grid.surface_expiry_restore_by_cell.get(cell, ""))
