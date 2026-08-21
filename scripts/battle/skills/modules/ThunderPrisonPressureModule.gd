class_name ThunderPrisonPressureModule
extends SkillEffectModule

const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")

@export var normal_surface_ap_penalty: int = 1
@export var electrified_water_ap_penalty: int = 2
@export var overload_water_ap_penalty: int = 3
@export var water_electrify_cap: int = 12

func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null or not context.is_caster_valid() or context.caster.data == null:
		return false
	var grid = context.get_grid()
	var water_cells: Array = []
	var handled_units: Dictionary = {}
	# Snapshot first: water targets receive -1 before this cast converts the water.
	for cell in context.affected_cells:
		var target = grid.get_unit_on_cell(cell)
		if target == null or not is_instance_valid(target) or not target.is_alive or target.data == null or target.data.team == context.caster.data.team:
			continue
		var surface_id: String = grid.get_cell_surface_id(cell)
		var penalty: int = normal_surface_ap_penalty
		if surface_id == "electrified_water":
			penalty = overload_water_ap_penalty if grid.has_method("is_electrified_water_overloaded") and grid.is_electrified_water_overloaded(cell) else electrified_water_ap_penalty
		context.manager.apply_ap_max_penalty(target, penalty)
		handled_units[target.get_instance_id()] = true
		if surface_id == "water":
			water_cells.append(cell)
	# Ordinary-water components also affect every enemy standing in the same water before conversion.
	for water_cell in water_cells:
		for connected_cell in grid.find_connected_surfaces(water_cell, "water"):
			var target = grid.get_unit_on_cell(connected_cell)
			if target == null or not is_instance_valid(target) or not target.is_alive or target.data == null or target.data.team == context.caster.data.team or handled_units.has(target.get_instance_id()):
				continue
			context.manager.apply_ap_max_penalty(target, normal_surface_ap_penalty)
			handled_units[target.get_instance_id()] = true
	if not water_cells.is_empty():
		SurfaceSystem.electrify_connected_waters(context.manager, water_cells, water_electrify_cap, 2)
		grid.draw_base_map()
	context.emit_skill_used(context.affected_cells)
	return false
