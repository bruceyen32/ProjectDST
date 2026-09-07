## RescuePullModule.gd — 將友軍拉至施放者相鄰安全格。

class_name RescuePullModule
extends SkillEffectModule

const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")
const BattlePassiveSystem = preload("res://scripts/battle/BattlePassiveSystem.gd")

@export_range(0.0, 1.0, 0.05) var target_max_hp_ratio: float = 0.0
@export var prefer_blessed_water: bool = true
@export var block_origin_rounds: int = 0

func can_execute(context: SkillExecutionContext) -> bool:
	return enabled and context.is_caster_valid()

func blocks_when_rooted(_context: SkillExecutionContext) -> bool:
	return false

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	if context.manager == null or context.caster == null or context.caster.data == null:
		return []
	var grid = context.get_grid()
	if grid == null:
		return []
	return cells.filter(func(cell):
		var target = grid.get_unit_on_cell(cell)
		if not _is_valid_target(context.caster, target):
			return false
		if target_max_hp_ratio > 0.0 and _hp_ratio(target) > target_max_hp_ratio:
			return false
		return _find_destination(context, target) != Vector2i(-1, -1)
	)

func execute(context: SkillExecutionContext) -> bool:
	var target = context.get_target()
	if not _is_valid_target(context.caster, target):
		return false
	var destination := _find_destination(context, target)
	if destination == Vector2i(-1, -1):
		return false
	var grid = context.get_grid()
	var origin: Vector2i = target.grid_pos
	var origin_height := int(grid.get_cell_height(origin))
	if destination != origin:
		grid.set_unit_on_cell(origin, null)
		grid.set_unit_on_cell(destination, target)
		await target.move_to_cell(destination, grid.cell_to_world(destination), grid.get_cell_height(destination))
		if block_origin_rounds > 0:
			grid.set_temporary_block(origin, block_origin_rounds)
		await context.manager._apply_surface_on_enter_effects(target, false)
		BattlePassiveSystem.on_knockback_resolved(context.manager, target, context.caster, origin_height, int(grid.get_cell_height(destination)))
	context.emit_skill_used([origin, destination])
	return false

func _find_destination(context: SkillExecutionContext, target) -> Vector2i:
	var grid = context.get_grid()
	var legal: Array[Vector2i] = []
	for cell in grid.get_cells_in_range_8(context.caster.grid_pos, 1, 1):
		if cell == target.grid_pos:
			legal.append(cell)
			continue
		if not grid.is_valid_cell(cell) or grid.is_obstacle_cell(cell) or grid.is_temporary_blocked(cell):
			continue
		if grid.get_unit_on_cell(cell) != null:
			continue
		legal.append(cell)
	if legal.is_empty():
		return Vector2i(-1, -1)
	if prefer_blessed_water:
		for cell in legal:
			if SurfaceSystem.is_blessed_water_for_unit(context.manager, cell, target):
				return cell
	return legal[0]

func _is_valid_target(caster, target) -> bool:
	return caster != null and target != null and is_instance_valid(target) and target.is_alive \
		and caster.data != null and target.data != null \
		and int(target.data.team) == int(caster.data.team)

func _hp_ratio(target) -> float:
	if target == null or target.data == null:
		return 1.0
	var max_hp := maxi(1, int(target.data.get_effective_max_hp()))
	return float(target.current_hp) / float(max_hp)
