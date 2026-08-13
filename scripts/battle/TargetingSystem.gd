extends RefCounted

static func _grid(manager):
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid

static func get_skill_targetable_cells(manager, caster, skill) -> Array:
	# 自身技能的射程為 0；通用 range 查詢預設從距離 1 開始，
	# 因此必須在進入該查詢前直接回傳施放者格，否則選取流程沒有可點目標。
	if caster == null or not is_instance_valid(caster) or skill == null:
		return []
	if skill.target_type == SkillData.TargetType.SELF:
		return [caster.grid_pos]
	var base_range = manager._get_effective_skill_range(skill)
	var query_range = base_range
	if manager._is_ranged_skill(skill):
		query_range += manager._get_max_downhill_range_bonus(caster.grid_pos)
	var cells: Array = []
	if skill.effect_pattern == SkillData.EffectPattern.FRONT_SWEEP_3:
		cells = _grid(manager).get_cells_in_range(caster.grid_pos, query_range)
	else:
		cells = _grid(manager).get_cells_in_range_8(caster.grid_pos, query_range)

	if manager._is_ranged_skill(skill):
		cells = cells.filter(func(cell):
			return manager._is_in_effective_range_with_high_ground_bonus(caster.grid_pos, cell, base_range)
		)
		cells = cells.filter(func(cell):
			return has_skill_target_line_of_sight(manager, caster, skill, cell)
		)
	elif not manager._skill_bypasses_generic_melee_height_filter(caster, skill):
		cells = cells.filter(func(cell):
			return manager._can_melee_target_from_cell(caster.grid_pos, cell)
		)

	if _uses_linear_trajectory_skill(skill):
		cells = cells.filter(func(cell):
			return has_skill_target_line_of_sight(manager, caster, skill, cell)
		)

	return cells

## 預備施放時顯示技能的完整距離框；實際可點擊目標仍由 get_skill_targetable_cells 決定。
static func get_skill_range_preview_cells(manager, caster, skill) -> Array:
	if caster == null or not is_instance_valid(caster) or skill == null:
		return []
	var g = _grid(manager)
	if skill.target_type == SkillData.TargetType.SELF:
		return [caster.grid_pos]
	var range: int = manager._get_effective_skill_range(skill)
	if skill.effect_pattern == SkillData.EffectPattern.FRONT_SWEEP_3:
		return g.get_cells_in_range(caster.grid_pos, range, 1)
	if manager._is_ranged_skill(skill):
		range += manager._get_max_downhill_range_bonus(caster.grid_pos)
	return g.get_cells_in_range_8(caster.grid_pos, range, 1)

static func has_skill_target_line_of_sight(manager, caster, skill, target_cell: Vector2i) -> bool:
	if caster == null or skill == null:
		return false
	if skill.ignore_line_of_sight:
		return true
	if skill.can_target_empty_cell:
		return _grid(manager).has_linear_trajectory_line_of_sight(caster.grid_pos, target_cell)
	return _grid(manager).has_ranged_target_line_of_sight(caster.grid_pos, target_cell)

static func get_skill_affected_cells(manager, caster, skill, target_cell: Vector2i) -> Array:
	var area_bonus: int = manager._get_effective_area_bonus(skill)
	var effective_range: int = manager._get_effective_skill_range(skill)
	if skill.target_type == SkillData.TargetType.LINE:
		return get_line_skill_cells(manager, caster.grid_pos, target_cell, effective_range)
	if skill.effect_pattern == SkillData.EffectPattern.FRONT_SWEEP_3:
		return get_front_sweep_cells(manager, caster.grid_pos, target_cell, area_bonus)
	if skill.area_radius > 0:
		return _grid(manager).get_cells_in_range_8(target_cell, skill.area_radius + area_bonus, 0)
	return [target_cell]

static func _snap_direction(manager, raw_dir: Vector2i) -> Vector2i:
	if raw_dir == Vector2i.ZERO:
		return Vector2i.ZERO
	if manager.hex_grid != null:
		return HexGrid.snap_to_hex_dir(raw_dir)
	return raw_dir

static func get_line_skill_cells(manager, origin_cell: Vector2i, target_cell: Vector2i, max_range: int) -> Array:
	var direction = _snap_direction(manager, Vector2i(
		sign(target_cell.x - origin_cell.x),
		sign(target_cell.y - origin_cell.y)
	))
	if direction == Vector2i.ZERO:
		return []

	var end_cell = origin_cell + direction * max_range
	var line_cells: Array = _grid(manager).get_line_cells(origin_cell, end_cell)
	if line_cells.is_empty():
		return []

	line_cells.remove_at(0)
	return line_cells

static func get_front_sweep_cells(manager, origin_cell: Vector2i, target_cell: Vector2i, extra_radius: int = 0) -> Array:
	var direction = _snap_direction(manager, Vector2i(
		sign(target_cell.x - origin_cell.x),
		sign(target_cell.y - origin_cell.y)
	))
	if direction == Vector2i.ZERO:
		return []
	if manager.hex_grid != null:
		var neighbors: Array[Vector2i] = _grid(manager).get_neighbors(origin_cell)
		var front_index: int = neighbors.find(origin_cell + direction)
		if front_index == -1:
			return []
		var cells: Array = []
		var count: int = neighbors.size()
		for offset in range(-1 - extra_radius, 2 + extra_radius):
			var candidate: Vector2i = neighbors[posmod(front_index + offset, count)]
			if not cells.has(candidate):
				cells.append(candidate)
		return cells

	var origin_height = _grid(manager).get_cell_height(origin_cell)
	var front_cell = origin_cell + direction
	var perpendicular = Vector2i(direction.y, -direction.x)
	var cells: Array = []
	for offset in range(-1 - extra_radius, 2 + extra_radius):
		var sweep_cell = front_cell + perpendicular * offset
		if not _grid(manager).is_valid_cell(sweep_cell):
			continue
		var can_hit: bool = _grid(manager).get_cell_height(sweep_cell) <= origin_height
		if not can_hit:
			can_hit = manager._can_melee_target_from_cell(origin_cell, sweep_cell)
		if can_hit and not cells.has(sweep_cell):
			cells.append(sweep_cell)
	return cells

static func _uses_linear_trajectory_skill(skill) -> bool:
	if skill == null:
		return false
	return skill.trajectory_type == SkillData.TrajectoryType.LINEAR
