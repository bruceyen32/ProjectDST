extends RefCounted

const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const TargetingSystem = preload("res://scripts/battle/TargetingSystem.gd")
const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")

static func _grid(manager):
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid

const SKILL_MAGE_STEAM_VEIL := "skill.mage_steam_veil.name"
const SKILL_MAGE_TEMPEST_DROP := "skill.mage_tempest_drop.name"
const SKILL_MAGE_ICE_BRIDGE := "skill.mage_ice_bridge.name"
const SKILL_MAGE_DELAYED_DETONATION := "skill.mage_delayed_detonation.name"
const SKILL_MAGE_PHASE_MORTAR := "skill.mage_phase_mortar.name"
const SKILL_MAGE_TELEPORT := "skill.mage_teleport.name"
const SKILL_MAGE_FIREBALL := "skill.mage_fireball.name"
const SKILL_MAGE_THUNDER_LANCE := "skill.mage_thunder_lance.name"

## 在通用傷害迴圈之前執行的技能前置效果（投射物動畫、水域電化等）
static func execute_pre_damage(manager, caster, skill, target_cell: Vector2i, affected_cells: Array) -> void:
	manager._skill_runtime_context.clear()
	if _is_skill_key(skill, SKILL_MAGE_FIREBALL):
		await manager._play_projectile(
			_grid(manager).cell_to_world(caster.grid_pos),
			_grid(manager).cell_to_world(target_cell),
			Color(1.0, 0.5, 0.2, 1.0),
			650.0
		)
		var fire_surface_result: Dictionary = await SurfaceSystem.process_fire_skill_surfaces(manager, skill, affected_cells, caster)
		manager._skill_runtime_context["ignited_oil_cells"] = fire_surface_result.get("ignited_oil_cells", [])
	if _is_skill_key(skill, SKILL_MAGE_THUNDER_LANCE):
		var electrified_any: bool = SurfaceSystem.electrify_connected_waters(manager, affected_cells)
		if electrified_any:
			_grid(manager).draw_base_map()

static func execute(manager, caster, skill, target_cell: Vector2i) -> bool:
	if _is_skill_key(skill, SKILL_MAGE_STEAM_VEIL):
		await _execute_steam_veil(manager, caster, skill, target_cell)
		return true
	if _is_skill_key(skill, SKILL_MAGE_ICE_BRIDGE):
		await _execute_ice_bridge(manager, caster, skill, target_cell)
		return true
	if _is_skill_key(skill, SKILL_MAGE_DELAYED_DETONATION):
		await _execute_delayed_detonation(manager, caster, skill, target_cell)
		return true
	return false

static func process_post_hit(manager, caster, skill, target) -> void:
	if _is_skill_key(skill, SKILL_MAGE_THUNDER_LANCE):
		await _apply_thunder_lance_bonus(manager, caster, skill, target)
	if _is_skill_key(skill, SKILL_MAGE_TEMPEST_DROP):
		await _apply_tempest_drop_bonus(manager, caster, skill, target)
	_apply_on_hit_status(manager, skill, target)

static func filter_targetable_cells(manager, _caster, skill, cells: Array) -> Array:
	if _is_skill_key(skill, SKILL_MAGE_DELAYED_DETONATION):
		return cells.filter(func(cell):
			return _is_cell_valid_for_delayed_detonation(manager, cell)
		)
	return cells

static func should_ignore_line_of_sight(skill) -> bool:
	if skill == null:
		return false
	return skill.ignore_line_of_sight

static func advance_round(manager) -> void:
	if manager._delayed_detonation_markers.is_empty():
		return
	for cell_variant in manager._delayed_detonation_markers.keys().duplicate():
		var cell: Vector2i = cell_variant
		var marker: Dictionary = (manager._delayed_detonation_markers[cell] as Dictionary).duplicate(true)
		var next_rounds := int(marker.get("rounds", 0)) - 1
		if next_rounds > 0:
			marker["rounds"] = next_rounds
			manager._delayed_detonation_markers[cell] = marker
			continue
		manager._delayed_detonation_markers.erase(cell)
		await _explode_delayed_detonation(manager, cell, marker)

static func clear_all_state(manager) -> void:
	manager._delayed_detonation_markers.clear()

