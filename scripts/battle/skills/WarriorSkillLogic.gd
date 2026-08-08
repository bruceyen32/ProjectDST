extends RefCounted

const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")

static func _grid(manager):
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid

const SKILL_WARRIOR_IRON_PIN := "skill.warrior_iron_pin.name"
const SKILL_WARRIOR_PUSH := "skill.warrior_push.name"
const SKILL_WARRIOR_WALL_SENTENCE := "skill.warrior_wall_sentence.name"
const SKILL_WARRIOR_SHIELD_STEP := "skill.warrior_shield_step.name"
const SKILL_WARRIOR_SEISMIC_GUARD := "skill.warrior_seismic_guard.name"
const SKILL_WARRIOR_BREACH_HOOK := "skill.warrior_breach_hook.name"
const SKILL_WARRIOR_SHOULDER_CHARGE := "skill.warrior_shoulder_charge.name"
const SKILL_WARRIOR_HEAVY_SUPPRESSION := "skill.warrior_heavy_suppression.name"
const SKILL_WARRIOR_SWEEP := "skill.warrior_sweep.name"
const SKILL_WARRIOR_FORMATION_EXECUTION := "skill.warrior_formation_execution.name"
const SKILL_WARRIOR_CHALLENGE_ROAR := "skill.warrior_challenge_roar.name"
const SKILL_WARRIOR_SHIELD_STANCE := "skill.warrior_shield_stance.name"
const SKILL_WARRIOR_GUARD_OATH := "skill.warrior_guard_oath.name"
const SKILL_WARRIOR_LINE_COUNTER := "skill.warrior_line_counter.name"
const SKILL_WARRIOR_CLIFF_CRASH := "skill.warrior_cliff_crash.name"
const SKILL_WARRIOR_CLIFF_EXECUTION := "skill.warrior_cliff_execution.name"
const SKILL_WARRIOR_ANCHOR_ROAR := "skill.warrior_anchor_roar.name"

## 在通用傷害迴圈中判斷是否跳過這個目標
static func should_skip_damage_target(manager, caster, skill, target) -> bool:
	if _is_skill_key(skill, SKILL_WARRIOR_WALL_SENTENCE):
		return not manager._is_unit_adjacent_to_wall(target.grid_pos)
	return false

