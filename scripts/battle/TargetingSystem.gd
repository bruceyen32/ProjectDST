extends RefCounted

static func get_skill_targetable_cells(manager, caster, skill) -> Array:
	# Default rule: skills use 8-direction range.
	# Explicit exception: front-sweep keeps orthogonal targeting for design intent.
	var base_range = manager._get_effective_skill_range(skill)
	var query_range = base_range
	if manager._is_ranged_skill(skill):
		query_range += manager._get_max_downhill_range_bonus(caster.grid_pos)
	var cells: Array = []
	if skill.effect_pattern == SkillData.EffectPattern.FRONT_SWEEP_3:
		cells = manager.iso_grid.get_cells_in_range(caster.grid_pos, query_range)
	else:
		cells = manager.iso_grid.get_cells_in_range_8(caster.grid_pos, query_range)

	if manager._is_ranged_skill(skill):
		cells = cells.filter(func(cell):
			return manager._is_in_effective_range_with_high_ground_bonus(caster.grid_pos, cell, base_range)
		)
		cells = cells.filter(func(cell):
			return has_skill_target_line_of_sight(manager, caster, skill, cell)
		)
	else:
		cells = cells.filter(func(cell):
			return manager._can_melee_target_from_cell(caster.grid_pos, cell)
		)

	if _uses_linear_trajectory_skill(skill):
		cells = cells.filter(func(cell):
			# Can target empty cell skills allow direct steam-cell targeting; blockers still apply on path.
			return has_skill_target_line_of_sight(manager, caster, skill, cell)
		)

	return cells

static func has_skill_target_line_of_sight(manager, caster, skill, target_cell: Vector2i) -> bool:
	if caster == null or skill == null:
		return false
	if skill.ignore_line_of_sight:
		return true
	if skill.can_target_empty_cell:
		return manager.iso_grid.has_linear_trajectory_line_of_sight(caster.grid_pos, target_cell)
	return manager.iso_grid.has_ranged_target_line_of_sight(caster.grid_pos, target_cell)

static func get_skill_affected_cells(manager, caster, skill, target_cell: Vector2i) -> Array:
	var area_bonus: int = manager._get_effective_area_bonus(skill)
	var effective_range: int = manager._get_effective_skill_range(skill)
	if skill.target_type == SkillData.TargetType.LINE:
		return get_line_skill_cells(manager, caster.grid_pos, target_cell, effective_range)
	if skill.effect_pattern == SkillData.EffectPattern.FRONT_SWEEP_3:
		return get_front_sweep_cells(manager, caster.grid_pos, target_cell, area_bonus)
	if skill.area_radius > 0:
		return manager.iso_grid.get_cells_in_range_8(target_cell, skill.area_radius + area_bonus, 0)
	return [target_cell]

static func get_line_skill_cells(manager, origin_cell: Vector2i, target_cell: Vector2i, max_range: int) -> Array:
	var direction = Vector2i(
		sign(target_cell.x - origin_cell.x),
		sign(target_cell.y - origin_cell.y)
	)
	if direction == Vector2i.ZERO:
		return []

	var end_cell = origin_cell + direction * max_range
	var line_cells: Array = manager.iso_grid.get_line_cells(origin_cell, end_cell)
	if line_cells.is_empty():
		return []

	line_cells.remove_at(0)
	return line_cells

static func get_front_sweep_cells(manager, origin_cell: Vector2i, target_cell: Vector2i, extra_radius: int = 0) -> Array:
	var direction = Vector2i(
		sign(target_cell.x - origin_cell.x),
		sign(target_cell.y - origin_cell.y)
	)
	if direction == Vector2i.ZERO:
		return []

	var origin_height = manager.iso_grid.get_cell_height(origin_cell)
	var front_cell = origin_cell + direction
	var perpendicular = Vector2i(direction.y, -direction.x)
	var cells: Array = []
	for offset in range(-1 - extra_radius, 2 + extra_radius):
		var sweep_cell = front_cell + perpendicular * offset
		if not manager.iso_grid.is_valid_cell(sweep_cell):
			continue
		var can_hit: bool = manager.iso_grid.get_cell_height(sweep_cell) <= origin_height
		if not can_hit:
			can_hit = manager._can_melee_target_from_cell(origin_cell, sweep_cell)
		if can_hit and not cells.has(sweep_cell):
			cells.append(sweep_cell)
	return cells

static func _uses_linear_trajectory_skill(skill) -> bool:
	if skill == null:
		return false
	return skill.trajectory_type == SkillData.TrajectoryType.LINEAR