static func clear_unit_state(manager, unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var unit_id = unit.get_instance_id()
	for cell in manager._delayed_detonation_markers.keys().duplicate():
		var marker: Dictionary = manager._delayed_detonation_markers[cell] as Dictionary
		if int(marker.get("caster_id", 0)) == unit_id:
			manager._delayed_detonation_markers.erase(cell)

static func _execute_steam_veil(manager, caster, skill, target_cell: Vector2i) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	if not _grid(manager).is_valid_cell(target_cell):
		return
	var affected_cells: Array = TargetingSystem.get_skill_affected_cells(manager, caster, skill, target_cell)
	var duration_rounds: int = manager._get_mage_tuning_int("steam_veil", "duration_rounds", 2)
	for cell in affected_cells:
		if not _grid(manager).is_valid_cell(cell):
			continue
		_grid(manager).set_cell_surface(cell, "steam", true, duration_rounds)
	_grid(manager).draw_base_map()
	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, affected_cells)
	await manager.get_tree().create_timer(0.2).timeout

static func _execute_ice_bridge(manager, caster, skill, target_cell: Vector2i) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	if not _grid(manager).is_valid_cell(target_cell):
		return
	var affected_cells: Array = TargetingSystem.get_line_skill_cells(manager, caster.grid_pos, target_cell, manager._get_effective_skill_range(skill))
	if affected_cells.is_empty():
		return
	for cell in affected_cells:
		if not _grid(manager).is_valid_cell(cell):
			continue
		_grid(manager).set_cell_surface(cell, "ice")
	_grid(manager).draw_base_map()
	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, affected_cells)
	await manager.get_tree().create_timer(0.2).timeout

static func _execute_delayed_detonation(manager, caster, skill, target_cell: Vector2i) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	if not _grid(manager).is_valid_cell(target_cell):
		return
	if not _is_cell_valid_for_delayed_detonation(manager, target_cell):
		return

	var delay_rounds: int = manager._get_mage_tuning_int("delayed_detonation", "delay_rounds", 1)
	var radius: int = manager._get_mage_tuning_int("delayed_detonation", "radius", 1)
	var base_damage: int = manager._get_mage_tuning_int("delayed_detonation", "base_damage", 22)
	var multiplier: float = manager._get_mage_tuning_float("delayed_detonation", "attack_multiplier", 0.8)

	manager._delayed_detonation_markers[target_cell] = {
		"rounds": maxi(1, delay_rounds),
		"radius": maxi(0, radius),
		"base_damage": maxi(0, base_damage),
		"attack_multiplier": maxf(0.0, multiplier),
		"caster_id": caster.get_instance_id(),
		"caster_team": int(caster.data.team) if caster.data != null else 0,
	}

	var target = _grid(manager).get_unit_on_cell(target_cell)
	if target != null and is_instance_valid(target) and target.is_alive:
		target.show_status_text(GameText.text("battle.status.delayed", "Delayed"), Color(1.0, 0.72, 0.35, 1.0))

	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [target_cell])
	await manager.get_tree().create_timer(0.2).timeout

static func _apply_tempest_drop_bonus(manager, caster, skill, target) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	var bonus_multiplier: float = manager._get_mage_tuning_float("tempest_drop", "wet_bonus_multiplier", 0.5)
	if bonus_multiplier <= 0.0:
		return
	if not _is_shock_bonus_target(manager, target):
		return
	var bonus_damage := int(round(float(caster.data.get_effective_attack()) * bonus_multiplier))
	bonus_damage = maxi(1, bonus_damage)
	await CombatResolver.apply_combat_damage(manager, caster, target, bonus_damage, false, Color(0.52, 0.78, 1.0, 1.0), skill)

static func _apply_thunder_lance_bonus(manager, caster, skill, target) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if not _is_shock_bonus_target(manager, target):
		return
	var bonus_multiplier: float = manager._get_mage_tuning_float("thunder_lance", "wet_bonus_multiplier", 0.5)
	if bonus_multiplier <= 0.0:
		return
	var bonus_damage := int(round(float(caster.data.get_effective_attack()) * bonus_multiplier))
	bonus_damage = maxi(1, bonus_damage)
	await CombatResolver.apply_combat_damage(manager, caster, target, bonus_damage, false, Color(0.52, 0.78, 1.0, 1.0), skill)

