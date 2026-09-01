extends RefCounted

const RogueSkillLogic = preload("res://scripts/battle/skills/RogueSkillLogic.gd")
const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const WarriorSkillLogic = preload("res://scripts/battle/skills/WarriorSkillLogic.gd")
const EnemyTraitSystem = preload("res://scripts/battle/enemies/EnemyTraitSystem.gd")

const BLESSED_WATER_BY_CELL_KEY := "blessed_water_by_cell"
const BLESSED_WATER_USED_BY_UNIT_KEY := "blessed_water_used_by_unit"

static func _grid(manager):
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid


## Shared query for skills and status systems.  Keeping this here prevents
## individual rogue modules from depending on a specific grid implementation.
static func is_steam_cell(manager, cell: Vector2i) -> bool:
	if manager == null:
		return false
	var grid = _grid(manager)
	if grid == null or not grid.has_method("get_cell_surface_id"):
		return false
	if grid.has_method("is_valid_cell") and not grid.is_valid_cell(cell):
		return false
	return String(grid.get_cell_surface_id(cell)) == "steam"


static func is_unit_in_steam(manager, unit) -> bool:
	return unit != null and is_instance_valid(unit) and unit.is_alive \
		and is_steam_cell(manager, unit.grid_pos)

static func register_blessed_water(manager, cell: Vector2i, owner_team: int, heal_amount: int) -> void:
	if manager == null:
		return
	var entries := _runtime_dictionary(manager, BLESSED_WATER_BY_CELL_KEY)
	entries[cell] = {"owner_team": owner_team, "heal_amount": maxi(1, heal_amount)}

static func clear_blessed_water_cell(manager, cell: Vector2i) -> void:
	if manager == null:
		return
	_runtime_dictionary(manager, BLESSED_WATER_BY_CELL_KEY).erase(cell)

static func prune_blessed_water_metadata(manager) -> void:
	if manager == null:
		return
	var entries := _runtime_dictionary(manager, BLESSED_WATER_BY_CELL_KEY)
	for cell_variant in entries.keys().duplicate():
		var cell: Vector2i = cell_variant
		if _grid(manager).get_cell_surface_id(cell) != "water":
			entries.erase(cell)

static func reset_blessed_water_recovery_for_turn(manager, unit) -> void:
	if manager == null or unit == null or not is_instance_valid(unit):
		return
	_runtime_dictionary(manager, BLESSED_WATER_USED_BY_UNIT_KEY).erase(unit.get_instance_id())

static func is_blessed_water_for_unit(manager, cell: Vector2i, unit) -> bool:
	if manager == null or unit == null or not is_instance_valid(unit) or unit.data == null:
		return false
	if _grid(manager).get_cell_surface_id(cell) != "water":
		return false
	var payload: Dictionary = _runtime_dictionary(manager, BLESSED_WATER_BY_CELL_KEY).get(cell, {})
	return not payload.is_empty() and int(payload.get("owner_team", -1)) == int(unit.data.team)

## Returns the contiguous Blessed Water component selected by a skill.  The
## ownership check makes overlapping teams' water zones unambiguous.
static func get_connected_blessed_water_cells(manager, origin_cell: Vector2i, owner_team: int, max_cells: int = 12) -> Array:
	if manager == null:
		return []
	var grid = _grid(manager)
	if grid == null or not grid.has_method("get_neighbors") or not grid.is_valid_cell(origin_cell):
		return []
	if grid.get_cell_surface_id(origin_cell) != "water":
		return []
	var entries := _runtime_dictionary(manager, BLESSED_WATER_BY_CELL_KEY)
	var origin_payload: Dictionary = entries.get(origin_cell, {})
	if origin_payload.is_empty() or int(origin_payload.get("owner_team", -1)) != owner_team:
		return []
	var result: Array = []
	var visited: Dictionary = {origin_cell: true}
	var pending: Array = [origin_cell]
	while not pending.is_empty() and result.size() < maxi(1, max_cells):
		var cell: Vector2i = pending.pop_front()
		var payload: Dictionary = entries.get(cell, {})
		if grid.get_cell_surface_id(cell) != "water" or payload.is_empty() or int(payload.get("owner_team", -1)) != owner_team:
			continue
		result.append(cell)
		for neighbor_variant in grid.get_neighbors(cell):
			var neighbor: Vector2i = neighbor_variant
			if visited.has(neighbor) or not grid.is_valid_cell(neighbor):
				continue
			visited[neighbor] = true
			pending.append(neighbor)
	return result

