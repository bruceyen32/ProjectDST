extends RefCounted

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const GameText = preload("res://scripts/localization/GameText.gd")
const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const TargetingSystem = preload("res://scripts/battle/TargetingSystem.gd")
const BattleTuningCsvLoader = preload("res://scripts/battle/BattleTuningCsvLoader.gd")

static func _grid(manager):
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid

const SKILL_ROGUE_HOOK_PULL := "skill.rogue_hook_pull.name"
const SKILL_ROGUE_SHADOW_STAB := "skill.rogue_shadow_stab.name"
const SKILL_ROGUE_POISON_EDGE := "skill.rogue_poison_edge.name"
const SKILL_ROGUE_OIL_SKATE := "skill.rogue_oil_skate.name"
const SKILL_ROGUE_CHAIN_DRAG := "skill.rogue_chain_drag.name"
const SKILL_ROGUE_SHADOW_EXCHANGE := "skill.rogue_shadow_exchange.name"
const SKILL_ROGUE_PREDATOR_ARC := "skill.rogue_predator_arc.name"
const SKILL_ROGUE_NIGHT_HARVEST := "skill.rogue_night_harvest.name"
const SKILL_ROGUE_WIRE_TRIP := "skill.rogue_wire_trip.name"

const OIL_SKATE_RANGE := 3
const CHAIN_DRAG_PULL_FORCE := -4
const SHADOW_STAB_BACKSTAB_ATTACK_MULTIPLIER := 0.5
const SHADOW_STAB_EXECUTE_THRESHOLD := 0.25
const PREDATOR_ARC_REAP_ATTACK_MULTIPLIER := 0.6
const WIRE_TRIP_DURATION_ROUNDS := 2
const WIRE_TRIP_ROOT_ROUNDS := 1
const WIRE_TRIP_BLOCK_ROUNDS := 1

static func execute(manager, caster, skill, target_cell: Vector2i) -> bool:
	if _is_skill_key(skill, SKILL_ROGUE_HOOK_PULL):
		await _execute_hook_pull(manager, caster, skill, target_cell)
		return true
	if _is_skill_key(skill, SKILL_ROGUE_POISON_EDGE):
		await _execute_poison_edge(manager, caster, skill)
		return true
	if _is_skill_key(skill, SKILL_ROGUE_OIL_SKATE):
		await _execute_oil_skate(manager, caster, skill, target_cell)
		return true
	if _is_skill_key(skill, SKILL_ROGUE_CHAIN_DRAG):
		await _execute_chain_drag(manager, caster, skill, target_cell)
		return true
	if _is_skill_key(skill, SKILL_ROGUE_SHADOW_EXCHANGE):
		await _execute_shadow_exchange(manager, caster, skill, target_cell)
		return true
	if _is_skill_key(skill, SKILL_ROGUE_WIRE_TRIP):
		await _execute_wire_trip(manager, caster, skill, target_cell)
		return true
	return false

static func on_unit_enter_cell(manager, unit) -> bool:
	if manager == null or unit == null or not is_instance_valid(unit) or not unit.is_alive:
		return false
	var payload: Dictionary = manager._wire_trip_markers.get(unit.grid_pos, {}) as Dictionary
	if payload.is_empty():
		return false
	if unit.data == null:
		return false
	var trap_team := int(payload.get("caster_team", -1))
	if trap_team == int(unit.data.team):
		return false
	_apply_wire_trip_trigger(manager, unit, payload)
	return true

