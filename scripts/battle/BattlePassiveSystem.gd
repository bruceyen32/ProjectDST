extends RefCounted

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")

static func _grid(manager):
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid

# ═══════════════════════════════════════════════════════════════
#  被動技能讀取
# ═══════════════════════════════════════════════════════════════

static func refresh_team_passives_from_run_state(manager) -> void:
	manager._team_passive_ids.clear()
	var run = manager.get_node_or_null("/root/RogueliteRun")
	if run == null:
		return
	if run.has_method("get_selected_passive_ids"):
		var ids_variant: Variant = run.get_selected_passive_ids()
		if typeof(ids_variant) == TYPE_ARRAY:
			for raw_id in ids_variant:
				var passive_id := String(raw_id).strip_edges().to_lower()
				if passive_id != "":
					manager._team_passive_ids.append(passive_id)
		return
	if run.has_method("get_selected_passive_rows"):
		var rows_variant: Variant = run.get_selected_passive_rows()
		if typeof(rows_variant) != TYPE_ARRAY:
			return
		for raw_row in rows_variant:
			if typeof(raw_row) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = raw_row
			var passive_id := String(row.get("id", "")).strip_edges().to_lower()
			if passive_id != "":
				manager._team_passive_ids.append(passive_id)

static func count_team_passive(manager, passive_id: String) -> int:
	var target_id := passive_id.strip_edges().to_lower()
	if target_id == "":
		return 0
	var count := 0
	for picked_id in manager._team_passive_ids:
		if String(picked_id).strip_edges().to_lower() == target_id:
			count += 1
	return count

static func skill_has_tag(skill, tag: String) -> bool:
	if skill == null:
		return false
	var tags := SkillDataCsvLoader.get_skill_tags_from_skill(skill)
	for raw_tag in tags:
		if String(raw_tag).strip_edges() == tag:
			return true
	return false

static func skill_has_any_tag(skill, tags: Array[String]) -> bool:
	for tag in tags:
		if skill_has_tag(skill, tag):
			return true
	return false

# ═══════════════════════════════════════════════════════════════
#  被動效果計算
# ═══════════════════════════════════════════════════════════════

static func get_effective_knockback_force(manager, skill) -> int:
	if skill == null:
		return 0
	var base_force := int(skill.knockback_force)
	if base_force == 0:
		return 0
	if not skill_has_tag(skill, manager.TAG_DISPLACE):
		return base_force
	var extension := count_team_passive(manager, manager.PASSIVE_SHOVE_EXTENSION)
	if extension <= 0:
		return base_force
	return base_force + sign(base_force) * extension

static func get_effective_area_bonus(manager, skill) -> int:
	if count_team_passive(manager, manager.PASSIVE_AREA_SURGE) <= 0:
		return 0
	if skill == null:
		return 0
	if skill_has_tag(skill, manager.TAG_AOE):
		return count_team_passive(manager, manager.PASSIVE_AREA_SURGE)
	# Front sweep is treated as area-like for passive area expansion.
	if skill.effect_pattern == SkillData.EffectPattern.FRONT_SWEEP_3:
		return count_team_passive(manager, manager.PASSIVE_AREA_SURGE)
	return 0

static func get_effective_skill_range(manager, skill) -> int:
	if skill == null:
		return 0
	return int(skill.range) + get_effective_range_bonus(manager, skill)

static func get_effective_range_bonus(manager, skill) -> int:
	var passive_count := count_team_passive(manager, manager.PASSIVE_REACH_EXTEND)
	if passive_count <= 0:
		return 0
	if not skill_has_any_tag(skill, [manager.TAG_RANGED, manager.TAG_PROJECTILE]):
		return 0
	return passive_count

