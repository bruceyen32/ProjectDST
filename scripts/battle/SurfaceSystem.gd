extends RefCounted

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const RogueSkillLogic = preload("res://scripts/battle/skills/RogueSkillLogic.gd")

# ═══════════════════════════════════════════════════════════════
#  移動並逐格檢查地表效果
# ═══════════════════════════════════════════════════════════════

static func move_unit_with_surface_checks(manager, unit, path: Array) -> void:
	if not is_instance_valid(unit) or not unit.is_alive:
		return
	var prev_cell = unit.grid_pos
	for i in range(path.size()):
		var step: Vector2i = path[i]
		var is_last_step: bool = i == path.size() - 1
		var step_occupant = manager.iso_grid.get_unit_on_cell(step)
		var passing_through_ally = step_occupant != null and step_occupant != unit and step_occupant.data != null and unit.data != null and step_occupant.data.team == unit.data.team and not is_last_step

		# 逐格消耗移動配額/AP，避免中途滑倒時預扣整條路徑成本
		var step_buffer_cost = manager.iso_grid.get_step_buffer_cost(prev_cell, step)
		if not unit.consume_movement(step_buffer_cost):
			return
		if manager.iso_grid.get_unit_on_cell(prev_cell) == unit:
			manager.iso_grid.set_unit_on_cell(prev_cell, null)
		await unit.move_to_cell(step, manager.iso_grid.cell_to_world(step), manager.iso_grid.get_cell_height(step))
		if not is_instance_valid(unit) or not unit.is_alive:
			return
		if not passing_through_ally:
			manager.iso_grid.set_unit_on_cell(step, unit)
		else:
			# 穿越友軍時不覆蓋佔位，僅更新角色座標與動畫
			pass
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
	var surface_data = manager.iso_grid.get_cell_surface_data(unit.grid_pos)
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
	var surface_data = manager.iso_grid.get_cell_surface_data(unit.grid_pos)
	if surface_data == null:
		return
	if surface_data.surface_id != "fire":
		return
	if surface_data.step_damage <= 0:
		return
	unit.apply_surface_damage(surface_data.step_damage)
	await manager.get_tree().create_timer(0.1).timeout

static func apply_surface_on_enter_effects(manager, unit, stop_on_ap_depleted: bool = false) -> bool:
	if not is_instance_valid(unit) or not unit.is_alive:
		return true
	if await RogueSkillLogic.on_unit_enter_cell(manager, unit):
		return true
	var surface_data = manager.iso_grid.get_cell_surface_data(unit.grid_pos)
	if surface_data == null:
		return false

	if surface_data.step_damage > 0:
		var apply_step_damage := true
		if surface_data.surface_id == "holy":
			apply_step_damage = _is_holy_surface_hostile_to_unit(manager, unit)
		if apply_step_damage:
			var damage_color = Color(surface_data.tint.r, surface_data.tint.g, surface_data.tint.b, 1.0)
			unit.apply_surface_damage(surface_data.step_damage, damage_color)
			await manager.get_tree().create_timer(0.1).timeout
			if not is_instance_valid(unit) or not unit.is_alive:
				return true

	if surface_data.surface_id == "electrified_water" and surface_data.paralysis_chance > 0.0:
		if randf() < surface_data.paralysis_chance:
			var ap_depleted = unit.apply_paralysis(1)
			if stop_on_ap_depleted and ap_depleted:
				return true

	return false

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
	if manager.iso_grid.get_cell_surface_id(cell) != "holy":
		return -1
	return int(owners.get(cell, -1))

# ═══════════════════════════════════════════════════════════════
#  地表轉換效果
# ═══════════════════════════════════════════════════════════════

