extends RefCounted

const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")

static func _grid(manager):
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid

const SKILL_WARRIOR_IRON_PIN := "skill.warrior_iron_pin.name"
const SKILL_WARRIOR_WALL_SENTENCE := "skill.warrior_wall_sentence.name"
const SKILL_WARRIOR_SHIELD_STEP := "skill.warrior_shield_step.name"
const SKILL_WARRIOR_SEISMIC_GUARD := "skill.warrior_seismic_guard.name"
const SKILL_WARRIOR_WALL_RAISE := "skill.warrior_wall_raise.name"
const SKILL_WARRIOR_BREACH_HOOK := "skill.warrior_breach_hook.name"

## 在通用傷害迴圈中判斷是否跳過這個目標
static func should_skip_damage_target(manager, caster, skill, target) -> bool:
	if _is_skill_key(skill, SKILL_WARRIOR_WALL_SENTENCE):
		return not manager._is_unit_adjacent_to_wall(target.grid_pos)
	return false

static func execute(manager, caster, skill, target_cell: Vector2i) -> bool:
	if _is_skill_key(skill, SKILL_WARRIOR_SHIELD_STEP):
		await _execute_phalanx_exchange(manager, caster, skill, target_cell)
		return true
	if _is_skill_key(skill, SKILL_WARRIOR_BREACH_HOOK):
		await _execute_breach_hook(manager, caster, skill, target_cell)
		return true
	if _is_skill_key(skill, SKILL_WARRIOR_WALL_RAISE):
		await _execute_wall_raise(manager, caster, skill, target_cell)
		return true
	if _is_skill_key(skill, SKILL_WARRIOR_SEISMIC_GUARD):
		StatusSystem.apply_status_rounds(manager._counter_rounds_by_unit, caster, 1)
		caster.show_status_text(GameText.text("battle.status.counter", "Counter"), Color(1.0, 0.95, 0.55, 1.0))
	return false

static func apply_on_hit_status(manager, _caster, skill, target) -> void:
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if _is_skill_key(skill, SKILL_WARRIOR_BREACH_HOOK):
		StatusSystem.apply_status_rounds(manager._off_balance_rounds_by_unit, target, 1)
		target.show_status_text(GameText.text("battle.status.off_balance", "Off Balance"), Color(1.0, 0.82, 0.5, 1.0))
		manager._interrupt_unit_action(target)
	if manager._skill_has_tag(skill, manager.TAG_DISPLACE):
		var extra_off_balance: int = manager._count_team_passive(manager.PASSIVE_SHOVE_STAGGER)
		if extra_off_balance > 0:
			StatusSystem.apply_status_rounds(manager._off_balance_rounds_by_unit, target, extra_off_balance)
			target.show_status_text(GameText.text("battle.status.off_balance", "Off Balance"), Color(1.0, 0.82, 0.5, 1.0))
	if _is_skill_key(skill, SKILL_WARRIOR_IRON_PIN):
		StatusSystem.apply_status_rounds(manager._root_rounds_by_unit, target, 1)
		manager._apply_iron_pin_zone_lock(target.grid_pos)
		target.show_status_text(GameText.text("battle.status.root", "Root"), Color(1.0, 0.75, 0.52, 1.0))
		return
	if _is_skill_key(skill, SKILL_WARRIOR_WALL_SENTENCE):
		StatusSystem.apply_status_rounds(manager._stun_rounds_by_unit, target, 1)
		target.show_status_text(GameText.text("battle.status.stun", "Stun"), Color(1.0, 0.93, 0.52, 1.0))

static func filter_targetable_cells(manager, caster, skill, cells: Array) -> Array:
	if _is_skill_key(skill, SKILL_WARRIOR_WALL_RAISE):
		return cells.filter(func(cell):
			return _grid(manager).is_valid_cell(cell) and not _grid(manager).is_obstacle_cell(cell) and _grid(manager).get_unit_on_cell(cell) == null
		)
	if _is_skill_key(skill, SKILL_WARRIOR_WALL_SENTENCE):
		return cells.filter(func(cell):
			var target = _grid(manager).get_unit_on_cell(cell)
			if target == null or target == caster:
				return false
			if target.data == null or caster.data == null:
				return false
			if target.data.team == caster.data.team:
				return false
			return manager._is_unit_adjacent_to_wall(cell)
		)
	return cells

