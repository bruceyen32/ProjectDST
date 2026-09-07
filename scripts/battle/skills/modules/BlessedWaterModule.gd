## BlessedWaterModule.gd — 建立帶隊伍歸屬與入格治療的限時水域。

class_name BlessedWaterModule
extends SkillEffectModule

const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")
const BattlePassiveSystem = preload("res://scripts/battle/BattlePassiveSystem.gd")

@export var duration_rounds: int = 2
@export var base_entry_heal: int = 4
@export var entry_heal_multiplier: float = 0.15

func can_execute(context: SkillExecutionContext) -> bool:
	return enabled and context.is_caster_valid() and duration_rounds > 0

func execute(context: SkillExecutionContext) -> bool:
	var grid = context.get_grid()
	if grid == null or context.caster.data == null:
		return false
	var owner_team := int(context.caster.data.team)
	var effective_duration := duration_rounds + (1 if BattlePassiveSystem.skill_has_mutation(context.skill, "rain_efficient_rite") else 0)
	var heal_amount := maxi(1, int(float(base_entry_heal) + float(context.caster.data.get_effective_attack()) * entry_heal_multiplier))
	var painted_cells: Array = []
	for cell_variant in context.affected_cells:
		var cell: Vector2i = cell_variant
		if not grid.is_valid_cell(cell) or grid.is_obstacle_cell(cell):
			continue
		SurfaceSystem.clear_blessed_water_cell(context.manager, cell)
		grid.set_cell_surface(cell, "water", false, effective_duration)
		SurfaceSystem.register_blessed_water(context.manager, cell, owner_team, heal_amount)
		painted_cells.append(cell)
	grid.draw_base_map()
	context.emit_skill_used(painted_cells)
	return false
