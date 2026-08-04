extends RefCounted

const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")

static func _grid(manager):
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid

const SKILL_CLERIC_GUIDING_LIFT := "skill.cleric_guiding_lift.name"
const SKILL_CLERIC_VOW_OF_INTERCEPT := "skill.cleric_vow_of_intercept.name"
const SKILL_CLERIC_LAST_LIGHT := "skill.cleric_last_light.name"

static func execute(manager, caster, skill, target_cell: Vector2i) -> bool:
	if _is_skill_key(skill, SKILL_CLERIC_GUIDING_LIFT):
		await _execute_guiding_lift(manager, caster, skill, target_cell)
		return true
	if _is_skill_key(skill, SKILL_CLERIC_VOW_OF_INTERCEPT):
		await _execute_vow_of_intercept(manager, caster, skill, target_cell)
		return true
	if _is_skill_key(skill, SKILL_CLERIC_LAST_LIGHT):
		await _execute_last_light(manager, caster, skill, target_cell)
		return true
	return false

static func process_post_hit(_manager, _caster, _skill, _target) -> void:
	return

static func filter_targetable_cells(_manager, _caster, _skill, cells: Array) -> Array:
	return cells

static func advance_round(_manager) -> void:
	return

static func clear_all_state(_manager) -> void:
	return

static func clear_unit_state(_manager, _unit) -> void:
	return

static func execute_pre_damage(_manager, _caster, _skill, _target_cell: Vector2i, _affected_cells: Array) -> void:
	return

static func _execute_vow_of_intercept(manager, caster, skill, target_cell: Vector2i) -> void:
	var target = _grid(manager).get_unit_on_cell(target_cell)
	if not _is_valid_ally_target(caster, target):
		return
	if target == caster:
		return
	manager._damage_transfer_target_by_guardian[caster.get_instance_id()] = target.get_instance_id()
	StatusSystem.apply_status_rounds(manager._damage_transfer_rounds_by_guardian, caster, 1)
	StatusSystem.apply_status_rounds(manager._guard_rounds_by_unit, target, 1)
	manager._intercept_counter_ready_by_guardian[caster.get_instance_id()] = true
	target.show_status_text(GameText.text("battle.status.link", "Linked"), Color(0.75, 0.92, 1.0, 1.0))
	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [target_cell])
	await manager.get_tree().create_timer(0.2).timeout

static func _execute_guiding_lift(manager, caster, skill, target_cell: Vector2i) -> void:
	var target = _grid(manager).get_unit_on_cell(target_cell)
	if not _is_valid_ally_target(caster, target):
		return
	if target == caster:
		return
	var heal_amt := int(skill.base_damage + caster.data.get_effective_attack() * float(skill.damage_multiplier))
	target.heal(heal_amt)
	var origin_cell: Vector2i = target.grid_pos
	var destination := _find_adjacent_rescue_cell(manager, caster, target)
	var affected_cells: Array = [origin_cell]
	if destination != Vector2i(-1, -1) and destination != origin_cell:
		_grid(manager).set_unit_on_cell(origin_cell, null)
		_grid(manager).set_unit_on_cell(destination, target)
		await target.move_to_cell(destination, _grid(manager).cell_to_world(destination), _grid(manager).get_cell_height(destination))
		_grid(manager).set_temporary_block(origin_cell, 1)
		affected_cells.append(destination)
		await manager._apply_surface_on_enter_effects(target, false)
	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, affected_cells)
	await manager.get_tree().create_timer(0.2).timeout

static func _execute_last_light(manager, caster, skill, target_cell: Vector2i) -> void:
	var target = _grid(manager).get_unit_on_cell(target_cell)
	if not _is_valid_ally_target(caster, target):
		return
	if target == caster:
		return
	var heal_amt := int(skill.base_damage + caster.data.get_effective_attack() * float(skill.damage_multiplier))
	target.heal(heal_amt)
	StatusSystem.apply_status_rounds(manager._death_ward_rounds_by_unit, target, 1)
	target.show_status_text(GameText.text("skill.tag.death_ward", "Death Ward"), Color(1.0, 0.96, 0.65, 1.0))
	var origin_cell: Vector2i = target.grid_pos
	var destination := _find_adjacent_rescue_cell(manager, caster, target)
	var affected_cells: Array = [origin_cell]
	if destination != Vector2i(-1, -1) and destination != origin_cell:
		_grid(manager).set_unit_on_cell(origin_cell, null)
		_grid(manager).set_unit_on_cell(destination, target)
		await target.move_to_cell(destination, _grid(manager).cell_to_world(destination), _grid(manager).get_cell_height(destination))
		affected_cells.append(destination)
		await manager._apply_surface_on_enter_effects(target, false)
	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, affected_cells)
	await manager.get_tree().create_timer(0.2).timeout

static func _find_adjacent_rescue_cell(manager, caster, target) -> Vector2i:
	for cell in _grid(manager).get_cells_in_range_8(caster.grid_pos, 1, 1):
		if cell == target.grid_pos:
			return cell
		if not _grid(manager).is_valid_cell(cell):
			continue
		if _grid(manager).is_obstacle_cell(cell):
			continue
		if _grid(manager).is_temporary_blocked(cell):
			continue
		if _grid(manager).get_unit_on_cell(cell) != null:
			continue
		return cell
	return Vector2i(-1, -1)

static func _is_valid_ally_target(caster, target) -> bool:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return false
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return false
	if caster.data == null or target.data == null:
		return false
	return caster.data.team == target.data.team

static func _is_skill_key(skill, key: String) -> bool:
	if skill == null:
		return false
	return String(skill.skill_name_key) == key