static func _apply_on_hit_status(manager, skill, target) -> void:
	if skill == null or target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if _is_skill_key(skill, SKILL_MAGE_FIREBALL):
		var extra_burn_rounds := 0
		var ignited_oil_cells: Array = manager._skill_runtime_context.get("ignited_oil_cells", [])
		if ignited_oil_cells.has(target.grid_pos):
			extra_burn_rounds = manager._count_team_passive(manager.PASSIVE_FLASH_IGNITION) * manager._get_mage_tuning_int("flash_ignition", "burn_rounds_per_stack", 1)
		_apply_burning(manager, target, manager._get_mage_tuning_int("fireball", "burn_rounds", 2), extra_burn_rounds)
	if _is_skill_key(skill, SKILL_MAGE_THUNDER_LANCE):
		_apply_shocked(manager, target, manager._get_mage_tuning_int("thunder_lance", "shock_rounds", 2))
	if _is_skill_key(skill, SKILL_MAGE_TEMPEST_DROP):
		_apply_shocked(manager, target, manager._get_mage_tuning_int("tempest_drop", "shock_rounds", 2))
	if not _is_skill_key(skill, SKILL_MAGE_PHASE_MORTAR):
		return
	var rounds: int = manager._get_mage_tuning_int("phase_mortar", "armor_break_rounds", 2)
	if rounds <= 0:
		return
	StatusSystem.apply_status_rounds(manager._armor_break_rounds_by_unit, target, rounds)
	target.show_status_text(GameText.text("battle.status.armor_break", "Armor Break"), Color(1.0, 0.7, 0.35, 1.0))

static func _is_cell_valid_for_delayed_detonation(manager, cell: Vector2i) -> bool:
	if not _grid(manager).is_valid_cell(cell):
		return false
	if _grid(manager).get_cell_surface_id(cell) != "none":
		return true
	var unit = _grid(manager).get_unit_on_cell(cell)
	if unit == null or not is_instance_valid(unit) or not unit.is_alive:
		return false
	return _has_any_status_on_unit(manager, unit)

static func _has_any_status_on_unit(manager, unit) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	return StatusSystem.get_status_rounds(manager._off_balance_rounds_by_unit, unit) > 0 \
		or StatusSystem.get_status_rounds(manager._root_rounds_by_unit, unit) > 0 \
		or StatusSystem.get_status_rounds(manager._bleed_rounds_by_unit, unit) > 0 \
		or StatusSystem.get_status_rounds(manager._stun_rounds_by_unit, unit) > 0 \
		or StatusSystem.get_status_rounds(manager._burning_rounds_by_unit, unit) > 0 \
		or StatusSystem.get_status_rounds(manager._shocked_rounds_by_unit, unit) > 0 \
		or StatusSystem.get_status_rounds(manager._armor_break_rounds_by_unit, unit) > 0 \
		or StatusSystem.get_status_rounds(manager._guard_rounds_by_unit, unit) > 0 \
		or unit.has_method("has_wet_status") and unit.has_wet_status()

static func _explode_delayed_detonation(manager, center_cell: Vector2i, marker: Dictionary) -> void:
	if not _grid(manager).is_valid_cell(center_cell):
		return
	var radius := maxi(0, int(marker.get("radius", 1)))
	var base_damage := maxi(0, int(marker.get("base_damage", 0)))
	var attack_multiplier := maxf(0.0, float(marker.get("attack_multiplier", 0.0)))
	var caster_id := int(marker.get("caster_id", 0))
	var caster_team := int(marker.get("caster_team", 0))
	var caster = _find_unit_by_instance_id(manager, caster_id)
	if caster != null and is_instance_valid(caster) and caster.data != null:
		caster_team = int(caster.data.team)

	var g = _grid(manager)
	var affected_cells: Array = g.get_cells_in_range(center_cell, radius) if "map_radius" in g else g.get_cells_in_range_8(center_cell, radius, 0)
	for cell in affected_cells:
		var target = _grid(manager).get_unit_on_cell(cell)
		if target == null or not is_instance_valid(target) or not target.is_alive:
			continue
		if target.data == null or int(target.data.team) == caster_team:
			continue
		var damage := base_damage
		if caster != null and is_instance_valid(caster) and caster.data != null:
			damage += int(round(float(caster.data.get_effective_attack()) * attack_multiplier))
		damage = maxi(1, damage)
		await CombatResolver.apply_combat_damage(manager, caster, target, damage, false, Color(1.0, 0.56, 0.24, 1.0))

static func _is_shock_bonus_target(manager, target) -> bool:
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return false
	if target.has_method("has_wet_status") and target.has_wet_status():
		return true
	var surface_id: String = _grid(manager).get_cell_surface_id(target.grid_pos)
	return surface_id == "water" or surface_id == "electrified_water"

static func _apply_burning(manager, target, base_rounds: int, extra_rounds: int = 0) -> void:
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	var total_rounds := base_rounds + extra_rounds
	if total_rounds <= 0:
		return
	StatusSystem.apply_status_rounds(manager._burning_rounds_by_unit, target, total_rounds)
	target.show_status_text(GameText.text("battle.status.burn", "Burn"), Color(1.0, 0.62, 0.28, 1.0))
	_apply_ember_spread(manager, target)