static func advance_round(manager) -> void:
	if manager == null:
		return
	for uid_variant in manager._rogue_poison_edge_rounds_by_unit.keys().duplicate():
		var uid: int = int(uid_variant)
		var rounds_left: int = int(manager._rogue_poison_edge_rounds_by_unit.get(uid, 0)) - 1
		if rounds_left > 0:
			manager._rogue_poison_edge_rounds_by_unit[uid] = rounds_left
		else:
			manager._rogue_poison_edge_rounds_by_unit.erase(uid)

	if manager._wire_trip_markers.is_empty():
		return
	for cell_variant in manager._wire_trip_markers.keys().duplicate():
		var cell: Vector2i = cell_variant
		if not manager._wire_trip_markers.has(cell):
			continue
		var payload: Dictionary = (manager._wire_trip_markers[cell] as Dictionary).duplicate(true)
		var trap_id := String(payload.get("trap_id", "")).strip_edges()
		if trap_id == "":
			manager._wire_trip_markers.erase(cell)
			continue
		var rounds_left := int(payload.get("rounds", 0)) - 1
		if rounds_left > 0:
			payload["rounds"] = rounds_left
			manager._wire_trip_markers[cell] = payload
			continue
		_clear_wire_trip(manager, payload)

static func clear_all_state(manager) -> void:
	if manager == null:
		return
	manager._rogue_poison_edge_rounds_by_unit.clear()
	manager._wire_trip_markers.clear()

static func clear_unit_state(manager, unit) -> void:
	if manager == null or unit == null or not is_instance_valid(unit):
		return
	var unit_id: int = unit.get_instance_id()
	manager._rogue_poison_edge_rounds_by_unit.erase(unit_id)
	for cell_variant in manager._wire_trip_markers.keys().duplicate():
		var cell: Vector2i = cell_variant
		var payload: Dictionary = manager._wire_trip_markers[cell] as Dictionary
		if int(payload.get("caster_id", 0)) == unit_id:
			_clear_wire_trip(manager, payload)

static func process_basic_attack_hit(manager, attacker, target) -> void:
	if manager == null or attacker == null or not is_instance_valid(attacker) or not attacker.is_alive:
		return
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if attacker.data == null or target.data == null:
		return
	var attacker_id: int = attacker.get_instance_id()
	var rounds_left: int = int(manager._rogue_poison_edge_rounds_by_unit.get(attacker_id, 0))
	if rounds_left <= 0:
		return
	manager._rogue_poison_edge_rounds_by_unit.erase(attacker_id)
	if attacker.data.team == target.data.team:
		return
	var poison_rounds: int = BattleTuningCsvLoader.get_int("rogue", "poison_edge", "poison_rounds_on_basic_hit", 2)
	if poison_rounds <= 0:
		return
	StatusSystem.apply_status_rounds(manager._poison_rounds_by_unit, target, poison_rounds)
	target.show_status_text(GameText.text("battle.status.poison", "Poison"), Color(0.42, 0.95, 0.38, 1.0))

static func process_post_hit(manager, caster, skill, target) -> void:
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if _is_skill_key(skill, SKILL_ROGUE_SHADOW_STAB):
		await _process_shadow_stab_hit(manager, caster, skill, target)
		return
	if _is_skill_key(skill, SKILL_ROGUE_PREDATOR_ARC):
		await _process_predator_arc_hit(manager, caster, target)
		return
	if _is_skill_key(skill, SKILL_ROGUE_NIGHT_HARVEST):
		_process_night_harvest_hit(manager, caster, target)

static func filter_targetable_cells(manager, caster, skill, cells: Array) -> Array:
	if _is_skill_key(skill, SKILL_ROGUE_HOOK_PULL):
		return _get_hook_pull_targetable_cells(manager, caster, skill)
	if _is_skill_key(skill, SKILL_ROGUE_OIL_SKATE):
		return _get_oil_skate_targetable_cells(manager, caster)
	if _is_skill_key(skill, SKILL_ROGUE_NIGHT_HARVEST):
		return cells.filter(func(cell):
			var target = _grid(manager).get_unit_on_cell(cell)
			if target == null or not is_instance_valid(target) or not target.is_alive:
				return false
			if target.data == null or caster.data == null or target.data.team == caster.data.team:
				return false
			return _has_night_harvest_status(manager, target)
		)
	return cells