static func _try_apply_blessed_water_recovery(manager, unit) -> void:
	if not is_blessed_water_for_unit(manager, unit.grid_pos, unit):
		return
	var used := _runtime_dictionary(manager, BLESSED_WATER_USED_BY_UNIT_KEY)
	var unit_id: int = unit.get_instance_id()
	if used.has(unit_id):
		return
	var payload: Dictionary = _runtime_dictionary(manager, BLESSED_WATER_BY_CELL_KEY).get(unit.grid_pos, {})
	var amount := maxi(1, int(payload.get("heal_amount", 1)))
	used[unit_id] = true
	unit.heal(amount)
	unit.show_status_text(GameText.text("battle.status.blessed_water", "Blessed Water"), Color(0.55, 0.9, 1.0, 1.0))

static func _runtime_dictionary(manager, key: String) -> Dictionary:
	if not manager._skill_runtime_context.has(key) or typeof(manager._skill_runtime_context.get(key)) != TYPE_DICTIONARY:
		manager._skill_runtime_context[key] = {}
	return manager._skill_runtime_context[key] as Dictionary

# ═══════════════════════════════════════════════════════════════
#  移動並逐格檢查地表效果
# ═══════════════════════════════════════════════════════════════

static func move_unit_with_surface_checks(manager, unit, path: Array) -> void:
	if not is_instance_valid(unit) or not unit.is_alive:
		return
	if manager._line_counter_movement_blocked_by_unit.has(unit.get_instance_id()):
		return
	if StatusSystem.get_status_rounds(manager._root_rounds_by_unit, unit) > 0:
		return
	var prev_cell = unit.grid_pos
	for i in range(path.size()):
		var step: Vector2i = path[i]
		if await WarriorSkillLogic.try_intercept_line_departure(manager, unit, prev_cell, step):
			return
		var is_last_step: bool = i == path.size() - 1
		var step_occupant = _grid(manager).get_unit_on_cell(step)
		var passing_through_ally = step_occupant != null and step_occupant != unit and step_occupant.data != null and unit.data != null and step_occupant.data.team == unit.data.team and not is_last_step

		var step_buffer_cost = _grid(manager).get_step_buffer_cost(prev_cell, step)
		if not unit.consume_movement(step_buffer_cost):
			return
		if _grid(manager).get_unit_on_cell(prev_cell) == unit:
			_grid(manager).set_unit_on_cell(prev_cell, null)
		await unit.move_to_cell(step, _grid(manager).cell_to_world(step), _grid(manager).get_cell_height(step))
		if not is_instance_valid(unit) or not unit.is_alive:
			return
		if not passing_through_ally:
			_grid(manager).set_unit_on_cell(step, unit)
		if passing_through_ally:
			prev_cell = step
			continue
		if await manager._try_trigger_seismic_guard_on_enter(unit):
			if not is_instance_valid(unit) or not unit.is_alive:
				return
			if unit.current_ap <= 0:
				return
		if await check_oil_slip_interrupt(manager, unit):
			return
		if await apply_surface_on_enter_effects(manager, unit, true):
			return
		if not is_instance_valid(unit) or not unit.is_alive:
			return
		prev_cell = step

# ═══════════════════════════════════════════════════════════════
#  地表進入效果
# ═══════════════════════════════════════════════════════════════

static func check_oil_slip_interrupt(manager, unit) -> bool:
	if not is_instance_valid(unit) or not unit.is_alive:
		return false
	var surface_data = _grid(manager).get_cell_surface_data(unit.grid_pos)
	if surface_data == null:
		return false
	if surface_data.surface_id != "oil":
		return false
	if surface_data.slip_chance <= 0.0:
		return false
	if randf() >= surface_data.slip_chance:
		return false
	unit.show_status_text(GameText.text("battle.status.slip", "Slip"), Color(0.98, 0.92, 0.42, 1.0))
	await unit.apply_slip_effect(1)
	return true

