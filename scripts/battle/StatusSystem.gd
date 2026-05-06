extends RefCounted

static func apply_status_rounds(status_map: Dictionary, unit, rounds: int) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var unit_id: int = unit.get_instance_id()
	status_map[unit_id] = maxi(int(status_map.get(unit_id, 0)), rounds)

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
	if get_status_rounds(manager._off_balance_rounds_by_unit, unit) > 0:
		var old_ap: int = unit.current_ap
		unit.current_ap = max(0, unit.current_ap - 1)
		manager.EventBus.unit_ap_changed.emit(unit, old_ap, unit.current_ap)
		if unit.has_method("show_status_text"):
			unit.show_status_text(GameText.text("battle.status.off_balance", "Off Balance"), Color(1.0, 0.82, 0.5, 1.0))

	tick_status_for_unit(manager._off_balance_rounds_by_unit, unit)
	tick_status_for_unit(manager._root_rounds_by_unit, unit)
	tick_status_for_unit(manager._bleed_rounds_by_unit, unit)
	tick_status_for_unit(manager._stun_rounds_by_unit, unit)
	tick_status_for_unit(manager._burning_rounds_by_unit, unit)
	tick_status_for_unit(manager._shocked_rounds_by_unit, unit)
	tick_status_for_unit(manager._armor_break_rounds_by_unit, unit)
	tick_status_for_unit(manager._guard_rounds_by_unit, unit)
	tick_status_for_unit(manager._counter_rounds_by_unit, unit)
	tick_status_for_unit(manager._death_ward_rounds_by_unit, unit)
	tick_status_for_unit(manager._poison_rounds_by_unit, unit)
	tick_damage_transfer_status_for_guardian(manager, unit)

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
	manager._off_balance_rounds_by_unit.clear()
	manager._root_rounds_by_unit.clear()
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
	manager._intercept_counter_ready_by_guardian.clear()
	manager._reactive_guard_bonus_percent_by_unit.clear()
	if manager.has_method("_clear_skill_executor_state_all"):
		manager._clear_skill_executor_state_all()

static func clear_unit_statuses(manager, unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var unit_id: int = unit.get_instance_id()
	manager._off_balance_rounds_by_unit.erase(unit_id)
	manager._root_rounds_by_unit.erase(unit_id)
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
	manager._intercept_counter_ready_by_guardian.erase(unit_id)
	manager._reactive_guard_bonus_percent_by_unit.erase(unit_id)
	for guardian_id in manager._damage_transfer_target_by_guardian.keys().duplicate():
		if int(manager._damage_transfer_target_by_guardian[guardian_id]) == unit_id:
			manager._damage_transfer_target_by_guardian.erase(guardian_id)
			manager._damage_transfer_rounds_by_guardian.erase(guardian_id)
			manager._intercept_counter_ready_by_guardian.erase(guardian_id)
			manager._reactive_guard_bonus_percent_by_unit.erase(guardian_id)
	if manager.has_method("_clear_skill_executor_state_for_unit"):
		manager._clear_skill_executor_state_for_unit(unit)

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