static func execute(manager, caster, skill, target_cell: Vector2i) -> bool:
	if _is_skill_key(skill, SKILL_WARRIOR_ANCHOR_ROAR):
		var g = _grid(manager)
		var cells: Array = [caster.grid_pos]
		cells.append_array(g.get_neighbors(caster.grid_pos) if "map_radius" in g else g.get_cells_in_range_8(caster.grid_pos, 1, 1))
		for cell in cells:
			var ally = g.get_unit_on_cell(cell)
			if ally == null or not is_instance_valid(ally) or not ally.is_alive or ally.data == null or ally.data.team != caster.data.team:
				continue
			StatusSystem.apply_timed_status(manager, StatusSystem.STATUS_ANCHOR, manager._anchor_rounds_by_unit, ally, StatusSystem.EXPIRES_SOURCE_TURN_START, caster)
			manager._anchor_charges_by_unit[ally.get_instance_id()] = 1
			manager._anchor_source_by_unit[ally.get_instance_id()] = caster.get_instance_id()
			ally.show_status_text(GameText.text("battle.status.anchor", "Anchored"), Color(0.72, 0.62, 1.0, 1.0))
		manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, cells)
		await manager.get_tree().create_timer(0.2).timeout
		return true
	if _is_skill_key(skill, SKILL_WARRIOR_CLIFF_EXECUTION):
		await _execute_cliff_execution(manager, caster, skill, target_cell)
		return true
	if _is_skill_key(skill, SKILL_WARRIOR_GUARD_OATH):
		var protected_unit = _grid(manager).get_unit_on_cell(target_cell)
		if protected_unit != null and is_instance_valid(protected_unit) and protected_unit.is_alive and protected_unit.data != null and caster.data != null and protected_unit.data.team == caster.data.team and protected_unit != caster:
			var guardian_id: int = caster.get_instance_id()
			manager._guard_oath_target_by_guardian[guardian_id] = protected_unit.get_instance_id()
			manager._guard_oath_ratio_by_guardian[guardian_id] = manager._get_warrior_tuning_float("guard_oath", "transfer_ratio", 0.5)
			# 守護誓言是一次觸發型護衛，不因回合推進自然失效；
			# 此旗標只表示尚保有一次可分攤傷害的觸發次數。
			StatusSystem.apply_status_rounds(manager._guard_oath_rounds_by_guardian, caster, 1)
			protected_unit.show_status_text(GameText.text("battle.status.guard_oath", "Guard Oath"), Color(0.72, 0.9, 1.0, 1.0))
			manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [target_cell])
			await manager.get_tree().create_timer(0.2).timeout
		return true
	if _is_skill_key(skill, SKILL_WARRIOR_LINE_COUNTER):
		StatusSystem.apply_timed_status(manager, StatusSystem.STATUS_LINE_COUNTER, manager._line_counter_rounds_by_unit, caster, StatusSystem.EXPIRES_SOURCE_TURN_START, caster)
		caster.show_status_text(GameText.text("battle.status.line_counter", "Hold Line"), Color(0.9, 0.86, 0.5, 1.0))
		manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [caster.grid_pos])
		await manager.get_tree().create_timer(0.2).timeout
		return true
	if _is_skill_key(skill, SKILL_WARRIOR_CHALLENGE_ROAR):
		var target = _grid(manager).get_unit_on_cell(target_cell)
		if target != null and is_instance_valid(target) and target.is_alive:
			manager.apply_taunt(caster, target, 1)
			manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [target_cell])
			await manager.get_tree().create_timer(0.2).timeout
		return true
	if _is_skill_key(skill, SKILL_WARRIOR_SHIELD_STANCE):
		StatusSystem.apply_timed_status(manager, StatusSystem.STATUS_GUARD, manager._guard_rounds_by_unit, caster, StatusSystem.EXPIRES_SOURCE_TURN_START, caster)
		caster.show_status_text(GameText.text("battle.status.guard", "Guard"), Color(0.62, 0.87, 1.0, 1.0))
		manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [caster.grid_pos])
		await manager.get_tree().create_timer(0.2).timeout
		return true
	if _is_skill_key(skill, SKILL_WARRIOR_SHOULDER_CHARGE):
		await _execute_shoulder_charge(manager, caster, skill, target_cell)
		return true
	if _is_skill_key(skill, SKILL_WARRIOR_SHIELD_STEP):
		await _execute_phalanx_exchange(manager, caster, skill, target_cell)
		return true
	if _is_skill_key(skill, SKILL_WARRIOR_BREACH_HOOK):
		await _execute_breach_hook(manager, caster, skill, target_cell)
		return true
	if _is_skill_key(skill, SKILL_WARRIOR_SEISMIC_GUARD):
		StatusSystem.apply_status_rounds(manager._counter_rounds_by_unit, caster, 1)
		caster.show_status_text(GameText.text("battle.status.counter", "Counter"), Color(1.0, 0.95, 0.55, 1.0))
	return false

static func apply_on_hit_status(manager, caster, skill, target) -> void:
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if _is_skill_key(skill, SKILL_WARRIOR_BREACH_HOOK):
		StatusSystem.apply_off_balance(manager, target)
		target.show_status_text(GameText.text("battle.status.off_balance", "Off Balance"), Color(1.0, 0.82, 0.5, 1.0))
		manager._interrupt_unit_action(target)
	if manager._skill_has_tag(skill, manager.TAG_DISPLACE):
		var extra_off_balance: int = manager._count_team_passive(manager.PASSIVE_SHOVE_STAGGER)
		if extra_off_balance > 0:
			StatusSystem.apply_off_balance(manager, target)
			target.show_status_text(GameText.text("battle.status.off_balance", "Off Balance"), Color(1.0, 0.82, 0.5, 1.0))
	if _is_skill_key(skill, SKILL_WARRIOR_IRON_PIN):
		StatusSystem.apply_timed_status(manager, StatusSystem.STATUS_ROOT, manager._root_rounds_by_unit, target, StatusSystem.EXPIRES_TARGET_TURN_END_AFTER_ACTION, caster)
		manager._apply_iron_pin_zone_lock(target.grid_pos)
		target.show_status_text(GameText.text("battle.status.root", "Root"), Color(1.0, 0.75, 0.52, 1.0))
		return
	if _is_skill_key(skill, SKILL_WARRIOR_HEAVY_SUPPRESSION):
		StatusSystem.clear_timed_status(manager, StatusSystem.STATUS_OFF_BALANCE, target)
		StatusSystem.apply_timed_status(manager, StatusSystem.STATUS_ROOT, manager._root_rounds_by_unit, target, StatusSystem.EXPIRES_TARGET_TURN_END_AFTER_ACTION, caster)
		target.show_status_text(GameText.text("battle.status.root", "Root"), Color(1.0, 0.75, 0.52, 1.0))
		return
	if _is_skill_key(skill, SKILL_WARRIOR_SWEEP):
		if StatusSystem.get_status_rounds(manager._off_balance_rounds_by_unit, target) > 0:
			manager.apply_ap_max_penalty(target, 1, 1)
		return
	if _is_skill_key(skill, SKILL_WARRIOR_FORMATION_EXECUTION):
		StatusSystem.clear_timed_status(manager, StatusSystem.STATUS_OFF_BALANCE, target)
		return
	if _is_skill_key(skill, SKILL_WARRIOR_WALL_SENTENCE):
		StatusSystem.apply_status_rounds(manager._stun_rounds_by_unit, target, 1)
		target.show_status_text(GameText.text("battle.status.stun", "Stun"), Color(1.0, 0.93, 0.52, 1.0))

