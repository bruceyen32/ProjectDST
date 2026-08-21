class_name LightningGridLockModule
extends SkillEffectModule

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")

@export var overload_duration_rounds: int = 1

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	if context.manager == null:
		return []
	var grid = context.get_grid()
	return cells.filter(func(cell): return grid.get_cell_surface_id(cell) == "electrified_water")

func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null or not context.is_caster_valid() or context.caster.data == null:
		return false
	var grid = context.get_grid()
	var connected_water: Array = grid.find_connected_surfaces(context.target_cell, "electrified_water")
	if connected_water.is_empty():
		return false
	for cell in connected_water:
		var target = grid.get_unit_on_cell(cell)
		if target == null or not is_instance_valid(target) or not target.is_alive or target.data == null or target.data.team == context.caster.data.team:
			continue
		var damage := maxi(1, int(round(float(context.skill.base_damage) + float(context.caster.data.get_effective_attack()) * context.skill.damage_multiplier)))
		await CombatResolver.apply_combat_damage(context.manager, context.caster, target, damage, false, Color(0.5, 0.78, 1.0, 1.0), context.skill)
	SurfaceSystem.overload_connected_electrified_waters(context.manager, [context.target_cell], overload_duration_rounds)
	context.emit_skill_used(connected_water)
	return false
