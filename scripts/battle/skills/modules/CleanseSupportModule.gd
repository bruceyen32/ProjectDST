## CleanseSupportModule.gd — 分類淨化並賦予下一個主動技能 AP 折扣。

class_name CleanseSupportModule
extends SkillEffectModule

const GameText = preload("res://scripts/localization/GameText.gd")
const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")

const DISCOUNT_STATE_KEY := "next_skill_ap_discount_by_unit"

@export var skill_ap_discount: int = 1
@export var minimum_skill_ap_cost: int = 1

func can_execute(context: SkillExecutionContext) -> bool:
	return enabled and context.is_caster_valid()

func execute(context: SkillExecutionContext) -> bool:
	var grid = context.get_grid()
	if grid == null or context.caster.data == null:
		return false
	var seen: Dictionary = {}
	var affected: Array = []
	for cell_variant in context.affected_cells:
		var unit = grid.get_unit_on_cell(cell_variant)
		if unit == null or not is_instance_valid(unit) or not unit.is_alive or unit.data == null:
			continue
		if int(unit.data.team) != int(context.caster.data.team) or seen.has(unit.get_instance_id()):
			continue
		seen[unit.get_instance_id()] = true
		_cleanse_one_control(context.manager, unit)
		_cleanse_one_resource(context.manager, unit)
		if skill_ap_discount > 0:
			var discounts := _discount_state(context.manager)
			discounts[unit.get_instance_id()] = maxi(int(discounts.get(unit.get_instance_id(), 0)), skill_ap_discount)
		unit.show_status_text(GameText.text("battle.status.order_reset", "Order Reset"), Color(0.75, 0.95, 1.0, 1.0))
		affected.append(unit.grid_pos)
	context.emit_skill_used(affected)
	return false

func clear_all_state(manager) -> void:
	if manager != null:
		manager._skill_runtime_context.erase(DISCOUNT_STATE_KEY)

func clear_unit_state(manager, unit) -> void:
	if manager == null or unit == null or not is_instance_valid(unit):
		return
	_discount_state(manager).erase(unit.get_instance_id())

static func get_effective_skill_ap_cost(manager, unit, skill) -> int:
	if skill == null:
		return 0
	var base_cost := maxi(0, int(skill.ap_cost))
	if manager == null or unit == null or not is_instance_valid(unit) or base_cost <= 0:
		return base_cost
	var discount := int(_discount_state(manager).get(unit.get_instance_id(), 0))
	if String(skill.skill_name_key) == "skill.rogue_ambush_stab.name" \
			and int(manager._skill_runtime_context.get("p0_rogue_mist_chain_actor", 0)) == unit.get_instance_id():
		discount = maxi(discount, 1)
	if discount <= 0:
		return base_cost
	return maxi(1, base_cost - discount)

static func consume_skill_ap_discount(manager, unit) -> void:
	if manager == null or unit == null or not is_instance_valid(unit):
		return
	_discount_state(manager).erase(unit.get_instance_id())
	manager._skill_runtime_context.erase("p0_rogue_mist_chain_actor")

static func _cleanse_one_control(manager, unit) -> bool:
	var unit_id: int = unit.get_instance_id()
	if StatusSystem.get_status_rounds(manager._frozen_rounds_by_unit, unit) > 0:
		StatusSystem.clear_timed_status(manager, StatusSystem.STATUS_FROZEN, unit)
		manager._frozen_rounds_by_unit.erase(unit_id)
		return true
	if StatusSystem.get_status_rounds(manager._stun_rounds_by_unit, unit) > 0:
		manager._stun_rounds_by_unit.erase(unit_id)
		return true
	if StatusSystem.get_status_rounds(manager._root_rounds_by_unit, unit) > 0:
		StatusSystem.clear_timed_status(manager, StatusSystem.STATUS_ROOT, unit)
		manager._root_rounds_by_unit.erase(unit_id)
		return true
	if StatusSystem.get_status_rounds(manager._taunt_rounds_by_unit, unit) > 0:
		StatusSystem.clear_timed_status(manager, StatusSystem.STATUS_TAUNT, unit)
		manager._taunt_rounds_by_unit.erase(unit_id)
		manager._taunt_source_by_unit.erase(unit_id)
		return true
	return false

static func _cleanse_one_resource(manager, unit) -> bool:
	if StatusSystem.get_status_rounds(manager._ap_max_penalty_rounds_by_unit, unit) <= 0:
		return false
	StatusSystem.clear_timed_status(manager, StatusSystem.STATUS_AP_MAX_PENALTY, unit)
	manager._ap_max_penalty_rounds_by_unit.erase(unit.get_instance_id())
	manager._ap_max_penalty_by_unit.erase(unit.get_instance_id())
	return true

static func _discount_state(manager) -> Dictionary:
	if not manager._skill_runtime_context.has(DISCOUNT_STATE_KEY) or typeof(manager._skill_runtime_context.get(DISCOUNT_STATE_KEY)) != TYPE_DICTIONARY:
		manager._skill_runtime_context[DISCOUNT_STATE_KEY] = {}
	return manager._skill_runtime_context[DISCOUNT_STATE_KEY] as Dictionary
