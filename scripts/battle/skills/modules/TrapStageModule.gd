## TrapStageModule.gd — AI sequence gate for the Rift Thrower's push-then-execute kit.
## The setup mark cannot be consumed until a later round, giving players a full
## response window after the warning is shown.
class_name TrapStageModule
extends SkillEffectModule

const GameText = preload("res://scripts/localization/GameText.gd")
const STATE_KEY := "trap_edge_exposed_by_target"

enum StageMode { SETUP, EXECUTE }

@export var stage_mode: StageMode = StageMode.SETUP
@export var status_text_key: String = "battle.status.edge_exposed"
@export var status_text_color: Color = Color(1.0, 0.68, 0.34, 1.0)

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	if context.manager == null or context.caster == null or context.caster.data == null:
		return []
	var grid = context.get_grid()
	if grid == null:
		return []
	return cells.filter(func(cell):
		var target = grid.get_unit_on_cell(cell)
		if target == null or not is_instance_valid(target) or not target.is_alive or target.data == null:
			return false
		if int(target.data.team) == int(context.caster.data.team):
			return false
		return not _is_marked(context.manager, context.caster, target) if stage_mode == StageMode.SETUP else _is_exposed(context.manager, context.caster, target)
	)

func execute(context: SkillExecutionContext) -> bool:
	var target = context.get_target()
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return false
	if stage_mode == StageMode.SETUP:
		_state(context.manager)[target.get_instance_id()] = {
			"owner_id": context.caster.get_instance_id(),
			"exposed_round": _get_round(context.manager),
		}
		if not status_text_key.is_empty():
			target.show_status_text(GameText.text(status_text_key, "Edge Exposed"), status_text_color)
		if target.has_method("set_tactical_indicator"):
			target.set_tactical_indicator(GameText.text(status_text_key, "Edge Exposed"), status_text_color)
	else:
		_state(context.manager).erase(target.get_instance_id())
		if target.has_method("clear_tactical_indicator"):
			target.clear_tactical_indicator()
	return false

func clear_all_state(manager) -> void:
	if manager == null:
		return
	for target_id in _state(manager).keys():
		_clear_target_indicator(manager, int(target_id))
	manager._skill_runtime_context.erase(STATE_KEY)

func clear_unit_state(manager, unit) -> void:
	if manager == null or unit == null or not is_instance_valid(unit):
		return
	var state := _state(manager)
	var unit_id: int = unit.get_instance_id()
	if state.has(unit_id):
		_clear_target_indicator(manager, unit_id)
	state.erase(unit_id)
	for target_id in state.keys():
		var record = state[target_id] as Dictionary
		if int(record.get("owner_id", 0)) == unit_id:
			_clear_target_indicator(manager, int(target_id))
			state.erase(target_id)

static func _is_marked(manager, caster, target) -> bool:
	if manager == null or caster == null or target == null:
		return false
	var record = _state(manager).get(target.get_instance_id(), {}) as Dictionary
	return int(record.get("owner_id", 0)) == caster.get_instance_id()

static func _is_exposed(manager, caster, target) -> bool:
	if not _is_marked(manager, caster, target):
		return false
	var record = _state(manager).get(target.get_instance_id(), {}) as Dictionary
	return _get_round(manager) > int(record.get("exposed_round", _get_round(manager)))

static func _get_round(manager) -> int:
	return int(manager.round_number) if "round_number" in manager else 0

static func _clear_target_indicator(manager, target_id: int) -> void:
	if not ("all_units" in manager):
		return
	for unit in manager.all_units:
		if unit != null and is_instance_valid(unit) and unit.get_instance_id() == target_id and unit.has_method("clear_tactical_indicator"):
			unit.clear_tactical_indicator()
			return
static func _state(manager) -> Dictionary:
	if not manager._skill_runtime_context.has(STATE_KEY) or typeof(manager._skill_runtime_context.get(STATE_KEY)) != TYPE_DICTIONARY:
		manager._skill_runtime_context[STATE_KEY] = {}
	return manager._skill_runtime_context[STATE_KEY] as Dictionary