static func _execute_hook_pull(manager, caster, skill, target_cell: Vector2i) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	var valid_cells: Array = _get_hook_pull_targetable_cells(manager, caster, skill)
	if not valid_cells.has(target_cell):
		return
	var target = _grid(manager).get_unit_on_cell(target_cell)
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if target.data == null or caster.data == null or target.data.team == caster.data.team:
		return
	await manager._play_projectile(
		_grid(manager).cell_to_world(caster.grid_pos),
		_grid(manager).cell_to_world(target_cell),
		Color(0.92, 0.84, 0.56, 1.0),
		900.0
	)
	var damage := int(skill.base_damage + caster.data.get_effective_attack() * float(skill.damage_multiplier))
	var hit_result: Dictionary = await CombatResolver.apply_combat_damage(manager, caster, target, damage, false, Color.WHITE, skill)
	var final_target = hit_result.get("final_target", target)
	if not is_instance_valid(final_target) or not final_target.is_alive:
		return
	manager._interrupt_unit_action(final_target)
	# 拉至施法者正前方格
	var front_cell: Vector2i = caster.grid_pos + caster.facing_dir
	if not _grid(manager).is_valid_cell(front_cell):
		manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [target_cell])
		await manager.get_tree().create_timer(0.2).timeout
		return
	if _grid(manager).is_obstacle_cell(front_cell):
		manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [target_cell])
		await manager.get_tree().create_timer(0.2).timeout
		return
	var occupant = _grid(manager).get_unit_on_cell(front_cell)
	if occupant != null and occupant != final_target:
		manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [target_cell])
		await manager.get_tree().create_timer(0.2).timeout
		return
	_grid(manager).set_unit_on_cell(final_target.grid_pos, null)
	_grid(manager).set_unit_on_cell(front_cell, final_target)
	await final_target.move_to_cell(front_cell, _grid(manager).cell_to_world(front_cell), _grid(manager).get_cell_height(front_cell))
	await manager._apply_surface_on_enter_effects(final_target, false)
	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [target_cell, front_cell])
	await manager.get_tree().create_timer(0.2).timeout

static func _execute_poison_edge(manager, caster, skill) -> void:
	if manager == null or caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	var buff_rounds: int = BattleTuningCsvLoader.get_int("rogue", "poison_edge", "buff_duration_rounds", 2)
	if buff_rounds <= 0:
		buff_rounds = 1
	manager._rogue_poison_edge_rounds_by_unit[caster.get_instance_id()] = buff_rounds
	caster.show_status_text(GameText.text("skill.tag.poison", "Poison"), Color(0.42, 0.95, 0.38, 1.0))
	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [caster.grid_pos])
	await manager.get_tree().create_timer(0.2).timeout

static func _execute_oil_skate(manager, caster, skill, target_cell: Vector2i) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	var valid_cells: Array = _get_oil_skate_targetable_cells(manager, caster)
	if not valid_cells.has(target_cell):
		return
	var path: Array[Vector2i] = _grid(manager).find_path(caster.grid_pos, target_cell, caster)
	if path.is_empty():
		return

	var oil_cells: Array = [caster.grid_pos]
	var previous_cell: Vector2i = caster.grid_pos
	for step in path:
		_grid(manager).set_unit_on_cell(previous_cell, null)
		_grid(manager).set_unit_on_cell(step, caster)
		await caster.move_to_cell(step, _grid(manager).cell_to_world(step), _grid(manager).get_cell_height(step))
		if not is_instance_valid(caster) or not caster.is_alive:
			return
		oil_cells.append(step)
		await manager._try_trigger_seismic_guard_on_enter(caster)
		if not is_instance_valid(caster) or not caster.is_alive:
			return
		await manager._apply_surface_on_enter_effects(caster, false)
		if not is_instance_valid(caster) or not caster.is_alive:
			return
		previous_cell = step

	for cell in oil_cells:
		if _grid(manager).is_valid_cell(cell):
			_grid(manager).set_cell_surface(cell, skill.surface_effect)
	_grid(manager).draw_base_map()
	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, oil_cells)
	await manager.get_tree().create_timer(0.2).timeout

