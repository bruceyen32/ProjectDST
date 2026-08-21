class_name FlameResonanceModule
extends SkillEffectModule

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")

@export var resonance_damage_multiplier: float = 0.5

func execute(context: SkillExecutionContext) -> bool:
	var target = context.get_target()
	if context.manager == null or target == null or not is_instance_valid(target) or not target.is_alive or target.data == null or context.caster.data == null:
		return false
	if target.data.team == context.caster.data.team:
		return false
	var grid = context.get_grid()
	var target_on_fire: bool = grid.get_cell_surface_id(target.grid_pos) == "fire"
	await _damage(context, target, 1.0)
	if target_on_fire:
		var connected_fire: Array = grid.find_connected_surfaces(context.target_cell, "fire")
		var hit_ids: Dictionary = {target.get_instance_id(): true}
		for cell in connected_fire:
			var other = grid.get_unit_on_cell(cell)
			if other == null or not is_instance_valid(other) or not other.is_alive or other.data == null:
				continue
			if other.data.team == context.caster.data.team or hit_ids.has(other.get_instance_id()):
				continue
			hit_ids[other.get_instance_id()] = true
			await _damage(context, other, resonance_damage_multiplier)
	context.emit_skill_used()
	return false

func _damage(context: SkillExecutionContext, target, multiplier: float) -> void:
	var amount := maxi(1, int(round(float(context.skill.base_damage) + float(context.caster.data.get_effective_attack()) * context.skill.damage_multiplier * multiplier)))
	await CombatResolver.apply_combat_damage(context.manager, context.caster, target, amount, false, Color(1.0, 0.42, 0.18, 1.0), context.skill)
