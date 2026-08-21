class_name MoltenCoreBombardmentModule
extends SkillEffectModule

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")

@export var fire_surface_bonus_multiplier: float = 0.5
@export var kill_fire_radius: int = 2
@export var fire_duration_rounds: int = 3

func execute(context: SkillExecutionContext) -> bool:
	var target = context.get_target()
	if context.manager == null or target == null or not is_instance_valid(target) or not target.is_alive or target.data == null or context.caster.data == null:
		return false
	if target.data.team == context.caster.data.team:
		return false
	var grid = context.get_grid()
	var target_cell: Vector2i = target.grid_pos
	var multiplier: float = context.skill.damage_multiplier
	if grid.get_cell_surface_id(target_cell) == "fire":
		multiplier += fire_surface_bonus_multiplier
	var damage := maxi(1, int(round(float(context.skill.base_damage) + float(context.caster.data.get_effective_attack()) * multiplier)))
	await CombatResolver.apply_combat_damage(context.manager, context.caster, target, damage, false, Color(1.0, 0.32, 0.12, 1.0), context.skill)
	if not is_instance_valid(target) or not target.is_alive:
		var cells: Array = grid.get_cells_in_range(target_cell, kill_fire_radius) if "map_radius" in grid else grid.get_cells_in_range_8(target_cell, kill_fire_radius, 0)
		var temporary_skill := context.skill.duplicate()
		temporary_skill.damage_type = SkillData.DamageType.FIRE
		SurfaceSystem.process_fire_skill_surfaces(context.manager, temporary_skill, cells, context.caster)
		for cell in cells:
			var surface_id: String = grid.get_cell_surface_id(cell)
			if surface_id in ["water", "electrified_water", "ice"]:
				continue
			grid.set_cell_surface(cell, "fire", false, fire_duration_rounds)
		grid.draw_base_map()
	context.emit_skill_used([target_cell])
	return false