static func _process_shadow_stab_hit(manager, caster, skill, target) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	if _is_flanked_by_caster(caster.grid_pos, target):
		var bonus_damage := int(round(float(caster.data.get_effective_attack()) * SHADOW_STAB_BACKSTAB_ATTACK_MULTIPLIER))
		if bonus_damage > 0:
			target.show_status_text(GameText.text("skill.tag.backstab", "Backstab"), Color(0.82, 0.6, 1.0, 1.0))
			target.take_damage(bonus_damage, false, Color(0.82, 0.6, 1.0, 1.0))
			if not target.is_alive:
				return
	if _is_execute_target(target):
		target.show_status_text(GameText.text("skill.tag.finisher", "Finisher"), Color(1.0, 0.42, 0.42, 1.0))
		target.apply_surface_damage(target.current_hp, Color(1.0, 0.42, 0.42, 1.0))

static func _process_predator_arc_hit(manager, caster, target) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	if not _is_reap_target(manager, target):
		return
	var bonus_damage := int(round(float(caster.data.get_effective_attack()) * PREDATOR_ARC_REAP_ATTACK_MULTIPLIER))
	if bonus_damage <= 0:
		return
	target.show_status_text(GameText.text("skill.tag.reap", "Reap"), Color(1.0, 0.64, 0.48, 1.0))
	target.take_damage(bonus_damage, false, Color(1.0, 0.64, 0.48, 1.0))

static func _process_night_harvest_hit(manager, caster, target) -> void:
	if manager == null or target == null or not is_instance_valid(target) or not target.is_alive:
		return
	var bleed_rounds := StatusSystem.get_status_rounds(manager._bleed_rounds_by_unit, target)
	var burning_rounds := StatusSystem.get_status_rounds(manager._burning_rounds_by_unit, target)
	var poison_rounds := StatusSystem.get_status_rounds(manager._poison_rounds_by_unit, target)
	var burst_damage: int = bleed_rounds * manager.get_status_damage_bleed() + burning_rounds * manager.get_status_damage_burning() + poison_rounds * manager.get_status_damage_poison()
	if burst_damage <= 0:
		return
	var uid: int = target.get_instance_id()
	manager._bleed_rounds_by_unit.erase(uid)
	manager._burning_rounds_by_unit.erase(uid)
	manager._poison_rounds_by_unit.erase(uid)
	target.show_status_text(GameText.text("skill.tag.execute", "Execute"), Color(1.0, 0.48, 0.34, 1.0))
	target.apply_surface_damage(burst_damage, Color(1.0, 0.48, 0.34, 1.0))
	if target.is_alive:
		return
	if caster == null or not is_instance_valid(caster) or not caster.is_alive or caster.data == null:
		return
	var refund_ap: int = BattleTuningCsvLoader.get_int("rogue", "night_harvest", "ap_refund_on_execute", 1)
	if refund_ap <= 0:
		return
	var old_ap: int = caster.current_ap
	caster.current_ap = min(caster.current_ap + refund_ap, caster.data.max_ap)
	if caster.current_ap != old_ap:
		manager.EventBus.unit_ap_changed.emit(caster, old_ap, caster.current_ap)
		caster.show_status_text("+%d AP" % [caster.current_ap - old_ap], Color(0.98, 0.95, 0.58, 1.0))

static func _get_range_cells_duck(manager, center: Vector2i, range_val: int) -> Array:
	var g = _grid(manager)
	if "map_radius" in g:
		return g.get_cells_in_range(center, range_val)
	return g.get_cells_in_range_8(center, range_val, 1)

static func _get_hook_pull_targetable_cells(manager, caster, skill) -> Array:
	if manager == null or caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return []
	if caster.data == null:
		return []
	var dir: Vector2i = caster.facing_dir
	if dir == Vector2i.ZERO:
		dir = Vector2i(0, -1)
	var max_range: int = maxi(1, manager._get_effective_skill_range(skill))
	var result: Array = []
	for step in range(1, max_range + 1):
		var cell: Vector2i = caster.grid_pos + dir * step
		if not _grid(manager).is_valid_cell(cell):
			break
		if _grid(manager).is_obstacle_cell(cell):
			break
		var occupant = _grid(manager).get_unit_on_cell(cell)
		if occupant == null:
			continue
		if occupant.data != null and occupant.data.team != caster.data.team and occupant.is_alive:
			result.append(cell)
		break
	return result