static func filter_targetable_cells(manager, caster, skill, cells: Array) -> Array:
	if _is_skill_key(skill, SKILL_WARRIOR_SHOULDER_CHARGE):
		return get_shoulder_charge_targetable_cells(manager, caster, skill)
	if _is_skill_key(skill, SKILL_WARRIOR_SHIELD_STANCE):
		return [caster.grid_pos]
	if _is_skill_key(skill, SKILL_WARRIOR_GUARD_OATH):
		return cells.filter(func(cell):
			var target = _grid(manager).get_unit_on_cell(cell)
			return target != null and target.is_alive and target != caster and target.data != null and caster.data != null and target.data.team == caster.data.team
		)
	if _is_skill_key(skill, SKILL_WARRIOR_LINE_COUNTER):
		return [caster.grid_pos]
	if _is_skill_key(skill, SKILL_WARRIOR_PUSH):
		return cells.filter(func(cell):
			return manager.can_target_with_height(caster.grid_pos, cell, 0, 1)
		)
	if _is_skill_key(skill, SKILL_WARRIOR_ANCHOR_ROAR):
		return [caster.grid_pos]
	if _is_skill_key(skill, SKILL_WARRIOR_CLIFF_EXECUTION):
		return cells.filter(func(cell):
			var target = _grid(manager).get_unit_on_cell(cell)
			return target != null and target.is_alive and target.data != null and caster.data != null \
				and target.data.team != caster.data.team and get_cliff_execution_push_cell(manager, caster, target) != Vector2i(-9999, -9999)
		)
	if _is_skill_key(skill, SKILL_WARRIOR_HEAVY_SUPPRESSION) or _is_skill_key(skill, SKILL_WARRIOR_FORMATION_EXECUTION):
		return cells.filter(func(cell):
			var target = _grid(manager).get_unit_on_cell(cell)
			return target != null and target != caster and target.data != null and caster.data != null \
				and target.data.team != caster.data.team \
				and StatusSystem.get_status_rounds(manager._off_balance_rounds_by_unit, target) > 0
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

static func try_intercept_line_departure(manager, moved_unit, from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if moved_unit == null or not is_instance_valid(moved_unit) or not moved_unit.is_alive or moved_unit.data == null:
		return false
	for guard in manager.all_units:
		if guard == null or not is_instance_valid(guard) or not guard.is_alive or guard.data == null:
			continue
		if guard.data.team == moved_unit.data.team:
			continue
		if StatusSystem.get_status_rounds(manager._line_counter_rounds_by_unit, guard) <= 0:
			continue
		if not _is_adjacent(manager, guard.grid_pos, from_cell) or _is_adjacent(manager, guard.grid_pos, to_cell):
			continue
		manager._line_counter_rounds_by_unit.erase(guard.get_instance_id())
		# AI 每回合可嘗試多個決策；攔下第一步後，封鎖其本回合的
		# 後續主動移動，避免同一單位立即用第二個決策繞過守線。
		manager._line_counter_movement_blocked_by_unit[moved_unit.get_instance_id()] = true
		var damage: int = int(guard.data.get_effective_attack() * manager._get_warrior_tuning_float("line_counter", "damage_multiplier", 0.6))
		await CombatResolver.apply_combat_damage(manager, guard, moved_unit, damage)
		guard.show_status_text(GameText.text("battle.status.line_counter", "Hold Line"), Color(0.9, 0.86, 0.5, 1.0))
		return true
	return false

static func _is_adjacent(manager, a: Vector2i, b: Vector2i) -> bool:
	if manager.hex_grid != null:
		return manager.hex_grid.hex_distance(a, b) == 1
	return maxi(abs(a.x - b.x), abs(a.y - b.y)) == 1

## 破陣肩撞是單位指定的近戰突進；不使用遠程高地射程或遠程視線規則。
static func get_shoulder_charge_targetable_cells(manager, caster, skill) -> Array:
	var result: Array = []
	if caster == null or not is_instance_valid(caster) or caster.data == null:
		return result
	var g = _grid(manager)
	for cell in g.get_cells_in_range(caster.grid_pos, int(skill.range), 1):
		var target = g.get_unit_on_cell(cell)
		if target == null or not is_instance_valid(target) or not target.is_alive or target.data == null:
			continue
		if target.data.team == caster.data.team:
			continue
		# 肩撞是平地衝陣：不可向上撞入高地，只允許向下一層切入。
		if not manager.can_target_with_height(caster.grid_pos, target.grid_pos, 0, 1):
			continue
		if get_shoulder_charge_landing_cell(manager, caster, target) != Vector2i(-9999, -9999):
			result.append(cell)
	return result

static func get_shoulder_charge_landing_cell(manager, caster, target) -> Vector2i:
	if caster == null or target == null or not is_instance_valid(caster) or not is_instance_valid(target):
		return Vector2i(-9999, -9999)
	var g = _grid(manager)
	var raw_dir := Vector2i(sign(target.grid_pos.x - caster.grid_pos.x), sign(target.grid_pos.y - caster.grid_pos.y))
	var direction := HexGrid.snap_to_hex_dir(raw_dir) if "map_radius" in g else raw_dir
	if direction == Vector2i.ZERO:
		return Vector2i(-9999, -9999)
	var landing: Vector2i = target.grid_pos - direction
	if landing == caster.grid_pos:
		return landing
	if not g.is_valid_cell(landing):
		return Vector2i(-9999, -9999)
	if g.get_cell_height(landing) > g.get_cell_height(caster.grid_pos):
		return Vector2i(-9999, -9999)
	if not g.can_traverse(caster.grid_pos, landing, caster):
		return Vector2i(-9999, -9999)
	return landing

static func _execute_shoulder_charge(manager, caster, skill, target_cell: Vector2i) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	var target = _grid(manager).get_unit_on_cell(target_cell)
	if target == null or not is_instance_valid(target) or not target.is_alive or target.data == null or caster.data == null:
		return
	if target.data.team == caster.data.team:
		return
	if not manager.can_target_with_height(caster.grid_pos, target.grid_pos, 0, 1):
		return
	var landing: Vector2i = get_shoulder_charge_landing_cell(manager, caster, target)
	if landing == Vector2i(-9999, -9999):
		return
	var origin: Vector2i = caster.grid_pos
	if landing != origin:
		_grid(manager).set_unit_on_cell(origin, null)
		_grid(manager).set_unit_on_cell(landing, caster)
		await caster.move_to_cell(landing, _grid(manager).cell_to_world(landing), _grid(manager).get_cell_height(landing))
	if not is_instance_valid(target) or not target.is_alive:
		return
	var result: Dictionary = await manager._apply_knockback(target, caster.grid_pos, 1, caster)
	if bool(result.get("collided", false)) or int(result.get("fall_height", 0)) > 0:
		StatusSystem.apply_off_balance(manager, target)
		target.show_status_text(GameText.text("battle.status.off_balance", "Off Balance"), Color(1.0, 0.82, 0.5, 1.0))
	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [target_cell])
	await manager.get_tree().create_timer(0.2).timeout

static func _execute_cliff_execution(manager, caster, skill, target_cell: Vector2i) -> void:
	var target = _grid(manager).get_unit_on_cell(target_cell)
	if target == null or not is_instance_valid(target) or not target.is_alive or target.data == null or caster.data == null:
		return
	if target.data.team == caster.data.team or get_cliff_execution_push_cell(manager, caster, target) == Vector2i(-9999, -9999):
		return
	var g = _grid(manager)
	var fall_height: int = g.get_cell_height(caster.grid_pos) - g.get_cell_height(target_cell)
	# 先清出落點，再讓戰士直接躍至敵人原格；此主動跳斬不套用墜落傷害或失衡。
	await manager._apply_knockback(target, caster.grid_pos, 1, caster)
	if not is_instance_valid(target) or target.grid_pos == target_cell:
		return
	var origin: Vector2i = caster.grid_pos
	g.set_unit_on_cell(origin, null)
	g.set_unit_on_cell(target_cell, caster)
	await caster.move_to_cell(target_cell, g.cell_to_world(target_cell), g.get_cell_height(target_cell))
	await manager._apply_surface_on_enter_effects(caster, false)
	if not is_instance_valid(caster) or not caster.is_alive:
		return
	var height_multiplier: float = manager._get_warrior_tuning_float("cliff_execution", "damage_multiplier_per_height", 0.5)
	var damage: int = int(skill.base_damage + caster.data.get_effective_attack() * (skill.damage_multiplier + float(fall_height) * height_multiplier))
	if is_instance_valid(target) and target.is_alive:
		await CombatResolver.apply_combat_damage(manager, caster, target, damage, false, Color(0.9, 0.48, 0.28, 1.0), skill)
	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [target_cell])
	await manager.get_tree().create_timer(0.2).timeout