static func _execute_phalanx_exchange(manager, caster, skill, target_cell: Vector2i) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	var target = _grid(manager).get_unit_on_cell(target_cell)
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if target.data.team != caster.data.team:
		return
	if target == caster:
		return

	var caster_cell = caster.grid_pos
	var ally_cell = target.grid_pos
	_grid(manager).set_unit_on_cell(caster_cell, target)
	_grid(manager).set_unit_on_cell(ally_cell, caster)
	await target.move_to_cell(caster_cell, _grid(manager).cell_to_world(caster_cell), _grid(manager).get_cell_height(caster_cell))
	await caster.move_to_cell(ally_cell, _grid(manager).cell_to_world(ally_cell), _grid(manager).get_cell_height(ally_cell))
	manager._damage_transfer_target_by_guardian[caster.get_instance_id()] = target.get_instance_id()
	StatusSystem.apply_status_rounds(manager._damage_transfer_rounds_by_guardian, caster, 1)
	target.show_status_text(GameText.text("battle.status.link", "Linked"), Color(0.75, 0.92, 1.0, 1.0))
	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [target_cell])
	await manager.get_tree().create_timer(0.2).timeout

static func _execute_wall_raise(manager, caster, skill, target_cell: Vector2i) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	if not _grid(manager).is_valid_cell(target_cell):
		return
	if _grid(manager).is_obstacle_cell(target_cell):
		return
	if _grid(manager).get_unit_on_cell(target_cell) != null:
		return
	var wall_hp: int = manager._get_warrior_tuning_int("wall_raise", "wall_hp", 2)
	var wall_rounds: int = manager._get_warrior_tuning_int("wall_raise", "duration_rounds", 3)
	_grid(manager).set_spawned_wall(target_cell, wall_hp, wall_rounds)
	_grid(manager).draw_base_map()
	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [target_cell])
	await manager.get_tree().create_timer(0.2).timeout

static func _execute_breach_hook(manager, caster, skill, target_cell: Vector2i) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	var target = _grid(manager).get_unit_on_cell(target_cell)
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if target.data == null or caster.data == null:
		return
	if target.data.team == caster.data.team:
		return

	await manager._play_projectile(
		_grid(manager).cell_to_world(caster.grid_pos),
		_grid(manager).cell_to_world(target_cell),
		Color(0.88, 0.86, 0.82, 1.0),
		900.0
	)

	var dmg = int(skill.base_damage + caster.data.get_effective_attack() * float(skill.damage_multiplier))
	var hit_result: Dictionary = await CombatResolver.apply_combat_damage(manager, caster, target, dmg, true)
	var displaced_target = hit_result.get("final_target", target)
	apply_on_hit_status(manager, caster, skill, displaced_target)
	if is_instance_valid(displaced_target) and displaced_target.is_alive and manager._can_displace_target(displaced_target):
		await _pull_target_toward_caster_front(manager, caster, displaced_target)

	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [target_cell])
	await manager.get_tree().create_timer(0.2).timeout

static func _pull_target_toward_caster_front(manager, caster, target) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if caster.grid_pos == target.grid_pos:
		return

	var g = _grid(manager)
	if "map_radius" in g:
		await _pull_target_toward_caster_front_hex(manager, g, caster, target)
		return

	var dir_to_target = Vector2i(
		sign(target.grid_pos.x - caster.grid_pos.x),
		sign(target.grid_pos.y - caster.grid_pos.y)
	)
	if dir_to_target == Vector2i.ZERO:
		return
	var front_cell = caster.grid_pos + dir_to_target
	if target.grid_pos == front_cell:
		return

	var current = target.grid_pos
	while current != front_cell:
		var next = current - dir_to_target
		if next == caster.grid_pos:
			break
		if not g.is_valid_cell(next):
			break
		if g.is_obstacle_cell(next):
			break
		var occupant = g.get_unit_on_cell(next)
		if occupant != null and occupant != target:
			break
		if not g.can_traverse(current, next, target):
			break

		g.set_unit_on_cell(current, null)
		g.set_unit_on_cell(next, target)
		current = next
		await target.move_to_cell(current, g.cell_to_world(current), g.get_cell_height(current))
		await manager._try_trigger_seismic_guard_on_enter(target)
		await manager._apply_surface_on_enter_effects(target, false)
		if not is_instance_valid(target) or not target.is_alive:
			break

static func _pull_target_toward_caster_front_hex(manager, g, caster, target) -> void:
	var dir_to_target = Vector2i(
		sign(target.grid_pos.x - caster.grid_pos.x),
		sign(target.grid_pos.y - caster.grid_pos.y)
	)
	if dir_to_target == Vector2i.ZERO:
		return
	var front_cell = caster.grid_pos + dir_to_target
	if not g.is_valid_cell(front_cell) or target.grid_pos == front_cell:
		return
	var path = g.find_path(target.grid_pos, front_cell, target)
	if path.is_empty():
		return
	for step in path:
		if not g.is_valid_cell(step):
			break
		if g.is_obstacle_cell(step):
			break
		var occupant = g.get_unit_on_cell(step)
		if occupant != null and occupant != target:
			break
		g.set_unit_on_cell(target.grid_pos, null)
		g.set_unit_on_cell(step, target)
		target.grid_pos = step
		await target.move_to_cell(step, g.cell_to_world(step), g.get_cell_height(step))
		await manager._try_trigger_seismic_guard_on_enter(target)
		await manager._apply_surface_on_enter_effects(target, false)
		if not is_instance_valid(target) or not target.is_alive:
			break

