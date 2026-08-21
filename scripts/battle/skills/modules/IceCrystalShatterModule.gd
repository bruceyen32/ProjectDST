class_name IceCrystalShatterModule
extends SkillEffectModule

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")

@export var counted_ice_cap: int = 6

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	if context.manager == null:
		return []
	var grid = context.get_grid()
	return cells.filter(func(cell): return grid.get_cell_surface_id(cell) == "ice")

func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null or not context.is_caster_valid() or context.caster.data == null:
		return false
	var grid = context.get_grid()
	var connected_ice: Array = grid.find_connected_surfaces(context.target_cell, "ice")
	if connected_ice.is_empty():
		return false
	var counted_ice := mini(maxi(1, counted_ice_cap), connected_ice.size())
	var affected := context.affected_cells
	for cell in affected:
		var target = grid.get_unit_on_cell(cell)
		if target == null or not is_instance_valid(target) or not target.is_alive or target.data == null or target.data.team == context.caster.data.team:
			continue
		var damage := maxi(1, int(round(float(context.skill.base_damage) + float(context.caster.data.get_effective_attack()) * context.skill.damage_multiplier * counted_ice)))
		await CombatResolver.apply_combat_damage(context.manager, context.caster, target, damage, false, Color(0.58, 0.88, 1.0, 1.0), context.skill)
	for ice_cell in connected_ice:
		if grid.has_method("consume_ice_surface"):
			grid.consume_ice_surface(ice_cell)
		else:
			grid.clear_cell_surface(ice_cell)
	grid.draw_base_map()
	context.emit_skill_used(affected)
	return false