static func _apply_shocked(manager, target, rounds: int) -> void:
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if rounds <= 0:
		return
	StatusSystem.apply_status_rounds(manager._shocked_rounds_by_unit, target, rounds)
	target.show_status_text(GameText.text("battle.status.shocked", "Shocked"), Color(0.74, 0.9, 1.0, 1.0))

static func _apply_ember_spread(manager, target) -> void:
	var passive_count: int = manager._count_team_passive(manager.PASSIVE_EMBER_SPREAD)
	if passive_count <= 0:
		return
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	var radius := mini(2, 1 + int(ceil(float(maxi(0, passive_count - 1)) * 0.5)))
	var g = _grid(manager)
	for cell in g.get_cells_in_range(target.grid_pos, radius) if "map_radius" in g else g.get_cells_in_range_8(target.grid_pos, radius, 0):
		_grid(manager).set_cell_surface(cell, "fire")
	_grid(manager).draw_base_map()

static func _find_unit_by_instance_id(manager, unit_id: int):
	if unit_id <= 0:
		return null
	for unit in manager.all_units:
		if unit != null and is_instance_valid(unit) and unit.get_instance_id() == unit_id:
			return unit
	return null

# ═══════════════════════════════════════════════════════════════
#  兩段技能協定
# ═══════════════════════════════════════════════════════════════

static func is_two_phase_skill(skill) -> bool:
	return _is_skill_key(skill, SKILL_MAGE_TELEPORT)

## Phase 1：回傳第一階段可選格（傳送術 = 可被傳送的單位格）
static func get_phase1_cells(manager, caster, skill) -> Array:
	if _is_skill_key(skill, SKILL_MAGE_TELEPORT):
		var cells: Array = []
		var effective_range: int = manager._get_effective_skill_range(skill)
		var g = _grid(manager)
		for unit in manager.all_units:
			if unit == null or not is_instance_valid(unit) or not unit.is_alive:
				continue
			var dist: int = g.hex_distance(caster.grid_pos, unit.grid_pos) if "map_radius" in g else maxi(abs(caster.grid_pos.x - unit.grid_pos.x), abs(caster.grid_pos.y - unit.grid_pos.y))
			if dist <= effective_range:
				cells.append(unit.grid_pos)
		return cells
	return []

## Phase 1 → Phase 2 過渡：儲存中間資料至 manager._pending_two_phase_data，回傳第二階段可選格
## 回傳空陣列表示 Phase 1 選取無效，應取消
static func begin_phase2(manager, caster, skill, phase1_cell: Vector2i) -> Array:
	if _is_skill_key(skill, SKILL_MAGE_TELEPORT):
		var picked = _grid(manager).get_unit_on_cell(phase1_cell)
		if picked == null or not is_instance_valid(picked) or not picked.is_alive:
			return []
		manager._pending_two_phase_data = picked
		var g = _grid(manager)
		var cells: Array = g.get_cells_in_range(caster.grid_pos, manager._get_effective_skill_range(skill)) if "map_radius" in g else g.get_cells_in_range_8(caster.grid_pos, manager._get_effective_skill_range(skill), 0)
		var out: Array = []
		for cell in cells:
			if _grid(manager).get_unit_on_cell(cell) == null:
				out.append(cell)
		return out
	return []

## Phase 2：讀取 manager._pending_two_phase_data 執行技能
static func execute_two_phase(manager, caster, skill, final_cell: Vector2i) -> void:
	if _is_skill_key(skill, SKILL_MAGE_TELEPORT):
		var target_unit = manager._pending_two_phase_data
		if target_unit == null or not is_instance_valid(target_unit) or not target_unit.is_alive:
			return
		if not _grid(manager).is_valid_cell(final_cell):
			return
		if _grid(manager).get_unit_on_cell(final_cell) != null:
			return
		var from_cell: Vector2i = target_unit.grid_pos
		_grid(manager).set_unit_on_cell(from_cell, null)
		_grid(manager).set_unit_on_cell(final_cell, target_unit)
		await target_unit.move_to_cell(final_cell, _grid(manager).cell_to_world(final_cell), _grid(manager).get_cell_height(final_cell))
		await manager._try_trigger_seismic_guard_on_enter(target_unit)
		manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [final_cell])
		await manager.get_tree().create_timer(0.2).timeout

static func _is_skill_key(skill, key: String) -> bool:
	if skill == null:
		return false
	return String(skill.skill_name_key) == key
