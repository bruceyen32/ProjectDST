## StealthSystem.gd -- shared battle stealth rules.
##
## Stealth is stored by the battle manager so it never leaks between battles.
## It prevents hostile single-target actions, but deliberately does not alter
## occupied cells; area effects and surfaces therefore continue to hit.

extends RefCounted

static func apply_stealth(manager, unit, preserve_next_attack: bool = false) -> bool:
	if not _is_living_unit(unit):
		return false
	if not _has_state_store(manager):
		return false
	var states: Dictionary = _get_states(manager)
	var unit_id: int = unit.get_instance_id()
	var previous: Dictionary = _get_state(states, unit_id)
	states[unit_id] = {
		# Reapplying ordinary stealth must not erase the stronger steam version.
		"preserve_next_attack": preserve_next_attack or bool(previous.get("preserve_next_attack", false)),
		"attack_exemption_active": bool(previous.get("attack_exemption_active", false)),
	}
	if unit.has_method("set_stealth_indicator"):
		unit.set_stealth_indicator(true)
	return true


static func remove_stealth(manager, unit) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	if not _has_state_store(manager):
		return false
	var states: Dictionary = _get_states(manager)
	var unit_id: int = unit.get_instance_id()
	var removed: bool = states.has(unit_id)
	states.erase(unit_id)
	if unit.has_method("set_stealth_indicator"):
		unit.set_stealth_indicator(false)
	return removed


static func is_stealthed(manager, unit) -> bool:
	if not _is_living_unit(unit):
		return false
	if not _has_state_store(manager):
		return false
	var states: Dictionary = _get_states(manager)
	return states.has(unit.get_instance_id())


## Returns false only when observer and target are hostile and target is hidden.
## Friendly/self targeting remains legal so stealth does not block support skills.
static func can_hostile_single_target(manager, observer, target) -> bool:
	if not _is_living_unit(observer) or not _is_living_unit(target):
		return false
	if observer.data == null or target.data == null:
		return false
	if int(observer.data.team) == int(target.data.team):
		return true
	return not is_stealthed(manager, target)


## Called for the first successful hit of an active attack.  Steam-enhanced
## stealth can preserve one whole attack action, including all of its multi-hits.
static func consume_stealth_on_attack(manager, unit) -> bool:
	if not is_stealthed(manager, unit):
		return false
	var states: Dictionary = _get_states(manager)
	var unit_id: int = unit.get_instance_id()
	var state: Dictionary = _get_state(states, unit_id)
	if bool(state.get("attack_exemption_active", false)):
		return false
	if bool(state.get("preserve_next_attack", false)):
		state["preserve_next_attack"] = false
		state["attack_exemption_active"] = true
		states[unit_id] = state
		return false
	return remove_stealth(manager, unit)


## Ends the multi-hit action scope without removing stealth.  If the action used
## a preserve charge, the following active attack will once again break stealth.
static func finish_active_attack(manager, unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	if not _has_state_store(manager):
		return
	var states: Dictionary = _get_states(manager)
	var unit_id: int = unit.get_instance_id()
	if not states.has(unit_id):
		return
	var state: Dictionary = _get_state(states, unit_id)
	state["attack_exemption_active"] = false
	states[unit_id] = state


static func clear_unit(manager, unit) -> void:
	remove_stealth(manager, unit)


static func clear_all(manager) -> void:
	if not _has_state_store(manager):
		return
	var states: Dictionary = _get_states(manager)
	if manager != null and "all_units" in manager:
		for unit in manager.all_units:
			if unit != null and is_instance_valid(unit) and unit.has_method("set_stealth_indicator"):
				unit.set_stealth_indicator(false)
	states.clear()


static func _has_state_store(manager) -> bool:
	return manager != null and "_rogue_stealth_units" in manager \
		and typeof(manager._rogue_stealth_units) == TYPE_DICTIONARY


static func _get_states(manager) -> Dictionary:
	if not _has_state_store(manager):
		return {}
	return manager._rogue_stealth_units as Dictionary


static func _get_state(states: Dictionary, unit_id: int) -> Dictionary:
	var stored: Variant = states.get(unit_id, {})
	if typeof(stored) == TYPE_DICTIONARY:
		return (stored as Dictionary).duplicate()
	# Compatibility with the early boolean marker used by ReserveApModule.
	return {}


static func _is_living_unit(unit) -> bool:
	return unit != null and is_instance_valid(unit) and unit.is_alive