static func apply_fire_dot_if_needed(manager, unit) -> void:
	if not is_instance_valid(unit) or not unit.is_alive:
		return
	var surface_data = _grid(manager).get_cell_surface_data(unit.grid_pos)
	if surface_data == null:
		return
	if surface_data.surface_id != "fire":
		return
	if surface_data.step_damage <= 0:
		return
	await _apply_surface_damage_to_unit(manager, unit, surface_data)

static func apply_surface_turn_start_effects(manager, unit) -> bool:
	if not is_instance_valid(unit) or not unit.is_alive:
		return true
	var surface_data = _grid(manager).get_cell_surface_data(unit.grid_pos)
	if surface_data == null:
		return false
	if surface_data.surface_id in ["water", "electrified_water"]:
		_apply_wet_from_surface(unit)
	if surface_data.surface_id != "electrified_water":
		return false
	if surface_data.step_damage > 0:
		if await _apply_surface_damage_to_unit(manager, unit, surface_data):
			return true
	if surface_data.paralysis_chance > 0.0 and randf() < surface_data.paralysis_chance:
		unit.apply_paralysis(1)
	return false

static func apply_surface_on_enter_effects(manager, unit, stop_on_ap_depleted: bool = false) -> bool:
	if not is_instance_valid(unit) or not unit.is_alive:
		return true
	if await RogueSkillLogic.on_unit_enter_cell(manager, unit):
		return true
	var surface_data = _grid(manager).get_cell_surface_data(unit.grid_pos)
	if surface_data == null:
		return false
	_try_apply_blessed_water_recovery(manager, unit)
	if surface_data.surface_id in ["water", "electrified_water"]:
		_apply_wet_from_surface(unit)
	if surface_data.surface_id == "holy" and not _is_holy_surface_hostile_to_unit(manager, unit):
		StatusSystem.apply_status_rounds(manager._guard_rounds_by_unit, unit, 1)
		unit.show_status_text(GameText.text("battle.status.guard", "Guard"), Color(0.62, 0.87, 1.0, 1.0))

	if surface_data.step_damage > 0:
		var apply_step_damage := true
		if surface_data.surface_id == "holy":
			apply_step_damage = _is_holy_surface_hostile_to_unit(manager, unit)
		if apply_step_damage:
			if await _apply_surface_damage_to_unit(manager, unit, surface_data):
				return true

	if surface_data.surface_id == "electrified_water" and surface_data.paralysis_chance > 0.0:
		if randf() < surface_data.paralysis_chance:
			var ap_depleted = unit.apply_paralysis(1)
			if stop_on_ap_depleted and ap_depleted:
				return true
	if surface_data.surface_id == "electrified_water" and _grid(manager).has_method("is_electrified_water_overloaded") \
			and _grid(manager).is_electrified_water_overloaded(unit.grid_pos):
		var overload_ap_depleted = unit.apply_paralysis(1)
		if stop_on_ap_depleted and overload_ap_depleted:
			return true

	return false

static func _apply_wet_from_surface(unit) -> void:
	if unit == null or not is_instance_valid(unit) or not unit.has_method("apply_wet"):
		return
	if EnemyTraitSystem.wet_suppresses_affinity(unit):
		unit.apply_wet(3, "battle.status.doused", "Doused")
	else:
		unit.apply_wet(3)

## Surface damage bypasses armor by design, but still respects explicit
## creature affinities and weaknesses through the same deterministic relation.
## Returns true when the unit died.
static func _apply_surface_damage_to_unit(manager, unit, surface_data) -> bool:
	if unit == null or not is_instance_valid(unit) or not unit.is_alive or surface_data == null:
		return true
	var trait_result := EnemyTraitSystem.evaluate_surface_damage(unit, int(surface_data.step_damage), String(surface_data.surface_id))
	var relation := String(trait_result.get("relation", EnemyTraitSystem.RELATION_NORMAL))
	if relation != EnemyTraitSystem.RELATION_NORMAL:
		EnemyTraitSystem.show_relation(unit, relation)
	var damage := int(trait_result.get("damage", surface_data.step_damage))
	if damage <= 0:
		return false
	var damage_color = Color(surface_data.tint.r, surface_data.tint.g, surface_data.tint.b, 1.0)
	unit.apply_surface_damage(damage, damage_color)
	await manager.get_tree().create_timer(0.1).timeout
	return not is_instance_valid(unit) or not unit.is_alive

