## FirstHitWardModule.gd — 降低下一次敵方攻擊傷害的一次性聖盾。

class_name FirstHitWardModule
extends SkillEffectModule

const GameText = preload("res://scripts/localization/GameText.gd")

const STATE_KEY := "first_hit_ward_by_unit"

@export_range(0.0, 1.0, 0.05) var reduction_ratio: float = 0.7
@export var status_text_key: String = "battle.status.first_hit_ward"
@export var status_text_color: Color = Color(0.88, 0.94, 1.0, 1.0)

func can_execute(context: SkillExecutionContext) -> bool:
	return enabled and context.is_caster_valid() and reduction_ratio > 0.0

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	var grid = context.get_grid()
	if grid == null or context.caster == null or context.caster.data == null:
		return []
	return cells.filter(func(cell):
		var target = grid.get_unit_on_cell(cell)
		return target != null and is_instance_valid(target) and target.is_alive \
			and target.data != null and int(target.data.team) == int(context.caster.data.team)
	)

func execute(context: SkillExecutionContext) -> bool:
	var target = context.get_target()
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return false
	if target.data == null or context.caster.data == null or int(target.data.team) != int(context.caster.data.team):
		return false
	var wards := _state(context.manager)
	wards[target.get_instance_id()] = clampf(reduction_ratio, 0.0, 1.0)
	if not status_text_key.is_empty():
		target.show_status_text(GameText.text(status_text_key, "Ward"), status_text_color)
	context.emit_skill_used([target.grid_pos])
	return false

func clear_all_state(manager) -> void:
	if manager != null and manager._skill_runtime_context.has(STATE_KEY):
		manager._skill_runtime_context.erase(STATE_KEY)

func clear_unit_state(manager, unit) -> void:
	if manager == null or unit == null or not is_instance_valid(unit):
		return
	_state(manager).erase(unit.get_instance_id())

static func consume_damage_reduction(manager, target, attacker, damage: int) -> int:
	if damage <= 0 or manager == null or target == null or not is_instance_valid(target):
		return damage
	if attacker == null or not is_instance_valid(attacker) or attacker.data == null or target.data == null:
		return damage
	if int(attacker.data.team) == int(target.data.team):
		return damage
	var wards := _state(manager)
	var unit_id: int = target.get_instance_id()
	if not wards.has(unit_id):
		return damage
	var reduction := clampf(float(wards[unit_id]), 0.0, 1.0)
	wards.erase(unit_id)
	target.show_status_text(GameText.text("battle.status.first_hit_ward", "Ward"), Color(0.88, 0.94, 1.0, 1.0))
	return maxi(0, damage - int(floor(float(damage) * reduction)))

static func _state(manager) -> Dictionary:
	if not manager._skill_runtime_context.has(STATE_KEY) or typeof(manager._skill_runtime_context.get(STATE_KEY)) != TYPE_DICTIONARY:
		manager._skill_runtime_context[STATE_KEY] = {}
	return manager._skill_runtime_context[STATE_KEY] as Dictionary
