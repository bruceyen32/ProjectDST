extends RefCounted

const StealthSystem = preload("res://scripts/battle/StealthSystem.gd")

static func _grid(manager):
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid

static func get_skill_targetable_cells(manager, caster, skill) -> Array:
	# 自身技能的射程為 0；通用 range 查詢預設從距離 1 開始，
	# 因此必須在進入該查詢前直接回傳施放者格，否則選取流程沒有可點目標。
	if caster == null or not is_instance_valid(caster) or skill == null:
		return []
	if skill.target_type == SkillData.TargetType.SELF:
		return [caster.grid_pos]
	var base_range = manager._get_effective_skill_range(skill, caster)
	var query_range = base_range
	if manager._is_ranged_skill(skill):
		query_range += manager._get_max_downhill_range_bonus(caster.grid_pos)
	# 「單體友方」包含施放者本身。這使支援技能可以在沒有可用隊友
	# 時仍作為自救手段；SELF 類型則仍維持強制只能選自己。
	var minimum_range := 0 if skill.target_type == SkillData.TargetType.SINGLE_ALLY else 1
	var cells: Array = []
	if skill.effect_pattern == SkillData.EffectPattern.FRONT_SWEEP_3:
		cells = _grid(manager).get_cells_in_range(caster.grid_pos, query_range, minimum_range)
	else:
		cells = _grid(manager).get_cells_in_range_8(caster.grid_pos, query_range, minimum_range)

	if manager._is_ranged_skill(skill):
		cells = cells.filter(func(cell):
			return manager._is_in_effective_range_with_high_ground_bonus(caster.grid_pos, cell, base_range)
		)
		cells = cells.filter(func(cell):
			return cell == caster.grid_pos or has_skill_target_line_of_sight(manager, caster, skill, cell)
		)
	elif not manager._skill_bypasses_generic_melee_height_filter(caster, skill):
		cells = cells.filter(func(cell):
			return manager._can_melee_target_from_cell(caster.grid_pos, cell)
		)

	if _uses_linear_trajectory_skill(skill):
		cells = cells.filter(func(cell):
			return has_skill_target_line_of_sight(manager, caster, skill, cell)
		)

	# Stealth only blocks an explicitly hostile single-target lock.  Area/line
	# cells remain untouched so an effect aimed at the ground still hits normally.
	if skill.target_type == SkillData.TargetType.SINGLE_ENEMY \
	and skill.effect_pattern == SkillData.EffectPattern.SINGLE:
		cells = cells.filter(func(cell):
			var target = _grid(manager).get_unit_on_cell(cell)
			return target == null or StealthSystem.can_hostile_single_target(manager, caster, target)
		)

	return cells


static func can_select_single_target(manager, caster, skill, target) -> bool:
	if skill == null or skill.effect_pattern != SkillData.EffectPattern.SINGLE:
		return true
	if skill.target_type != SkillData.TargetType.SINGLE_ENEMY:
		return true
	if target == null:
		return bool(skill.can_target_empty_cell)
	return StealthSystem.can_hostile_single_target(manager, caster, target)

## 預備施放時顯示技能的完整距離框；實際可點擊目標仍由 get_skill_targetable_cells 決定。
static func get_skill_range_preview_cells(manager, caster, skill) -> Array:
	if caster == null or not is_instance_valid(caster) or skill == null:
		return []
	var g = _grid(manager)
	if skill.target_type == SkillData.TargetType.SELF:
		return [caster.grid_pos]
	var range: int = manager._get_effective_skill_range(skill, caster)
	if skill.effect_pattern == SkillData.EffectPattern.FRONT_SWEEP_3:
		return g.get_cells_in_range(caster.grid_pos, range, 1)
	if manager._is_ranged_skill(skill):
		range += manager._get_max_downhill_range_bonus(caster.grid_pos)
	var minimum_range := 0 if skill.target_type == SkillData.TargetType.SINGLE_ALLY else 1
	return g.get_cells_in_range_8(caster.grid_pos, range, minimum_range)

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
	var effective_range: int = manager._get_effective_skill_range(skill, caster)
	if skill.target_type == SkillData.TargetType.LINE:
		return get_line_skill_cells(manager, caster.grid_pos, target_cell, effective_range, skill.line_width)
	if skill.effect_pattern == SkillData.EffectPattern.RIDGE_ARC:
		return get_ridge_arc_cells(manager, caster.grid_pos, target_cell)
	if skill.effect_pattern == SkillData.EffectPattern.FRONT_SWEEP_3:
		return get_front_sweep_cells(manager, caster.grid_pos, target_cell, area_bonus, skill.front_sweep_depth)
	if skill.area_radius > 0:
		return _grid(manager).get_cells_in_range_8(target_cell, skill.area_radius + area_bonus, 0)
	return [target_cell]

static func _snap_direction(manager, raw_dir: Vector2i) -> Vector2i:
	if raw_dir == Vector2i.ZERO:
		return Vector2i.ZERO
	if manager.hex_grid != null:
		return HexGrid.snap_to_hex_dir(raw_dir)
	return raw_dir

