extends RefCounted

const STATUS_OFF_BALANCE := "off_balance"
const STATUS_ROOT := "root"
const STATUS_FROZEN := "frozen"
const STATUS_TAUNT := "taunt"
const STATUS_AP_MAX_PENALTY := "ap_max_penalty"
const STATUS_GUARD := "guard"
const STATUS_LINE_COUNTER := "line_counter"
const STATUS_ANCHOR := "anchor"

const EXPIRES_SOURCE_TURN_START := "source_turn_start"
const EXPIRES_TARGET_TURN_END_AFTER_ACTION := "target_turn_end_after_action"
const EXPIRES_TARGET_TURN_START_AFTER_ACTION := "target_turn_start_after_action"

## 新版事件式狀態入口。舊 map 保持為相容查詢面，期限改由 metadata 控制。
static func apply_timed_status(manager, status_id: String, status_map: Dictionary, target, expires_on: String, source = null, actions_to_complete: int = 1) -> void:
	if manager == null or target == null or not is_instance_valid(target):
		return
	var target_id: int = target.get_instance_id()
	status_map[target_id] = 1
	var source_id: int = source.get_instance_id() if source != null and is_instance_valid(source) else target_id
	var records: Dictionary = manager._timed_statuses_by_id.get(status_id, {})
	records[target_id] = {
		"source_id": source_id,
		"expires_on": expires_on,
		"target_started_once": false,
		"actions_remaining": maxi(1, actions_to_complete),
	}
	manager._timed_statuses_by_id[status_id] = records

static func _has_timed_status(manager, status_id: String, unit) -> bool:
	if manager == null or unit == null or not is_instance_valid(unit):
		return false
	var records: Dictionary = manager._timed_statuses_by_id.get(status_id, {})
	return records.has(unit.get_instance_id())

static func _remove_timed_status(manager, status_id: String, target_id: int, target = null) -> void:
	var records: Dictionary = manager._timed_statuses_by_id.get(status_id, {})
	records.erase(target_id)
	if records.is_empty():
		manager._timed_statuses_by_id.erase(status_id)
	else:
		manager._timed_statuses_by_id[status_id] = records
	match status_id:
		STATUS_OFF_BALANCE:
			manager._off_balance_rounds_by_unit.erase(target_id)
			if target != null and is_instance_valid(target) and target.has_method("set_off_balance_indicator"):
				target.set_off_balance_indicator(false)
		STATUS_ROOT:
			manager._root_rounds_by_unit.erase(target_id)
		STATUS_FROZEN:
			manager._frozen_rounds_by_unit.erase(target_id)
		STATUS_TAUNT:
			manager._taunt_rounds_by_unit.erase(target_id)
			manager._taunt_source_by_unit.erase(target_id)
		STATUS_AP_MAX_PENALTY:
			manager._ap_max_penalty_rounds_by_unit.erase(target_id)
			manager._ap_max_penalty_by_unit.erase(target_id)
		STATUS_GUARD:
			manager._guard_rounds_by_unit.erase(target_id)
		STATUS_LINE_COUNTER:
			manager._line_counter_rounds_by_unit.erase(target_id)
		STATUS_ANCHOR:
			manager._anchor_rounds_by_unit.erase(target_id)
			manager._anchor_charges_by_unit.erase(target_id)
			manager._anchor_source_by_unit.erase(target_id)

## 供技能在「消耗狀態」時一併清除其期限紀錄，避免殘留事件在往後回合再次介入。
static func clear_timed_status(manager, status_id: String, target) -> void:
	if manager == null or target == null or not is_instance_valid(target):
		return
	_remove_timed_status(manager, status_id, target.get_instance_id(), target)