static func _is_holy_surface_hostile_to_unit(manager, unit) -> bool:
	if unit == null or not is_instance_valid(unit) or unit.data == null:
		return false
	var owner_team := _get_holy_surface_owner_team(manager, unit.grid_pos)
	if owner_team == -1:
		return false
	return int(unit.data.team) != owner_team

static func _get_holy_surface_owner_team(manager, cell: Vector2i) -> int:
	if manager == null or not manager._skill_runtime_context.has("holy_surface_owner_by_cell"):
		return -1
	var owners = manager._skill_runtime_context.get("holy_surface_owner_by_cell", {})
	if typeof(owners) != TYPE_DICTIONARY:
		return -1
	if _grid(manager).get_cell_surface_id(cell) != "holy":
		return -1
	return int(owners.get(cell, -1))

# ═══════════════════════════════════════════════════════════════
#  地表轉換效果
# ═══════════════════════════════════════════════════════════════

static func apply_surface_effect(manager, skill, cell: Vector2i, override_surface: String = "") -> void:
	var target_surface = override_surface if not override_surface.is_empty() else skill.surface_effect
	if target_surface.is_empty():
		return

	var current_surface_id = _grid(manager).get_cell_surface_id(cell)
	var reacted_surface = resolve_surface_reaction(current_surface_id, target_surface)
	if not reacted_surface.is_empty():
		clear_blessed_water_cell(manager, cell)
		_grid(manager).set_cell_surface(cell, reacted_surface)
		_grid(manager).draw_base_map()
		return

	if skill.damage_type == SkillData.DamageType.FIRE:
		if current_surface_id == "oil":
			ignite_connected_oils(manager, cell)
			_grid(manager).draw_base_map()
		elif current_surface_id == "water" or current_surface_id == "electrified_water":
			clear_blessed_water_cell(manager, cell)
			_grid(manager).set_cell_surface(cell, "steam")
			_grid(manager).draw_base_map()
		return

	_grid(manager).set_cell_surface(cell, target_surface)
	_grid(manager).draw_base_map()

static func resolve_surface_reaction(current_surface_id: String, incoming_surface_id: String) -> String:
	if incoming_surface_id == "":
		return ""
	var current_is_water = current_surface_id == "water" or current_surface_id == "electrified_water"
	var incoming_is_water = incoming_surface_id == "water" or incoming_surface_id == "electrified_water"
	if (current_surface_id == "fire" and incoming_is_water) or (incoming_surface_id == "fire" and current_is_water):
		return "steam"
	if (current_surface_id == "fire" and incoming_surface_id == "ice") or (current_surface_id == "ice" and incoming_surface_id == "fire"):
		return "water"
	return ""

static func ignite_connected_oils(manager, origin_cell: Vector2i, _caster = null) -> Array:
	var connected_oils = _grid(manager).find_connected_surfaces(origin_cell, "oil")
	if connected_oils.is_empty():
		return []
	_grid(manager).convert_surfaces(connected_oils, "oil", "fire")
	return connected_oils


## Newly created oil also ignites when its connected patch touches an existing
## fire surface. This keeps oil + fire reactions symmetric regardless of
## whether the fire or the oil was created second.
static func ignite_oils_touching_fire(manager, oil_cells: Array) -> Array:
	var grid = _grid(manager)
	if grid == null:
		return []
	var processed_oils: Dictionary = {}
	var ignited_oils: Array = []
	for cell_variant in oil_cells:
		var cell: Vector2i = cell_variant
		if processed_oils.has(cell) or grid.get_cell_surface_id(cell) != "oil":
			continue
		var oil_patch: Array = grid.find_connected_surfaces(cell, "oil")
		for oil_cell_variant in oil_patch:
			processed_oils[oil_cell_variant] = true
		var touches_fire := false
		for oil_cell_variant in oil_patch:
			var oil_cell: Vector2i = oil_cell_variant
			var adjacent_cells: Array = grid.get_cells_in_range(oil_cell, 1, 1)
			for adjacent_cell_variant in adjacent_cells:
				if grid.get_cell_surface_id(adjacent_cell_variant) == "fire":
					touches_fire = true
					break
			if touches_fire:
				break
		if not touches_fire:
			continue
		grid.convert_surfaces(oil_patch, "oil", "fire")
		ignited_oils.append_array(oil_patch)
	return ignited_oils

