## IndomitableCounterattackModule.gd — 承傷門檻後的下一回合反攻被動。
##
## 這是事件型專屬能力：由共用的 SkillExecutor 傷害／回合事件入口派送，
## 不依賴 BattleManager 或職業 Logic 的技能 ID 判斷。

class_name IndomitableCounterattackModule
extends SkillEffectModule

const GameText = preload("res://scripts/localization/GameText.gd")

@export_range(0.01, 1.0, 0.01) var damage_threshold_ratio: float = 0.25
@export var ap_bonus: int = 2
@export var ready_status_text_key: String = "battle.status.indomitable_ready"
@export var active_status_text_key: String = "battle.status.indomitable"
@export var status_text_color: Color = Color(1.0, 0.72, 0.3, 1.0)

var _damage_by_unit: Dictionary = {}
var _pending_by_unit: Dictionary = {}
var _triggered_by_unit: Dictionary = {}
var _active_ap_bonus_by_unit: Dictionary = {}

func on_damage_taken(context: SkillExecutionContext, attacker, actual_damage: int) -> void:
	if not enabled or actual_damage <= 0 or not context.is_caster_valid() or attacker == null or not is_instance_valid(attacker):
		return
	if attacker.data == null or context.caster.data == null or attacker.data.team == context.caster.data.team:
		return
	var unit_id: int = context.caster.get_instance_id()
	if _triggered_by_unit.has(unit_id) or _pending_by_unit.has(unit_id):
		return
	var total: int = int(_damage_by_unit.get(unit_id, 0)) + actual_damage
	_damage_by_unit[unit_id] = total
	var threshold: int = maxi(1, int(ceil(float(context.caster.data.get_effective_max_hp()) * damage_threshold_ratio)))
	if total >= threshold:
		_triggered_by_unit[unit_id] = true
		_pending_by_unit[unit_id] = true
		context.caster.show_status_text(GameText.text(ready_status_text_key, "Indomitable Ready"), status_text_color)
	else:
		context.caster.show_status_text("%s %d/%d" % [GameText.text(ready_status_text_key, "Indomitable"), total, threshold], status_text_color)

func on_turn_start(context: SkillExecutionContext) -> void:
	if not enabled or not context.is_caster_valid():
		return
	var unit_id: int = context.caster.get_instance_id()
	# 每次自己的回合開始都重設下一段敵方攻勢的累積窗口。
	_damage_by_unit.erase(unit_id)
	if not _pending_by_unit.has(unit_id):
		return
	_pending_by_unit.erase(unit_id)
	_active_ap_bonus_by_unit[unit_id] = maxi(0, ap_bonus)
	context.caster.reset_all_skill_cooldowns()
	context.caster.show_status_text(GameText.text(active_status_text_key, "Indomitable"), status_text_color)

func on_turn_end(context: SkillExecutionContext) -> void:
	if not enabled or context.caster == null or not is_instance_valid(context.caster):
		return
	var unit_id: int = context.caster.get_instance_id()
	if not _active_ap_bonus_by_unit.has(unit_id):
		return
	_active_ap_bonus_by_unit.erase(unit_id)
	var base_max: int = int(context.caster.data.max_ap)
	if context.caster.current_ap > base_max:
		var old_ap: int = context.caster.current_ap
		context.caster.current_ap = base_max
		context.manager.EventBus.unit_ap_changed.emit(context.caster, old_ap, context.caster.current_ap)
	context.caster.set_ap_display_max(context.manager.get_effective_max_ap(context.caster))

func get_temporary_ap_max_bonus(context: SkillExecutionContext) -> int:
	if context.caster == null or not is_instance_valid(context.caster):
		return 0
	return int(_active_ap_bonus_by_unit.get(context.caster.get_instance_id(), 0))

func clear_all_state(_manager) -> void:
	_damage_by_unit.clear()
	_pending_by_unit.clear()
	_triggered_by_unit.clear()
	_active_ap_bonus_by_unit.clear()

func clear_unit_state(_manager, unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var unit_id: int = unit.get_instance_id()
	_damage_by_unit.erase(unit_id)
	_pending_by_unit.erase(unit_id)
	_triggered_by_unit.erase(unit_id)
	_active_ap_bonus_by_unit.erase(unit_id)