static func _get_oil_skate_targetable_cells(manager, caster) -> Array:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return []
	var result: Array = []
	var all_cells = _get_range_cells_duck(manager, caster.grid_pos, OIL_SKATE_RANGE)
	for cell in all_cells:
		if not _grid(manager).is_valid_cell(cell):
			continue
		if _grid(manager).is_obstacle_cell(cell):
			continue
		if _grid(manager).get_unit_on_cell(cell) != null:
			continue
		var path: Array[Vector2i] = _grid(manager).find_path(caster.grid_pos, cell, caster)
		if path.is_empty() or path.size() > OIL_SKATE_RANGE:
			continue
		result.append(cell)
	return result

static func _execute_chain_drag(manager, caster, skill, target_cell: Vector2i) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	var target = _grid(manager).get_unit_on_cell(target_cell)
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if target.data == null or caster.data == null or target.data.team == caster.data.team:
		return

	await manager._play_projectile(
		_grid(manager).cell_to_world(caster.grid_pos),
		_grid(manager).cell_to_world(target_cell),
		Color(0.78, 0.86, 0.92, 1.0),
		900.0
	)

	var damage := int(skill.base_damage + caster.data.get_effective_attack() * float(skill.damage_multiplier))
	var hit_result: Dictionary = await CombatResolver.apply_combat_damage(manager, caster, target, damage, true, Color.WHITE, skill)
	var displaced_target = hit_result.get("final_target", target)
	if is_instance_valid(displaced_target) and displaced_target.is_alive and manager._can_displace_target(displaced_target):
		await manager._apply_knockback(displaced_target, caster.grid_pos, CHAIN_DRAG_PULL_FORCE, caster)
	if is_instance_valid(displaced_target) and displaced_target.is_alive:
		StatusSystem.apply_status_rounds(manager._off_balance_rounds_by_unit, displaced_target, 1)
		displaced_target.show_status_text(GameText.text("battle.status.off_balance", "Off Balance"), Color(1.0, 0.82, 0.5, 1.0))

	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [target_cell])
	await manager.get_tree().create_timer(0.2).timeout

static func _execute_shadow_exchange(manager, caster, skill, target_cell: Vector2i) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	var target = _grid(manager).get_unit_on_cell(target_cell)
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if target == caster:
		return

	var caster_cell: Vector2i = caster.grid_pos
	var target_original_cell: Vector2i = target.grid_pos
	_grid(manager).set_unit_on_cell(caster_cell, target)
	_grid(manager).set_unit_on_cell(target_original_cell, caster)
	await target.move_to_cell(caster_cell, _grid(manager).cell_to_world(caster_cell), _grid(manager).get_cell_height(caster_cell))
	await caster.move_to_cell(target_original_cell, _grid(manager).cell_to_world(target_original_cell), _grid(manager).get_cell_height(target_original_cell))
	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [target_cell])
	await manager.get_tree().create_timer(0.2).timeout

static func _execute_wire_trip(manager, caster, skill, target_cell: Vector2i) -> void:
	if manager == null or caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	if not _grid(manager).is_valid_cell(target_cell):
		return
	var affected_cells: Array = TargetingSystem.get_skill_affected_cells(manager, caster, skill, target_cell)
	if affected_cells.is_empty():
		return
	var trap_id := "wire_trip_%d_%d_%d" % [caster.get_instance_id(), target_cell.x, target_cell.y]
	var trap_payload := {
		"trap_id": trap_id,
		"caster_id": caster.get_instance_id(),
		"caster_team": int(caster.data.team) if caster.data != null else -1,
		"rounds": WIRE_TRIP_DURATION_ROUNDS,
		"cells": affected_cells.duplicate(),
	}
	for cell in affected_cells:
		if not _grid(manager).is_valid_cell(cell):
			continue
		manager._wire_trip_markers[cell] = trap_payload.duplicate(true)
	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, affected_cells)
	await manager.get_tree().create_timer(0.2).timeout

