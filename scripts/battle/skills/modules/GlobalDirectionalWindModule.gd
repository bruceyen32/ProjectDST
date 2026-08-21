## GlobalDirectionalWindModule.gd — 全地圖定向風強制位移。
##
## 可選格是地圖中心周圍的六個方向格，選擇不依賴施放者位置。
## 執行時所有敵人都沿該六角方向嘗試強制位移，並完全沿用
## BattleManager 的擊退規則（錨定、碰撞、障礙、邊界與高地墜落）。

class_name GlobalDirectionalWindModule
extends SkillEffectModule

const HexGridScript = preload("res://scripts/battle/HexGrid.gd")

@export_range(1, 6) var force: int = 1


func can_execute(context: SkillExecutionContext) -> bool:
	return enabled and context.manager != null and context.is_caster_valid() \
		and context.caster.data != null and _is_hex_grid(context.get_grid())


func filter_targetable_cells(context: SkillExecutionContext, _cells: Array) -> Array:
	var grid = context.get_grid()
	if not _is_hex_grid(grid):
		return []
	var result: Array = []
	var selector_origin := Vector2i.ZERO
	for direction in HexGridScript.DIRS:
		var selector_cell: Vector2i = selector_origin + direction
		if grid.is_valid_cell(selector_cell):
			result.append(selector_cell)
	return result


func execute(context: SkillExecutionContext) -> bool:
	if not can_execute(context):
		return false
	var direction := _get_selected_direction(context.target_cell)
	if direction == Vector2i.ZERO:
		return false

	# BattleManager 會先朝被點選格轉向，但方向羅盤不在施放者身邊；
	# 改以真實風向同步角色朝向。
	context.caster.face_towards_cell(context.get_caster_cell() + direction)

	var targets := _get_enemy_targets(context)
	_sort_downwind_first(targets, direction)
	var affected_cells: Array = []
	for target in targets:
		if target == null or not is_instance_valid(target) or not target.is_alive:
			continue
		affected_cells.append(target.grid_pos)
		if not context.manager._can_displace_target(target):
			continue
		# 將來風方的虛擬來源格放在目標逆風側，即可沿用通用擊退
		# 而不必把施放者當成風的起點。
		var wind_source: Vector2i = target.grid_pos - direction
		await context.manager._apply_knockback(target, wind_source, force, context.caster)

	context.emit_skill_used(affected_cells if not affected_cells.is_empty() else [context.target_cell])
	return false


func _get_enemy_targets(context: SkillExecutionContext) -> Array:
	var result: Array = []
	for unit in context.manager.all_units:
		if unit == null or not is_instance_valid(unit) or not unit.is_alive or unit.data == null:
			continue
		if int(unit.data.team) == int(context.caster.data.team):
			continue
		result.append(unit)
	return result


func _sort_downwind_first(targets: Array, direction: Vector2i) -> void:
	# 同一列的敵人必須先移動下風端：前方格若能騰空，後方敵人才能
	# 各自完成一格位移；前方若被邊界或障礙擋下，則依序形成碰撞。
	targets.sort_custom(func(a, b):
		var a_score: int = int(a.grid_pos.x) * direction.x + int(a.grid_pos.y) * direction.y
		var b_score: int = int(b.grid_pos.x) * direction.x + int(b.grid_pos.y) * direction.y
		if a_score != b_score:
			return a_score > b_score
		if a.grid_pos.x != b.grid_pos.x:
			return a.grid_pos.x > b.grid_pos.x
		return a.grid_pos.y > b.grid_pos.y
	)


func _get_selected_direction(selector_cell: Vector2i) -> Vector2i:
	var direction := selector_cell # 羅盤中心固定為 Vector2i.ZERO。
	return direction if direction in HexGridScript.DIRS else Vector2i.ZERO


func _is_hex_grid(grid) -> bool:
	return grid != null and "map_radius" in grid
