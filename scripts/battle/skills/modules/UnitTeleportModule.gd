## UnitTeleportModule.gd — 任意單位的兩段式傳送。
##
## 第一段選擇範圍內的存活單位，第二段選擇合法空格。傳送不是步行，
## 但落點仍會觸發允許的進場反應與地表效果。

class_name UnitTeleportModule
extends SkillEffectModule

@export var allow_allies: bool = true
@export var allow_enemies: bool = true
@export var max_height_difference: int = -1 ## -1 = 不限高度差
@export var allow_deep_water: bool = false
@export var allow_chasm: bool = false

func is_two_phase(_context: SkillExecutionContext) -> bool:
	return true

func get_phase1_cells(context: SkillExecutionContext) -> Array:
	if context.manager == null or not context.is_caster_valid() or context.caster.data == null:
		return []
	var grid = context.get_grid()
	var cells: Array = []
	var seen: Dictionary = {}
	for unit in context.manager.all_units:
		if not _is_valid_phase1_target(context, unit):
			continue
		if _distance(grid, context.caster.grid_pos, unit.grid_pos) > context.manager._get_effective_skill_range(context.skill):
			continue
		if seen.has(unit.grid_pos):
			continue
		seen[unit.grid_pos] = true
		cells.append(unit.grid_pos)
	return cells

func begin_phase2(context: SkillExecutionContext, phase1_cell: Vector2i) -> Array:
	if context.manager == null or not context.is_caster_valid():
		return []
	var grid = context.get_grid()
	var picked = grid.get_unit_on_cell(phase1_cell)
	if not _is_valid_phase1_target(context, picked):
		return []
	if _distance(grid, context.caster.grid_pos, phase1_cell) > context.manager._get_effective_skill_range(context.skill):
		return []
	context.manager._pending_two_phase_data = picked
	var cells: Array = grid.get_cells_in_range(context.caster.grid_pos, context.manager._get_effective_skill_range(context.skill)) if "map_radius" in grid else grid.get_cells_in_range_8(context.caster.grid_pos, context.manager._get_effective_skill_range(context.skill), 0)
	return cells.filter(func(cell): return _is_valid_destination(context, picked, cell))

func execute_two_phase(context: SkillExecutionContext, final_cell: Vector2i) -> void:
	if context.manager == null or not context.is_caster_valid():
		return
	var target = context.manager._pending_two_phase_data
	if not _is_valid_phase1_target(context, target) or not _is_valid_destination(context, target, final_cell):
		return
	var grid = context.get_grid()
	var origin: Vector2i = target.grid_pos
	grid.set_unit_on_cell(origin, null)
	grid.set_unit_on_cell(final_cell, target)
	await target.move_to_cell(final_cell, grid.cell_to_world(final_cell), grid.get_cell_height(final_cell))
	if not is_instance_valid(target) or not target.is_alive:
		return
	await context.manager._try_trigger_seismic_guard_on_enter(target)
	if not is_instance_valid(target) or not target.is_alive:
		return
	await context.manager._apply_surface_on_enter_effects(target, false)
	context.emit_skill_used([final_cell])
	await context.get_tree().create_timer(0.2).timeout

func _is_valid_phase1_target(context: SkillExecutionContext, unit) -> bool:
	if unit == null or not is_instance_valid(unit) or not unit.is_alive or unit.data == null or context.caster.data == null:
		return false
	var is_ally := int(unit.data.team) == int(context.caster.data.team)
	return (is_ally and allow_allies) or (not is_ally and allow_enemies)

func _is_valid_destination(context: SkillExecutionContext, target, cell: Vector2i) -> bool:
	var grid = context.get_grid()
	if not grid.is_valid_cell(cell) or grid.get_unit_on_cell(cell) != null or grid.is_obstacle_cell(cell):
		return false
	var terrain: String = grid.get_cell_terrain_variant(cell)
	if terrain == "chasm" and not allow_chasm:
		return false
	if terrain == "deep_water" and not allow_deep_water:
		return false
	if max_height_difference >= 0 and abs(grid.get_cell_height(cell) - grid.get_cell_height(target.grid_pos)) > max_height_difference:
		return false
	return true

func _distance(grid, origin: Vector2i, target: Vector2i) -> int:
	return grid.hex_distance(origin, target) if "map_radius" in grid else maxi(abs(origin.x - target.x), abs(origin.y - target.y))
