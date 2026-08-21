## ReserveApModule.gd — 將本回合剩餘 AP 帶入下一次行動的專屬能力。
##
## 此模組是「潛影蓄力」的完整流程，並非全職業資源系統：施放當下
## 只保存 AP、使施放者潛行並結束回合；下一個自己的 turn-start 再把
## 保存值注入 current_ap，讓既有 BattleUnit.start_turn() 正常補 AP。

class_name ReserveApModule
extends SkillEffectModule

const GameText = preload("res://scripts/localization/GameText.gd")

@export var maximum_reserved_ap: int = 6
@export var maximum_total_ap: int = 10
@export var stealth_status_text_key: String = "battle.status.stealth"
@export var reserve_status_text_key: String = "battle.status.ap_reserved"
@export var status_text_color: Color = Color(0.55, 0.48, 0.94, 1.0)

var _reserved_ap_by_unit: Dictionary = {}
var _active_bonus_by_unit: Dictionary = {}

func can_execute(context: SkillExecutionContext) -> bool:
	if not enabled or not context.is_caster_valid():
		return false
	var unit_id: int = context.caster.get_instance_id()
	# 已帶著爆發上限的回合不能再次儲存，避免 AP 跨回合無限累積。
	return not _active_bonus_by_unit.has(unit_id) and not _reserved_ap_by_unit.has(unit_id)

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	return cells if can_execute(context) else []

func execute(context: SkillExecutionContext) -> bool:
	if not can_execute(context):
		return true
	var unit_id: int = context.caster.get_instance_id()
	var reserved := clampi(int(context.caster.current_ap), 0, maximum_reserved_ap)
	_reserved_ap_by_unit[unit_id] = reserved
	_apply_stealth(context.manager, context.caster)
	if reserved > 0:
		context.caster.show_status_text(
			"%s +%d" % [GameText.text(reserve_status_text_key, "AP Reserved"), reserved],
			status_text_color
		)
	else:
		context.caster.show_status_text(GameText.text(stealth_status_text_key, "Stealth"), status_text_color)
	var old_ap := int(context.caster.current_ap)
	context.caster.current_ap = 0
	context.manager.EventBus.unit_ap_changed.emit(context.caster, old_ap, 0)
	context.emit_skill_used([context.caster.grid_pos])
	# 由技能執行完成後的共用邊界收束，確保冷卻與 UI 已先完成更新。
	if context.manager.has_method("queue_end_turn_after_skill"):
		context.manager.queue_end_turn_after_skill()
	return true

func on_turn_start(context: SkillExecutionContext) -> void:
	if not context.is_caster_valid():
		return
	var unit_id: int = context.caster.get_instance_id()
	if not _reserved_ap_by_unit.has(unit_id):
		return
	var reserved := int(_reserved_ap_by_unit.get(unit_id, 0))
	_reserved_ap_by_unit.erase(unit_id)
	if reserved <= 0:
		return
	var base_max := int(context.caster.data.max_ap)
	var recovered_total := reserved + int(context.caster.data.ap_per_turn)
	_active_bonus_by_unit[unit_id] = maxi(0, mini(maximum_total_ap, recovered_total) - base_max)
	# 此 hook 位於 BattleUnit.start_turn() 之前；先放回 AP，使正常回復的
	# ap_per_turn 疊到擴張後的有效上限上（6 儲存 + 4 回復 = 10）。
	var old_ap := int(context.caster.current_ap)
	context.caster.current_ap = reserved
	context.manager.EventBus.unit_ap_changed.emit(context.caster, old_ap, reserved)
	context.caster.show_status_text("%s %d AP" % [GameText.text(reserve_status_text_key, "AP Reserved"), reserved], status_text_color)

func on_turn_end(context: SkillExecutionContext) -> void:
	if context.caster == null or not is_instance_valid(context.caster):
		return
	var unit_id: int = context.caster.get_instance_id()
	if not _active_bonus_by_unit.has(unit_id):
		return
	_active_bonus_by_unit.erase(unit_id)
	var base_max := int(context.caster.data.max_ap)
	if context.caster.current_ap > base_max:
		var old_ap := int(context.caster.current_ap)
		context.caster.current_ap = base_max
		context.manager.EventBus.unit_ap_changed.emit(context.caster, old_ap, base_max)
	context.caster.set_ap_display_max(context.manager.get_effective_max_ap(context.caster))

func get_temporary_ap_max_bonus(context: SkillExecutionContext) -> int:
	if context.caster == null or not is_instance_valid(context.caster):
		return 0
	return int(_active_bonus_by_unit.get(context.caster.get_instance_id(), 0))

func clear_all_state(manager) -> void:
	_reserved_ap_by_unit.clear()
	_active_bonus_by_unit.clear()
	if manager != null and "_rogue_stealth_units" in manager:
		manager._rogue_stealth_units.clear()

func clear_unit_state(manager, unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var unit_id: int = unit.get_instance_id()
	_reserved_ap_by_unit.erase(unit_id)
	_active_bonus_by_unit.erase(unit_id)
	if manager != null and "_rogue_stealth_units" in manager:
		manager._rogue_stealth_units.erase(unit_id)

func _apply_stealth(manager, unit) -> void:
	if manager == null or unit == null or not is_instance_valid(unit):
		return
	if manager.has_method("apply_stealth"):
		manager.apply_stealth(unit)
		return
	if not "_rogue_stealth_units" in manager:
		manager._rogue_stealth_units = {}
	manager._rogue_stealth_units[unit.get_instance_id()] = true