## 崖落衝撞只回應一般跳下，不與斷崖裁決的單體跳斬疊加。
static func try_trigger_cliff_crash_on_jump_down(manager, caster, origin_cell: Vector2i, landing_cell: Vector2i) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive or caster.data == null:
		return
	if not manager._unit_has_skill_key(caster, SKILL_WARRIOR_CLIFF_CRASH):
		return
	var g = _grid(manager)
	var fall_height: int = g.get_cell_height(origin_cell) - g.get_cell_height(landing_cell)
	if fall_height < 2:
		return
	caster.show_status_text(GameText.text("battle.status.cliff_crash", "Cliff Crash"), Color(0.92, 0.48, 0.28, 1.0))
	var base_damage: int = manager._get_warrior_tuning_int("cliff_crash", "base_damage", 8)
	var per_height_multiplier: float = manager._get_warrior_tuning_float("cliff_crash", "damage_multiplier_per_height", 0.3)
	var damage: int = int(base_damage + caster.data.get_effective_attack() * float(fall_height) * per_height_multiplier)
	var targets: Array = []
	for cell in g.get_neighbors(landing_cell):
		var target = g.get_unit_on_cell(cell)
		if target != null and is_instance_valid(target) and target.is_alive and target.data != null and target.data.team != caster.data.team:
			targets.append(target)
	for target in targets:
		if not is_instance_valid(target) or not target.is_alive:
			continue
		var hit_result: Dictionary = await CombatResolver.apply_combat_damage(manager, caster, target, damage, true, Color(0.92, 0.48, 0.28, 1.0))
		var displaced_target = hit_result.get("final_target", target)
		if is_instance_valid(displaced_target) and displaced_target.is_alive and manager._can_displace_target(displaced_target):
			await manager._apply_knockback(displaced_target, landing_cell, 1, caster)