static func electrify_connected_waters(manager, cells: Array, max_cells_per_block: int = 12, duration_rounds: int = 2) -> bool:
	var processed: Dictionary = {}
	var changed_any := false
	for cell in cells:
		if processed.has(cell):
			continue
		if _grid(manager).get_cell_surface_id(cell) != "water":
			continue

		var connected_waters = _grid(manager).find_connected_surfaces(cell, "water")
		if connected_waters.is_empty():
			continue
		var capped_waters: Array = []
		for water_cell in connected_waters:
			if max_cells_per_block > 0 and capped_waters.size() >= max_cells_per_block:
				break
			capped_waters.append(water_cell)

		for water_cell in capped_waters:
			processed[water_cell] = true
		for water_cell in capped_waters:
			clear_blessed_water_cell(manager, water_cell)
			_grid(manager).set_cell_surface(water_cell, "electrified_water", false, duration_rounds)
		changed_any = true

	return changed_any

static func freeze_connected_waters(manager, cells: Array, max_additional_cells: int = 4, duration_rounds: int = 2) -> bool:
	var processed: Dictionary = {}
	var changed_any := false
	var max_cells_per_block := maxi(1, max_additional_cells + 1)
	for cell in cells:
		if processed.has(cell) or _grid(manager).get_cell_surface_id(cell) != "water":
			continue
		var connected_waters = _grid(manager).find_connected_surfaces(cell, "water")
		var frozen_cells: Array = []
		for water_cell in connected_waters:
			if frozen_cells.size() >= max_cells_per_block:
				break
			frozen_cells.append(water_cell)
			processed[water_cell] = true
		for water_cell in frozen_cells:
			clear_blessed_water_cell(manager, water_cell)
			_grid(manager).set_cell_surface(water_cell, "ice", false, duration_rounds, "water")
		changed_any = changed_any or not frozen_cells.is_empty()
	if changed_any:
		_grid(manager).draw_base_map()
	return changed_any

static func overload_connected_electrified_waters(manager, cells: Array, duration_rounds: int = 1) -> bool:
	var processed: Dictionary = {}
	var changed_any := false
	var grid = _grid(manager)
	for cell in cells:
		if processed.has(cell) or grid.get_cell_surface_id(cell) != "electrified_water":
			continue
		var connected_waters: Array = grid.find_connected_surfaces(cell, "electrified_water")
		for water_cell in connected_waters:
			processed[water_cell] = true
			# Refresh only the existing component.  No normal-water conversion means no spread.
			grid.set_cell_surface(water_cell, "electrified_water", false, duration_rounds)
			if grid.has_method("set_electrified_water_overload"):
				grid.set_electrified_water_overload(water_cell, duration_rounds)
			changed_any = true
	if changed_any:
		grid.draw_base_map()
	return changed_any

static func process_fire_skill_surfaces(manager, skill, affected_cells: Array, caster = null) -> Dictionary:
	var result := {
		"ignited_oil_cells": [],
		"steamed_cells": [],
	}
	if skill.damage_type != SkillData.DamageType.FIRE:
		return result
	var oil_blocks_processed: Dictionary = {}
	var steam_changed := false
	for cell in affected_cells:
		var current_surface_id: String = _grid(manager).get_cell_surface_id(cell)
		if current_surface_id == "oil" and not oil_blocks_processed.has(cell):
			var connected_oils: Array = ignite_connected_oils(manager, cell, caster)
			for oil_cell in connected_oils:
				oil_blocks_processed[oil_cell] = true
				(result["ignited_oil_cells"] as Array).append(oil_cell)
		elif current_surface_id == "water" or current_surface_id == "electrified_water":
			clear_blessed_water_cell(manager, cell)
			_grid(manager).set_cell_surface(cell, "steam")
			(result["steamed_cells"] as Array).append(cell)
			steam_changed = true
		elif current_surface_id == "ice":
			_grid(manager).set_cell_surface(cell, "water", false)
			steam_changed = true
	if not oil_blocks_processed.is_empty() or steam_changed:
		_grid(manager).draw_base_map()
	return result