static func _process_timed_statuses_for_turn_start(manager, unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var unit_id: int = unit.get_instance_id()
	for status_id_variant in manager._timed_statuses_by_id.keys().duplicate():
		var status_id: String = String(status_id_variant)
		var records: Dictionary = manager._timed_statuses_by_id.get(status_id, {})
		for target_id_variant in records.keys().duplicate():
			var target_id: int = int(target_id_variant)
			var record: Dictionary = records.get(target_id, {})
			var expires_on: String = String(record.get("expires_on", ""))
			if expires_on == EXPIRES_SOURCE_TURN_START and int(record.get("source_id", 0)) == unit_id:
				_remove_timed_status(manager, status_id, target_id, unit if target_id == unit_id else null)
				continue
			if (expires_on == EXPIRES_TARGET_TURN_START_AFTER_ACTION or expires_on == EXPIRES_TARGET_TURN_END_AFTER_ACTION) and target_id == unit_id:
				if bool(record.get("target_started_once", false)):
					if expires_on == EXPIRES_TARGET_TURN_START_AFTER_ACTION:
						_remove_timed_status(manager, status_id, target_id, unit)
				else:
					record["target_started_once"] = true
					records[target_id] = record
					manager._timed_statuses_by_id[status_id] = records

static func _process_timed_statuses_for_turn_end(manager, unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var unit_id: int = unit.get_instance_id()
	for status_id_variant in manager._timed_statuses_by_id.keys().duplicate():
		var status_id: String = String(status_id_variant)
		var records: Dictionary = manager._timed_statuses_by_id.get(status_id, {})
		for target_id_variant in records.keys().duplicate():
			var target_id: int = int(target_id_variant)
			var record: Dictionary = records.get(target_id, {})
			var expires_on: String = String(record.get("expires_on", ""))
			if expires_on == EXPIRES_TARGET_TURN_END_AFTER_ACTION and target_id == unit_id \
					and bool(record.get("target_started_once", false)):
				var actions_remaining := int(record.get("actions_remaining", 1)) - 1
				if actions_remaining <= 0:
					_remove_timed_status(manager, status_id, target_id, unit)
				else:
					record["actions_remaining"] = actions_remaining
					records[target_id] = record
					manager._timed_statuses_by_id[status_id] = records

static func apply_status_rounds(status_map: Dictionary, unit, rounds: int) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var unit_id: int = unit.get_instance_id()
	status_map[unit_id] = maxi(int(status_map.get(unit_id, 0)), rounds)

## 失衡要跨過受影響者的一次完整行動，並在其第二次開始行動前解除。
static func apply_off_balance(manager, unit) -> void:
	if manager == null or unit == null or not is_instance_valid(unit):
		return
	apply_timed_status(manager, STATUS_OFF_BALANCE, manager._off_balance_rounds_by_unit, unit, EXPIRES_TARGET_TURN_START_AFTER_ACTION)
	if unit.has_method("set_off_balance_indicator"):
		unit.set_off_balance_indicator(true)

## 凍結封鎖目標的完整行動；以事件期限避免速度順序造成少跳或多跳一回合。
static func apply_frozen(manager, unit, source = null, complete_actions: int = 2) -> void:
	if manager == null or unit == null or not is_instance_valid(unit):
		return
	apply_timed_status(
		manager,
		STATUS_FROZEN,
		manager._frozen_rounds_by_unit,
		unit,
		EXPIRES_TARGET_TURN_END_AFTER_ACTION,
		source,
		maxi(1, complete_actions)
	)

static func get_status_rounds(status_map: Dictionary, unit) -> int:
	if unit == null or not is_instance_valid(unit):
		return 0
	return int(status_map.get(unit.get_instance_id(), 0))

static func tick_status_for_unit(status_map: Dictionary, unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var unit_id: int = unit.get_instance_id()
	if not status_map.has(unit_id):
		return
	var next_rounds: int = int(status_map[unit_id]) - 1
	if next_rounds <= 0:
		status_map.erase(unit_id)
	else:
		status_map[unit_id] = next_rounds

static func apply_turn_start_effects(manager, unit) -> void:
	if unit == null or not is_instance_valid(unit) or not unit.is_alive:
		return
	_process_timed_statuses_for_turn_start(manager, unit)
	if get_status_rounds(manager._bleed_rounds_by_unit, unit) > 0:
		unit.apply_surface_damage(manager.get_status_damage_bleed(), Color(0.95, 0.32, 0.36, 1.0))
		unit.show_status_text(GameText.text("battle.status.bleed", "Bleed"), Color(1.0, 0.55, 0.55, 1.0))
		await manager.get_tree().create_timer(0.1).timeout
	if not is_instance_valid(unit) or not unit.is_alive:
		return
	if get_status_rounds(manager._burning_rounds_by_unit, unit) > 0:
		unit.apply_surface_damage(manager.get_status_damage_burning(), Color(1.0, 0.52, 0.25, 1.0))
		unit.show_status_text(GameText.text("battle.status.burn", "Burn"), Color(1.0, 0.62, 0.28, 1.0))
		await manager.get_tree().create_timer(0.1).timeout
	if not is_instance_valid(unit) or not unit.is_alive:
		return
	if get_status_rounds(manager._poison_rounds_by_unit, unit) > 0:
		unit.apply_surface_damage(manager.get_status_damage_poison(), Color(0.48, 0.88, 0.38, 1.0))
		unit.show_status_text(GameText.text("battle.status.poison", "Poison"), Color(0.42, 0.95, 0.38, 1.0))
		await manager.get_tree().create_timer(0.1).timeout
	if not is_instance_valid(unit) or not unit.is_alive:
		return
	# 未遷移的舊狀態仍使用原本 tick，避免影響其他職業技能。
	if get_status_rounds(manager._off_balance_rounds_by_unit, unit) > 0 and not _has_timed_status(manager, STATUS_OFF_BALANCE, unit):
		tick_status_for_unit(manager._off_balance_rounds_by_unit, unit)
		if get_status_rounds(manager._off_balance_rounds_by_unit, unit) <= 0 and unit.has_method("set_off_balance_indicator"):
			unit.set_off_balance_indicator(false)
	tick_status_for_unit(manager._bleed_rounds_by_unit, unit)
	tick_status_for_unit(manager._stun_rounds_by_unit, unit)
	tick_status_for_unit(manager._burning_rounds_by_unit, unit)
	tick_status_for_unit(manager._shocked_rounds_by_unit, unit)
	tick_status_for_unit(manager._armor_break_rounds_by_unit, unit)
	if not _has_timed_status(manager, STATUS_GUARD, unit):
		tick_status_for_unit(manager._guard_rounds_by_unit, unit)
	tick_status_for_unit(manager._counter_rounds_by_unit, unit)
	if not _has_timed_status(manager, STATUS_LINE_COUNTER, unit):
		tick_status_for_unit(manager._line_counter_rounds_by_unit, unit)
	tick_status_for_unit(manager._death_ward_rounds_by_unit, unit)
	tick_status_for_unit(manager._poison_rounds_by_unit, unit)
	tick_damage_transfer_status_for_guardian(manager, unit)

	## 定身完整覆蓋目標的行動回合，故在目標完成下一次行動後才解除。
static func apply_turn_end_effects(manager, unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	# 守線反擊只封鎖被攔下者當前回合的後續主動移動；回合結束即解除。
	manager._line_counter_movement_blocked_by_unit.erase(unit.get_instance_id())
	_process_timed_statuses_for_turn_end(manager, unit)
	if not _has_timed_status(manager, STATUS_ROOT, unit):
		tick_status_for_unit(manager._root_rounds_by_unit, unit)
	if not _has_timed_status(manager, STATUS_TAUNT, unit):
		tick_status_for_unit(manager._taunt_rounds_by_unit, unit)
	if get_status_rounds(manager._taunt_rounds_by_unit, unit) <= 0:
		manager._taunt_source_by_unit.erase(unit.get_instance_id())
	if not _has_timed_status(manager, STATUS_AP_MAX_PENALTY, unit):
		tick_status_for_unit(manager._ap_max_penalty_rounds_by_unit, unit)
	if get_status_rounds(manager._ap_max_penalty_rounds_by_unit, unit) <= 0:
		manager._ap_max_penalty_by_unit.erase(unit.get_instance_id())

static func tick_damage_transfer_status_for_guardian(manager, guardian) -> void:
	if guardian == null or not is_instance_valid(guardian):
		return
	var guardian_id: int = guardian.get_instance_id()
	if not manager._damage_transfer_rounds_by_guardian.has(guardian_id):
		return
	var next_rounds: int = int(manager._damage_transfer_rounds_by_guardian[guardian_id]) - 1
	if next_rounds <= 0:
		manager._damage_transfer_rounds_by_guardian.erase(guardian_id)
		manager._damage_transfer_target_by_guardian.erase(guardian_id)
		manager._intercept_counter_ready_by_guardian.erase(guardian_id)
	else:
		manager._damage_transfer_rounds_by_guardian[guardian_id] = next_rounds

static func find_guard_oath_guardian_for_target(manager, target) -> Variant:
	if target == null or not is_instance_valid(target):
		return null
	var target_id: int = target.get_instance_id()
	for guardian_id in manager._guard_oath_target_by_guardian.keys():
		if int(manager._guard_oath_target_by_guardian[guardian_id]) != target_id:
			continue
		if int(manager._guard_oath_rounds_by_guardian.get(guardian_id, 0)) <= 0:
			continue
		for unit in manager.all_units:
			if unit != null and is_instance_valid(unit) and unit.is_alive and unit.get_instance_id() == int(guardian_id):
				return unit
	return null

static func consume_guard_oath(manager, guardian) -> void:
	if guardian == null or not is_instance_valid(guardian):
		return
	var guardian_id: int = guardian.get_instance_id()
	manager._guard_oath_target_by_guardian.erase(guardian_id)
	manager._guard_oath_rounds_by_guardian.erase(guardian_id)
	manager._guard_oath_ratio_by_guardian.erase(guardian_id)

static func find_damage_transfer_guardian_for_target(manager, target) -> Variant:
	if target == null or not is_instance_valid(target):
		return null
	var target_id: int = target.get_instance_id()
	for guardian_id in manager._damage_transfer_target_by_guardian.keys():
		if int(manager._damage_transfer_target_by_guardian[guardian_id]) != target_id:
			continue
		if int(manager._damage_transfer_rounds_by_guardian.get(guardian_id, 0)) <= 0:
			continue
		for unit in manager.all_units:
			if unit != null and is_instance_valid(unit) and unit.get_instance_id() == int(guardian_id) and unit.is_alive:
				return unit
	return null

static func clear_all_skill_statuses(manager) -> void:
	manager._timed_statuses_by_id.clear()
	manager._off_balance_rounds_by_unit.clear()
	manager._root_rounds_by_unit.clear()
	manager._frozen_rounds_by_unit.clear()
	manager._taunt_source_by_unit.clear()
	manager._taunt_rounds_by_unit.clear()
	manager._ap_max_penalty_by_unit.clear()
	manager._ap_max_penalty_rounds_by_unit.clear()
	manager._bleed_rounds_by_unit.clear()
	manager._stun_rounds_by_unit.clear()
	manager._burning_rounds_by_unit.clear()
	manager._shocked_rounds_by_unit.clear()
	manager._armor_break_rounds_by_unit.clear()
	manager._guard_rounds_by_unit.clear()
	manager._counter_rounds_by_unit.clear()
	manager._death_ward_rounds_by_unit.clear()
	manager._poison_rounds_by_unit.clear()
	manager._damage_transfer_target_by_guardian.clear()
	manager._damage_transfer_rounds_by_guardian.clear()
	manager._guard_oath_target_by_guardian.clear()
	manager._guard_oath_rounds_by_guardian.clear()
	manager._guard_oath_ratio_by_guardian.clear()
	manager._line_counter_rounds_by_unit.clear()
	manager._line_counter_movement_blocked_by_unit.clear()
	manager._anchor_rounds_by_unit.clear()
	manager._anchor_charges_by_unit.clear()
	manager._anchor_source_by_unit.clear()
	manager._intercept_counter_ready_by_guardian.clear()
	manager._reactive_guard_bonus_percent_by_unit.clear()
	if manager.has_method("_clear_skill_executor_state_all"):
		manager._clear_skill_executor_state_all()

static func clear_unit_statuses(manager, unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var unit_id: int = unit.get_instance_id()
	clear_timed_statuses_related_to_unit(manager, unit)
	manager._off_balance_rounds_by_unit.erase(unit_id)
	if unit.has_method("set_off_balance_indicator"):
		unit.set_off_balance_indicator(false)
	manager._root_rounds_by_unit.erase(unit_id)
	manager._frozen_rounds_by_unit.erase(unit_id)
	manager._taunt_source_by_unit.erase(unit_id)
	manager._taunt_rounds_by_unit.erase(unit_id)
	for taunted_id in manager._taunt_source_by_unit.keys().duplicate():
		if int(manager._taunt_source_by_unit[taunted_id]) == unit_id:
			manager._taunt_source_by_unit.erase(taunted_id)
			manager._taunt_rounds_by_unit.erase(taunted_id)
	manager._ap_max_penalty_by_unit.erase(unit_id)
	manager._ap_max_penalty_rounds_by_unit.erase(unit_id)
	manager._bleed_rounds_by_unit.erase(unit_id)
	manager._stun_rounds_by_unit.erase(unit_id)
	manager._burning_rounds_by_unit.erase(unit_id)
	manager._shocked_rounds_by_unit.erase(unit_id)
	manager._armor_break_rounds_by_unit.erase(unit_id)
	manager._guard_rounds_by_unit.erase(unit_id)
	manager._counter_rounds_by_unit.erase(unit_id)
	manager._death_ward_rounds_by_unit.erase(unit_id)
	manager._poison_rounds_by_unit.erase(unit_id)
	manager._damage_transfer_target_by_guardian.erase(unit_id)
	manager._damage_transfer_rounds_by_guardian.erase(unit_id)
	consume_guard_oath(manager, unit)
	manager._line_counter_rounds_by_unit.erase(unit_id)
	manager._line_counter_movement_blocked_by_unit.erase(unit_id)
	manager._anchor_rounds_by_unit.erase(unit_id)
	manager._anchor_charges_by_unit.erase(unit_id)
	manager._anchor_source_by_unit.erase(unit_id)
	for anchored_id in manager._anchor_source_by_unit.keys().duplicate():
		if int(manager._anchor_source_by_unit[anchored_id]) == unit_id:
			manager._anchor_source_by_unit.erase(anchored_id)
			manager._anchor_rounds_by_unit.erase(anchored_id)
			manager._anchor_charges_by_unit.erase(anchored_id)
	manager._intercept_counter_ready_by_guardian.erase(unit_id)
	manager._reactive_guard_bonus_percent_by_unit.erase(unit_id)
	for guardian_id in manager._damage_transfer_target_by_guardian.keys().duplicate():
		if int(manager._damage_transfer_target_by_guardian[guardian_id]) == unit_id:
			manager._damage_transfer_target_by_guardian.erase(guardian_id)
			manager._damage_transfer_rounds_by_guardian.erase(guardian_id)
			manager._intercept_counter_ready_by_guardian.erase(guardian_id)
			manager._reactive_guard_bonus_percent_by_unit.erase(guardian_id)
	for guardian_id in manager._guard_oath_target_by_guardian.keys().duplicate():
		if int(manager._guard_oath_target_by_guardian[guardian_id]) == unit_id:
			# The guardian may already have left all_units, so clear by id rather
			# than depending on a still-valid node reference.
			manager._guard_oath_target_by_guardian.erase(guardian_id)
			manager._guard_oath_rounds_by_guardian.erase(guardian_id)
			manager._guard_oath_ratio_by_guardian.erase(guardian_id)
	if manager.has_method("_clear_skill_executor_state_for_unit"):
		manager._clear_skill_executor_state_for_unit(unit)

static func clear_timed_statuses_related_to_unit(manager, unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var unit_id: int = unit.get_instance_id()
	for status_id_variant in manager._timed_statuses_by_id.keys().duplicate():
		var status_id: String = String(status_id_variant)
		var records: Dictionary = manager._timed_statuses_by_id.get(status_id, {})
		for target_id_variant in records.keys().duplicate():
			var target_id: int = int(target_id_variant)
			var record: Dictionary = records.get(target_id, {})
			if target_id == unit_id or int(record.get("source_id", 0)) == unit_id:
				_remove_timed_status(manager, status_id, target_id, unit if target_id == unit_id else null)

static func clear_counter_rounds(manager, unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	manager._counter_rounds_by_unit.erase(unit.get_instance_id())

static func add_reactive_guard_bonus(manager, guardian, bonus_percent: int) -> void:
	if guardian == null or not is_instance_valid(guardian):
		return
	if bonus_percent <= 0:
		return
	var guardian_id: int = guardian.get_instance_id()
	var current_bonus: int = int(manager._reactive_guard_bonus_percent_by_unit.get(guardian_id, 0))
	manager._reactive_guard_bonus_percent_by_unit[guardian_id] = current_bonus + bonus_percent

static func get_reactive_guard_bonus_percent(manager, unit) -> int:
	if unit == null or not is_instance_valid(unit):
		return 0
	return int(manager._reactive_guard_bonus_percent_by_unit.get(unit.get_instance_id(), 0))

static func consume_reactive_guard_bonus(manager, unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	manager._reactive_guard_bonus_percent_by_unit.erase(unit.get_instance_id())
