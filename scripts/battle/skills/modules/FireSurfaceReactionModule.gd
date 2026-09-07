class_name FireSurfaceReactionModule
extends SkillEffectModule

const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")
const BattlePassiveSystem = preload("res://scripts/battle/BattlePassiveSystem.gd")
const GameText = preload("res://scripts/localization/GameText.gd")

@export var fire_duration_rounds: int = 3

func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null:
		return false
	var grid = context.get_grid()
	var effective_duration := fire_duration_rounds
	if BattlePassiveSystem.has_class_passive(context.manager, context.caster, "p0_mage_firestay"):
		var firestay_key := "p0_mage_firestay_round_%s" % context.caster.get_instance_id()
		if int(context.manager._skill_runtime_context.get(firestay_key, -1)) != int(context.manager.round_number):
			effective_duration += 1
			context.manager._skill_runtime_context[firestay_key] = int(context.manager.round_number)
			context.caster.show_status_text(GameText.text("roguelite.passive.feedback.firestay", "Lasting Cinders +1"), Color(1.0, 0.55, 0.2, 1.0))
	var original_surfaces: Dictionary = {}
	for cell in context.affected_cells:
		original_surfaces[cell] = grid.get_cell_surface_id(cell)
	SurfaceSystem.process_fire_skill_surfaces(context.manager, context.skill, context.affected_cells, context.caster)
	for cell in context.affected_cells:
		if not grid.is_valid_cell(cell) or grid.is_obstacle_cell(cell):
			continue
		var original_surface := String(original_surfaces.get(cell, "none"))
		# Reactions are atomic: a cell turned into water or steam this cast is not
		# immediately painted back into fire.
		if original_surface in ["oil", "water", "electrified_water", "ice"]:
			continue
		grid.set_cell_surface(cell, "fire", false, effective_duration)
	grid.draw_base_map()
	context.emit_skill_used(context.affected_cells)
	return false