static func get_skill_damage_bonus_percent(manager, skill, target) -> int:
	if skill == null or target == null or not is_instance_valid(target) or not target.is_alive:
		return 0
	var bonus_percent := 0
	var pin_punish_count := count_team_passive(manager, manager.PASSIVE_PIN_PUNISH)
	if pin_punish_count > 0 and StatusSystem.get_status_rounds(manager._root_rounds_by_unit, target) > 0:
		bonus_percent += pin_punish_count * manager._get_mage_tuning_int("pin_punish", "damage_bonus_percent_per_stack", 20)
	var breach_strike_count := count_team_passive(manager, manager.PASSIVE_BREACH_STRIKE)
	if breach_strike_count > 0 and StatusSystem.get_status_rounds(manager._armor_break_rounds_by_unit, target) > 0:
		bonus_percent += breach_strike_count * manager._get_mage_tuning_int("breach_strike", "damage_bonus_percent_per_stack", 20)
	return bonus_percent

static func get_conductance_bonus_percent(manager, skill, target) -> int:
	if skill == null or target == null or not is_instance_valid(target) or not target.is_alive:
		return 0
	var passive_count := count_team_passive(manager, manager.PASSIVE_CONDUCTANCE)
	if passive_count <= 0:
		return 0
	if not skill_has_tag(skill, manager.TAG_SHOCK):
		return 0
	var surface_id: String = _grid(manager).get_cell_surface_id(target.grid_pos)
	if surface_id != "water" and surface_id != "electrified_water":
		return 0
	return passive_count * manager._get_mage_tuning_int("conductance", "damage_bonus_percent_per_stack", 20)

static func consume_conductance_surface(manager, target) -> void:
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	var g = _grid(manager)
	var surface_id: String = g.get_cell_surface_id(target.grid_pos)
	if surface_id != "water" and surface_id != "electrified_water":
		return
	g.clear_cell_surface(target.grid_pos)
	g.draw_base_map()

static func trigger_shockwave_on_collision(manager, source_unit, collided_target, center_cell: Vector2i) -> void:
	var wave_count := count_team_passive(manager, manager.PASSIVE_SHOCKWAVE)
	if wave_count <= 0:
		return
	if source_unit == null or not is_instance_valid(source_unit) or source_unit.data == null:
		return
	var g = _grid(manager)
	var radius := 1 + maxi(0, wave_count - 1)
	var nearby_cells: Array = g.get_cells_in_range(center_cell, radius) if "map_radius" in g else g.get_cells_in_range_8(center_cell, radius, 0)
	for cell in nearby_cells:
		var unit = g.get_unit_on_cell(cell)
		if unit == null or not is_instance_valid(unit) or not unit.is_alive:
			continue
		if unit == collided_target:
			continue
		if unit.data == null or unit.data.team == source_unit.data.team:
			continue
		StatusSystem.apply_status_rounds(manager._off_balance_rounds_by_unit, unit, 1)
		unit.show_status_text(GameText.text("battle.status.off_balance", "Off Balance"), Color(1.0, 0.82, 0.5, 1.0))

static func apply_iron_pin_zone_lock(manager, center_cell: Vector2i) -> void:
	var g = _grid(manager)
	if not g.is_valid_cell(center_cell):
		return
	if "map_radius" in g:
		for cell in g.get_neighbors(center_cell):
			if g.is_obstacle_cell(cell):
				continue
			if g.get_unit_on_cell(cell) != null:
				continue
			g.set_temporary_block(cell, 1)
	else:
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var cell := center_cell + Vector2i(dx, dy)
				if not g.is_valid_cell(cell):
					continue
				if g.is_obstacle_cell(cell):
					continue
				if g.get_unit_on_cell(cell) != null:
					continue
				g.set_temporary_block(cell, 1)

static func trigger_reactive_guard_bonus(manager, guardian) -> void:
	if guardian == null or not is_instance_valid(guardian):
		return
	var passive_count := count_team_passive(manager, manager.PASSIVE_REACTIVE_GUARD)
	if passive_count <= 0:
		return
	StatusSystem.add_reactive_guard_bonus(manager, guardian, passive_count * 20)
	guardian.show_status_text(GameText.text("battle.status.guard", "Guard"), Color(0.62, 0.87, 1.0, 1.0))