static func _apply_wire_trip_trigger(manager, unit, payload: Dictionary) -> void:
	if manager == null or unit == null or not is_instance_valid(unit) or not unit.is_alive:
		return
	var trap_cells: Array = (payload.get("cells", []) as Array).duplicate()
	_clear_wire_trip(manager, payload)
	StatusSystem.apply_status_rounds(manager._root_rounds_by_unit, unit, WIRE_TRIP_ROOT_ROUNDS)
	unit.show_status_text(GameText.text("battle.status.root", "Root"), Color(1.0, 0.75, 0.52, 1.0))
	for cell_variant in trap_cells:
		var cell: Vector2i = cell_variant
		if not _grid(manager).is_valid_cell(cell):
			continue
		_grid(manager).set_temporary_block(cell, WIRE_TRIP_BLOCK_ROUNDS)
	_grid(manager).draw_base_map()

static func _clear_wire_trip(manager, payload: Dictionary) -> void:
	if manager == null:
		return
	for cell_variant in (payload.get("cells", []) as Array):
		var cell: Vector2i = cell_variant
		if manager._wire_trip_markers.has(cell):
			var existing: Dictionary = manager._wire_trip_markers[cell] as Dictionary
			if String(existing.get("trap_id", "")) == String(payload.get("trap_id", "")):
				manager._wire_trip_markers.erase(cell)

## 判斷施法者是否從目標的側面或背面攻擊
## 以目標的 facing_dir 為基準做點積：<= 0 表示在側面或後方（觸發背刺）
static func _is_flanked_by_caster(caster_cell: Vector2i, target) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not target.has_method("get_facing_dir"):
		return false
	var target_facing: Vector2i = target.get_facing_dir()
	if target_facing == Vector2i.ZERO:
		return false
	var attack_dir: Vector2i = caster_cell - target.grid_pos
	if attack_dir == Vector2i.ZERO:
		return false
	attack_dir = Vector2i(sign(attack_dir.x), sign(attack_dir.y))
	if target.hex_mode:
		target_facing = HexGrid.snap_to_hex_dir(target_facing)
		attack_dir = HexGrid.snap_to_hex_dir(attack_dir)
		var fs: int = -target_facing.x - target_facing.y
		var a_fs: int = -attack_dir.x - attack_dir.y
		var dot: int = target_facing.x * attack_dir.x + target_facing.y * attack_dir.y + fs * a_fs
		return dot <= 0
	var dot: int = target_facing.x * attack_dir.x + target_facing.y * attack_dir.y
	return dot <= 0

static func _is_execute_target(target) -> bool:
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return false
	if target.data == null:
		return false
	var max_hp: int = max(1, target.data.get_effective_max_hp())
	return float(target.current_hp) <= float(max_hp) * SHADOW_STAB_EXECUTE_THRESHOLD

static func _is_reap_target(manager, target) -> bool:
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return false
	if _is_execute_target(target):
		return true
	if manager == null:
		return false
	return StatusSystem.get_status_rounds(manager._off_balance_rounds_by_unit, target) > 0

static func _has_night_harvest_status(manager, target) -> bool:
	if manager == null or target == null or not is_instance_valid(target):
		return false
	return StatusSystem.get_status_rounds(manager._bleed_rounds_by_unit, target) > 0 \
		or StatusSystem.get_status_rounds(manager._burning_rounds_by_unit, target) > 0 \
		or StatusSystem.get_status_rounds(manager._poison_rounds_by_unit, target) > 0

static func _is_skill_key(skill, key: String) -> bool:
	if skill == null:
		return false
	return String(skill.skill_name_key) == key
