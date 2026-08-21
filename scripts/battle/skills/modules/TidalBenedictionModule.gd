## TidalBenedictionModule.gd — 收束一片相連祝福水域的團隊續航。

class_name TidalBenedictionModule
extends SkillEffectModule

const GameText = preload("res://scripts/localization/GameText.gd")
const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")

@export var base_heal: int = 12
@export var heal_multiplier: float = 0.3
@export var guard_rounds: int = 1
@export var max_connected_cells: int = 12

func can_execute(context: SkillExecutionContext) -> bool:
	return enabled and context.is_caster_valid()

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	if context.caster == null or context.caster.data == null:
		return []
	var owner_team := int(context.caster.data.team)
	return cells.filter(func(cell):
		return not SurfaceSystem.get_connected_blessed_water_cells(context.manager, cell, owner_team, max_connected_cells).is_empty()
	)

func execute(context: SkillExecutionContext) -> bool:
	if context.caster.data == null:
		return false
	var grid = context.get_grid()
	if grid == null:
		return false
	var cells := SurfaceSystem.get_connected_blessed_water_cells(
		context.manager, context.target_cell, int(context.caster.data.team), max_connected_cells
	)
	if cells.is_empty():
		return false
	var heal_amount := maxi(1, int(float(base_heal) + float(context.caster.data.get_effective_attack()) * heal_multiplier))
	var seen: Dictionary = {}
	var affected_cells: Array = []
	for cell_variant in cells:
		var unit = grid.get_unit_on_cell(cell_variant)
		if unit == null or not is_instance_valid(unit) or not unit.is_alive or unit.data == null:
			continue
		if int(unit.data.team) != int(context.caster.data.team) or seen.has(unit.get_instance_id()):
			continue
		seen[unit.get_instance_id()] = true
		unit.heal(heal_amount)
		if guard_rounds > 0:
			StatusSystem.apply_status_rounds(context.manager._guard_rounds_by_unit, unit, guard_rounds)
			unit.show_status_text(GameText.text("battle.status.guard", "Guard"), Color(0.62, 0.87, 1.0, 1.0))
		affected_cells.append(unit.grid_pos)
	context.emit_skill_used(affected_cells)
	return false
