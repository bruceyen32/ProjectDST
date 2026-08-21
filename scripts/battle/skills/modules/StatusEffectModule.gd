## StatusEffectModule.gd — 事件式狀態的通用施加／消耗模組
##
## 新技能不得直接操作 BattleManager 的狀態 Dictionary；統一透過
## StatusSystem 的事件式生命週期 API，以免因速度順序提早失效。

class_name StatusEffectModule
extends SkillEffectModule

const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const GameText = preload("res://scripts/localization/GameText.gd")

enum Action { APPLY, CONSUME }
enum TargetSelector { CASTER, TARGET_CELL, ALL_ENEMIES, ALL_ALLIES }
enum Expiry { SOURCE_TURN_START, TARGET_TURN_END_AFTER_ACTION, TARGET_TURN_START_AFTER_ACTION }

@export var action: Action = Action.APPLY
@export var status_id: String = ""
@export var target_selector: TargetSelector = TargetSelector.TARGET_CELL
@export var expiry: Expiry = Expiry.TARGET_TURN_END_AFTER_ACTION
@export var value: int = 1
## 僅凍結使用；目標必須完整結束多少次行動後才解除。
@export var complete_actions: int = 2
@export var only_if_has_status: String = ""
@export var status_text_key: String = ""
@export var status_text_color: Color = Color.WHITE
## 僅用於沒有其他會送出 skill_used 的效果鏈（例如純增益／控制）。
@export var emit_skill_event: bool = false

func can_execute(context: SkillExecutionContext) -> bool:
	return enabled and not status_id.is_empty()

func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null or not context.is_caster_valid():
		return false
	for target in _resolve_targets(context):
		if target == null or not is_instance_valid(target) or not target.is_alive:
			continue
		if not only_if_has_status.is_empty() and not _has_status(context.manager, only_if_has_status, target):
			continue
		if action == Action.CONSUME:
			StatusSystem.clear_timed_status(context.manager, status_id, target)
			continue
		_apply(context, target)
	if emit_skill_event:
		context.emit_skill_used()
	return false

func _resolve_targets(context: SkillExecutionContext) -> Array:
	var grid = context.get_grid()
	if grid == null or context.caster.data == null:
		return []
	match target_selector:
		TargetSelector.CASTER:
			return [context.caster]
		TargetSelector.TARGET_CELL:
			var target = context.get_target()
			return [target] if target != null else []
		TargetSelector.ALL_ENEMIES, TargetSelector.ALL_ALLIES:
			var want_allies := target_selector == TargetSelector.ALL_ALLIES
			var result: Array = []
			var seen: Dictionary = {}
			for cell in context.affected_cells:
				var unit = grid.get_unit_on_cell(cell)
				if unit == null or not is_instance_valid(unit) or not unit.is_alive or unit.data == null:
					continue
				if (unit.data.team == context.caster.data.team) != want_allies:
					continue
				if seen.has(unit.get_instance_id()):
					continue
				seen[unit.get_instance_id()] = true
				result.append(unit)
			return result
	return []

func _apply(context: SkillExecutionContext, target) -> void:
	if not _is_supported_status(status_id):
		return
	var status_map: Dictionary = _get_status_map(context.manager, status_id)
	if status_id == StatusSystem.STATUS_AP_MAX_PENALTY:
		context.manager.apply_ap_max_penalty(target, value)
		return
	if status_id == StatusSystem.STATUS_FROZEN:
		StatusSystem.apply_frozen(context.manager, target, context.caster, complete_actions)
		if not status_text_key.is_empty():
			target.show_status_text(GameText.text(status_text_key, ""), status_text_color)
		return
	# 失衡有固定的「目標完整行動一次後，於下次行動開始前解除」生命週期，
	# 並需同步 BattleUnit 的失衡指示器；統一走 StatusSystem 專用入口。
	if status_id == StatusSystem.STATUS_OFF_BALANCE:
		StatusSystem.apply_off_balance(context.manager, target)
		if not status_text_key.is_empty():
			target.show_status_text(GameText.text(status_text_key, ""), status_text_color)
		return
	StatusSystem.apply_timed_status(context.manager, status_id, status_map, target, _expiry_key(), context.caster)
	if status_id == StatusSystem.STATUS_ANCHOR:
		context.manager._anchor_charges_by_unit[target.get_instance_id()] = maxi(1, value)
		context.manager._anchor_source_by_unit[target.get_instance_id()] = context.caster.get_instance_id()
	if not status_text_key.is_empty():
		target.show_status_text(GameText.text(status_text_key, ""), status_text_color)

func _expiry_key() -> String:
	match expiry:
		Expiry.SOURCE_TURN_START: return StatusSystem.EXPIRES_SOURCE_TURN_START
		Expiry.TARGET_TURN_START_AFTER_ACTION: return StatusSystem.EXPIRES_TARGET_TURN_START_AFTER_ACTION
		_: return StatusSystem.EXPIRES_TARGET_TURN_END_AFTER_ACTION

static func _get_status_map(manager, id: String) -> Dictionary:
	match id:
		StatusSystem.STATUS_OFF_BALANCE: return manager._off_balance_rounds_by_unit
		StatusSystem.STATUS_ROOT: return manager._root_rounds_by_unit
		StatusSystem.STATUS_FROZEN: return manager._frozen_rounds_by_unit
		StatusSystem.STATUS_TAUNT: return manager._taunt_rounds_by_unit
		StatusSystem.STATUS_AP_MAX_PENALTY: return manager._ap_max_penalty_rounds_by_unit
		StatusSystem.STATUS_GUARD: return manager._guard_rounds_by_unit
		StatusSystem.STATUS_LINE_COUNTER: return manager._line_counter_rounds_by_unit
		StatusSystem.STATUS_ANCHOR: return manager._anchor_rounds_by_unit
	return {}

static func _is_supported_status(id: String) -> bool:
	return id in [
		StatusSystem.STATUS_OFF_BALANCE,
		StatusSystem.STATUS_ROOT,
		StatusSystem.STATUS_FROZEN,
		StatusSystem.STATUS_TAUNT,
		StatusSystem.STATUS_AP_MAX_PENALTY,
		StatusSystem.STATUS_GUARD,
		StatusSystem.STATUS_LINE_COUNTER,
		StatusSystem.STATUS_ANCHOR,
	]

static func _has_status(manager, id: String, target) -> bool:
	return StatusSystem.get_status_rounds(_get_status_map(manager, id), target) > 0
