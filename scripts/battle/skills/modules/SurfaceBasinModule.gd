## SurfaceBasinModule.gd — 將一整片異常地表下沉，形成短暫難以離開的盆地
class_name SurfaceBasinModule
extends SkillEffectModule

const TerrainHeightModuleScript = preload("res://scripts/battle/skills/modules/TerrainHeightModule.gd")

const ANOMALOUS_SURFACES := ["fire", "electrified_water", "mud", "ice", "steam"]

@export var basin_height: int = -1
@export var duration_rounds: int = 2

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	var grid = context.get_grid()
	if grid == null:
		return []
	return cells.filter(func(cell): return ANOMALOUS_SURFACES.has(String(grid.get_cell_surface_id(cell))))

func execute(context: SkillExecutionContext) -> bool:
	var grid = context.get_grid()
	if grid == null:
		return false
	var surface_id := String(grid.get_cell_surface_id(context.target_cell))
	if not ANOMALOUS_SURFACES.has(surface_id):
		return false
	var height_module = TerrainHeightModuleScript.new()
	var changed_cells: Array = []
	for cell_variant in grid.find_connected_surfaces(context.target_cell, surface_id):
		var cell: Vector2i = cell_variant
		# The basin is an absolute -1 depression, so flat (height 0) maps
		# visibly form a pit and already-lowered terrain is never dug deeper.
		var delta_to_basin: int = basin_height - grid.get_cell_height(cell)
		if await height_module.apply_height_change(context.manager, grid, cell, delta_to_basin, duration_rounds, context.caster, context.skill):
			changed_cells.append(cell)
	if not changed_cells.is_empty():
		grid.draw_base_map()
		context.emit_skill_used(changed_cells)
	return false