static func get_cliff_execution_push_cell(manager, caster, target) -> Vector2i:
	if caster == null or target == null or not is_instance_valid(caster) or not is_instance_valid(target):
		return Vector2i(-9999, -9999)
	var g = _grid(manager)
	if g.get_cell_height(caster.grid_pos) - g.get_cell_height(target.grid_pos) < 2:
		return Vector2i(-9999, -9999)
	var raw_dir := Vector2i(sign(target.grid_pos.x - caster.grid_pos.x), sign(target.grid_pos.y - caster.grid_pos.y))
	var direction := HexGrid.snap_to_hex_dir(raw_dir) if "map_radius" in g else raw_dir
	var push_cell: Vector2i = target.grid_pos + direction
	if direction == Vector2i.ZERO or not g.is_valid_cell(push_cell) or g.is_obstacle_cell(push_cell):
		return Vector2i(-9999, -9999)
	if g.get_unit_on_cell(push_cell) != null or g.get_cell_terrain_variant(push_cell) in ["chasm", "deep_water"]:
		return Vector2i(-9999, -9999)
	if g.get_cell_height(push_cell) > g.get_cell_height(target.grid_pos):
		return Vector2i(-9999, -9999)
	return push_cell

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

## 斷崖裁決是由高往低的跳斬，不能套用一般近戰最多跨一層的篩選。
static func bypasses_generic_melee_height_filter(skill) -> bool:
	return _is_skill_key(skill, SKILL_WARRIOR_CLIFF_EXECUTION)