# ═══════════════════════════════════════════════════════════════
#  地震證銀
# ═══════════════════════════════════════════════════════════════

static func try_trigger_seismic_guard_on_enter(manager, moved_unit) -> bool:
	if moved_unit == null or not is_instance_valid(moved_unit) or not moved_unit.is_alive:
		return false
	if moved_unit.data == null:
		return false
	var triggered := false
	for guard in manager.all_units:
		if guard == null or not is_instance_valid(guard) or not guard.is_alive:
			continue
		if guard == moved_unit:
			continue
		if guard.data == null or guard.data.team == moved_unit.data.team:
			continue
		if StatusSystem.get_status_rounds(manager._counter_rounds_by_unit, guard) <= 0:
			continue
		var g = _grid(manager)
		if "map_radius" in g:
			if g.hex_distance(guard.grid_pos, moved_unit.grid_pos) > 1:
				continue
		else:
			if maxi(abs(guard.grid_pos.x - moved_unit.grid_pos.x), abs(guard.grid_pos.y - moved_unit.grid_pos.y)) > 1:
				continue
		await _trigger_seismic_guard_burst(manager, guard)
		triggered = true
		if not is_instance_valid(moved_unit) or not moved_unit.is_alive:
			break
	return triggered

static func _trigger_seismic_guard_burst(manager, guard) -> void:
	if guard == null or not is_instance_valid(guard) or not guard.is_alive:
		return
	if guard.data == null:
		return
	if StatusSystem.get_status_rounds(manager._counter_rounds_by_unit, guard) <= 0:
		return

	StatusSystem.clear_counter_rounds(manager, guard)
	guard.show_status_text(GameText.text("battle.status.counter", "Counter"), Color(1.0, 0.95, 0.55, 1.0))
	var guard_skill_damage: Dictionary = _get_warrior_seismic_guard_damage_profile(manager)
	var fallback_base: int = manager._get_warrior_tuning_int("seismic_guard", "fallback_base_damage", 18)
	var fallback_multiplier: float = manager._get_warrior_tuning_float("seismic_guard", "fallback_damage_multiplier", 0.5)
	var base_damage := int(guard_skill_damage.get("base_damage", fallback_base))
	var damage_multiplier := float(guard_skill_damage.get("damage_multiplier", fallback_multiplier))

	var g = _grid(manager)
	var targets: Array = []
	var adjacent_cells = g.get_neighbors(guard.grid_pos) if "map_radius" in g else g.get_cells_in_range_8(guard.grid_pos, 1, 0)
	for cell in adjacent_cells:
		var unit = g.get_unit_on_cell(cell)
		if unit == null or not is_instance_valid(unit) or not unit.is_alive:
			continue
		if unit.data == null or unit.data.team == guard.data.team:
			continue
		targets.append(unit)

	for target in targets:
		if target == null or not is_instance_valid(target) or not target.is_alive:
			continue
		await CombatResolver.apply_seismic_guard_burst_hit(
			manager,
			guard,
			target,
			base_damage,
			damage_multiplier,
			_get_seismic_guard_knockback_force(manager)
		)

	await manager.get_tree().create_timer(0.1).timeout

static func _get_seismic_guard_knockback_force(manager) -> int:
	var base_force: int = manager._get_warrior_tuning_int("seismic_guard", "base_knockback_force", 1)
	var extension: int = manager._count_team_passive(manager.PASSIVE_SHOVE_EXTENSION)
	return base_force + maxi(0, extension)

static func _get_warrior_seismic_guard_damage_profile(manager) -> Dictionary:
	var skill = SkillDataCsvLoader.load_skill("warrior_seismic_guard")
	var fallback_base: int = manager._get_warrior_tuning_int("seismic_guard", "fallback_base_damage", 18)
	var fallback_multiplier: float = manager._get_warrior_tuning_float("seismic_guard", "fallback_damage_multiplier", 0.5)
	if skill == null:
		return {
			"base_damage": fallback_base,
			"damage_multiplier": fallback_multiplier,
		}
	return {
		"base_damage": int(skill.base_damage),
		"damage_multiplier": float(skill.damage_multiplier),
	}

static func _is_skill_key(skill, key: String) -> bool:
	if skill == null:
		return false
	return String(skill.skill_name_key) == key