## 應用地表轉換效果（火球術接觸油汙才觸發，其他技能直接設定地表）
static func apply_surface_effect(manager, skill, cell: Vector2i, override_surface: String = "") -> void:
	var target_surface = override_surface if not override_surface.is_empty() else skill.surface_effect
	if target_surface.is_empty():
		return  # 技能無地表效果

	var current_surface_id = manager.iso_grid.get_cell_surface_id(cell)
	var reacted_surface = resolve_surface_reaction(current_surface_id, target_surface)
	if not reacted_surface.is_empty():
		manager.iso_grid.set_cell_surface(cell, reacted_surface)
		manager.iso_grid.draw_base_map()
		return

	# 火球術：只對油汙有反應，非油汙格子完全不受影響
	if skill.damage_type == SkillData.DamageType.FIRE:
		if current_surface_id == "oil":
			await ignite_connected_oils(manager, cell)
			manager.iso_grid.draw_base_map()
		elif current_surface_id == "water" or current_surface_id == "electrified_water":
			manager.iso_grid.set_cell_surface(cell, "steam")
			manager.iso_grid.draw_base_map()
		# 非油汙/非水域：直接返回，不做任何地表轉換
		return

	# 其他技能：直接設定目標地表
	manager.iso_grid.set_cell_surface(cell, target_surface)
	manager.iso_grid.draw_base_map()

static func resolve_surface_reaction(current_surface_id: String, incoming_surface_id: String) -> String:
	if incoming_surface_id == "":
		return ""
	var current_is_water = current_surface_id == "water" or current_surface_id == "electrified_water"
	var incoming_is_water = incoming_surface_id == "water" or incoming_surface_id == "electrified_water"
	if (current_surface_id == "fire" and incoming_is_water) or (incoming_surface_id == "fire" and current_is_water):
		return "steam"
	return ""

static func ignite_connected_oils(manager, origin_cell: Vector2i, caster = null) -> Array:
	var connected_oils = manager.iso_grid.find_connected_surfaces(origin_cell, "oil")
	if connected_oils.is_empty():
		return []

	# 油汙遇火：對油汙格上的單位造成一次爆炸傷害
	var explosion_surface = manager.iso_grid.get_surface_data("explosion")
	var explosion_damage = 0
	var explosion_damage_color = Color(1.0, 0.63, 0.2, 1.0)
	if explosion_surface != null:
		explosion_damage = maxi(0, explosion_surface.step_damage)
		explosion_damage_color = Color(explosion_surface.tint.r, explosion_surface.tint.g, explosion_surface.tint.b, 1.0)

	if explosion_damage > 0:
		for oil_cell in connected_oils:
			var unit = manager.iso_grid.get_unit_on_cell(oil_cell)
			if unit != null and is_instance_valid(unit) and unit.is_alive:
				await CombatResolver.apply_combat_damage(manager, caster, unit, explosion_damage, false, explosion_damage_color)

	# 短暫爆炸視覺後轉為火海
	manager.iso_grid.convert_surfaces(connected_oils, "oil", "explosion")
	await manager.get_tree().create_timer(0.3).timeout
	manager.iso_grid.convert_surfaces(connected_oils, "explosion", "fire")
	return connected_oils

static func electrify_connected_waters(manager, cells: Array) -> bool:
	var processed: Dictionary = {}
	var changed_any := false
	for cell in cells:
		if processed.has(cell):
			continue
		if manager.iso_grid.get_cell_surface_id(cell) != "water":
			continue

		var connected_waters = manager.iso_grid.find_connected_surfaces(cell, "water")
		if connected_waters.is_empty():
			continue

		for water_cell in connected_waters:
			processed[water_cell] = true
		manager.iso_grid.convert_surfaces(connected_waters, "water", "electrified_water")
		changed_any = true

	return changed_any

## 火系技能通用前置地表處理：油汙→爆炸→火海，水域→蒸汽
## 應在傷害迴圈執行前呼叫。caster 可為 null（非玩家單位觸發時）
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
		var current_surface_id: String = manager.iso_grid.get_cell_surface_id(cell)
		if current_surface_id == "oil" and not oil_blocks_processed.has(cell):
			var connected_oils: Array = await ignite_connected_oils(manager, cell, caster)
			for oil_cell in connected_oils:
				oil_blocks_processed[oil_cell] = true
				(result["ignited_oil_cells"] as Array).append(oil_cell)
		elif current_surface_id == "water" or current_surface_id == "electrified_water":
			manager.iso_grid.set_cell_surface(cell, "steam")
			(result["steamed_cells"] as Array).append(cell)
			steam_changed = true
	if not oil_blocks_processed.is_empty() or steam_changed:
		manager.iso_grid.draw_base_map()
	return result
