## FirstHitGuardModule.gd — 首次受傷時轉移傷害的一次性護衛。
##
## 以來源、目標、比例與剩餘觸發次數登錄；不使用回合數自然倒數。

class_name FirstHitGuardModule
extends SkillEffectModule

const GameText = preload("res://scripts/localization/GameText.gd")

@export_range(0.0, 1.0, 0.05) var transfer_ratio: float = 0.5
@export var status_text_key: String = "battle.status.guard_oath"
@export var status_text_color: Color = Color(0.72, 0.9, 1.0, 1.0)

func can_execute(context: SkillExecutionContext) -> bool:
	return enabled and context.is_caster_valid()

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	if context.manager == null or context.caster == null or context.caster.data == null:
		return []
	var grid = context.get_grid()
	if grid == null:
		return []
	return cells.filter(func(cell):
		var target = grid.get_unit_on_cell(cell)
		return target != null and is_instance_valid(target) and target.is_alive and target != context.caster \
			and target.data != null and target.data.team == context.caster.data.team
	)

func execute(context: SkillExecutionContext) -> bool:
	var target = context.get_target()
	if target == null or not is_instance_valid(target) or not target.is_alive or target == context.caster:
		return false
	if target.data == null or context.caster.data == null or target.data.team != context.caster.data.team:
		return false
	var caster_id: int = context.caster.get_instance_id()
	context.manager._guard_oath_target_by_guardian[caster_id] = target.get_instance_id()
	context.manager._guard_oath_ratio_by_guardian[caster_id] = transfer_ratio
	context.manager._guard_oath_rounds_by_guardian[caster_id] = 1
	if not status_text_key.is_empty():
		target.show_status_text(GameText.text(status_text_key, ""), status_text_color)
	context.emit_skill_used([target.grid_pos])
	return false
