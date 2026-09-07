## TerrainAffectedCellsModule.gd — 對技能幾何覆蓋的所有地格套用暫時高度變化
class_name TerrainAffectedCellsModule
extends SkillEffectModule

const TerrainHeightModuleScript = preload("res://scripts/battle/skills/modules/TerrainHeightModule.gd")

@export var height_delta: int = 1
@export var duration_rounds: int = 2
@export var progressive_height: bool = false

func execute(context: SkillExecutionContext) -> bool:
	var grid = context.get_grid()
	if grid == null:
		return false
	var height_module = TerrainHeightModuleScript.new()
	var changed_cells: Array = []
	for index in range(context.affected_cells.size()):
		var cell_variant = context.affected_cells[index]
		var cell: Vector2i = cell_variant
		var delta := height_delta * (index + 1) if progressive_height else height_delta
		if await height_module.apply_height_change(context.manager, grid, cell, delta, duration_rounds, context.caster, context.skill):
			changed_cells.append(cell)
	if not changed_cells.is_empty():
		grid.draw_base_map()
		context.emit_skill_used(changed_cells)
	return false
