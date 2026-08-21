class_name ElectrifyWaterModule
extends SkillEffectModule

const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")

@export var max_cells_per_block: int = 12
@export var duration_rounds: int = 2

func execute_pre_damage(context: SkillExecutionContext) -> void:
	if context.manager == null:
		return
	if SurfaceSystem.electrify_connected_waters(context.manager, context.affected_cells, max_cells_per_block, duration_rounds):
		context.get_grid().draw_base_map()