static func get_line_skill_cells(manager, origin_cell: Vector2i, target_cell: Vector2i, max_range: int, line_width: int = 1) -> Array:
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
	if line_width <= 1:
		return line_cells
	return _expand_line_width(manager, origin_cell, line_cells, direction, line_width)

static func _expand_line_width(manager, origin_cell: Vector2i, line_cells: Array, direction: Vector2i, line_width: int) -> Array:
	var grid = _grid(manager)
	var side_a: Vector2i
	var side_b: Vector2i
	if manager.hex_grid != null:
		var neighbors: Array[Vector2i] = grid.get_neighbors(origin_cell)
		var front_index: int = neighbors.find(origin_cell + direction)
		if front_index == -1:
			return line_cells
		side_a = neighbors[posmod(front_index - 1, neighbors.size())] - origin_cell
		side_b = neighbors[posmod(front_index + 1, neighbors.size())] - origin_cell
	else:
		side_a = Vector2i(direction.y, -direction.x)
		side_b = -side_a
	var radius: int = int((line_width - 1) / 2)
	var result: Array = []
	for line_cell_variant in line_cells:
		var line_cell: Vector2i = line_cell_variant
		_add_line_width_cell(grid, result, line_cell)
		for offset in range(1, radius + 1):
			_add_line_width_cell(grid, result, line_cell + side_a * offset)
			_add_line_width_cell(grid, result, line_cell + side_b * offset)
	return result

static func _add_line_width_cell(grid, cells: Array, cell: Vector2i) -> void:
	if grid.is_valid_cell(cell) and not cells.has(cell):
		cells.append(cell)

## 指定格為中央，先取遠離施放者的左右兩格；再從兩端各往側外延伸，
## 並選擇較靠近施放者的斜向格，形成連續的五格鋸齒岩脊。
static func get_ridge_arc_cells(manager, origin_cell: Vector2i, target_cell: Vector2i) -> Array:
	var grid = _grid(manager)
	var direction := _snap_direction(manager, Vector2i(sign(target_cell.x - origin_cell.x), sign(target_cell.y - origin_cell.y)))
	if direction == Vector2i.ZERO:
		return []
	var side_a: Vector2i
	var side_b: Vector2i
	if manager.hex_grid != null:
		var neighbors: Array[Vector2i] = grid.get_neighbors(origin_cell)
		var front_index: int = neighbors.find(origin_cell + direction)
		if front_index == -1:
			return [target_cell]
		side_a = neighbors[posmod(front_index - 1, neighbors.size())] - origin_cell
		side_b = neighbors[posmod(front_index + 1, neighbors.size())] - origin_cell
	else:
		side_a = Vector2i(direction.y, -direction.x)
		side_b = -side_a
	var cells: Array = []
	_add_line_width_cell(grid, cells, target_cell)
	_add_line_width_cell(grid, cells, target_cell + side_a)
	_add_line_width_cell(grid, cells, target_cell + side_b)
	_add_line_width_cell(grid, cells, target_cell + side_a + side_a - direction)
	_add_line_width_cell(grid, cells, target_cell + side_b + side_b - direction)
	return cells

static func get_front_sweep_cells(manager, origin_cell: Vector2i, target_cell: Vector2i, extra_radius: int = 0, depth: int = 1) -> Array:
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
		var left_direction: Vector2i = neighbors[posmod(front_index - 1, count)] - origin_cell
		var right_direction: Vector2i = neighbors[posmod(front_index + 1, count)] - origin_cell
		for row in range(1, maxi(1, depth) + 1):
			# 第一排是施放者身邊的三個相鄰格：正前與左右肩位。
			# 不能從正前格再偏移，否則橫斬兩端會被推到第二圈。
			if row == 1:
				_add_front_sweep_cell(_grid(manager), cells, origin_cell + direction)
				for width in range(1, 2 + extra_radius):
					_add_front_sweep_cell(_grid(manager), cells, origin_cell + left_direction * width)
					_add_front_sweep_cell(_grid(manager), cells, origin_cell + right_direction * width)
				continue
			var center: Vector2i = origin_cell + direction * row
			_add_front_sweep_cell(_grid(manager), cells, center)
			# 後續排的側翼沿前一排的左右邊緣前推。直接加上
			# left/right_direction 會讓端點又額外往前斜長一格。
			var left_edge_direction: Vector2i = left_direction - direction
			var right_edge_direction: Vector2i = right_direction - direction
			for width in range(1, 2 + extra_radius):
				_add_front_sweep_cell(_grid(manager), cells, center + left_edge_direction * width)
				_add_front_sweep_cell(_grid(manager), cells, center + right_edge_direction * width)
		return cells

	var origin_height = _grid(manager).get_cell_height(origin_cell)
	var perpendicular = Vector2i(direction.y, -direction.x)
	var cells: Array = []
	for row in range(1, maxi(1, depth) + 1):
		var front_cell = origin_cell + direction * row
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

static func _add_front_sweep_cell(grid, cells: Array, cell: Vector2i) -> void:
	if grid.is_valid_cell(cell) and not cells.has(cell):
		cells.append(cell)

static func _uses_linear_trajectory_skill(skill) -> bool:
	if skill == null:
		return false
	return skill.trajectory_type == SkillData.TrajectoryType.LINEAR
