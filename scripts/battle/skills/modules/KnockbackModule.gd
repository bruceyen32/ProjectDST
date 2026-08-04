## KnockbackModule.gd — 擊退 / 牽引位移模組
##
## 對 affected_cells 中的敵方單位施加強制位移。
## 方向由模組設定決定（遠離 / 拉近施法者），位移強度由 force 控制。

class_name KnockbackModule
extends SkillEffectModule

const TargetingSystem = preload("res://scripts/battle/TargetingSystem.gd")

enum Direction {
	PUSH_AWAY = 0,        # 推遠（遠離施法者）
	PULL_TOWARD = 1,      # 拉近（往施法者方向）
	PULL_TO_FRONT = 2,    # 拉至施法者正前方格
}

# ── 基本設定 ──────────────────────────────────────────────────
## 位移方向
@export var direction: Direction = Direction.PUSH_AWAY

## 位移強度（格數）；0 表示使用 SkillData 的 knockback_force 欄位
@export var force: int = 0

## 是否只對 affected_cells 中的第一個敵方單位作用
@export var first_target_only: bool = true


func can_execute(context: SkillExecutionContext) -> bool:
	return enabled


func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null:
		return false
	if not context.is_caster_valid():
		return false

	var effective_force: int = _resolve_force(context)
	if effective_force == 0:
		return false

	var targets: Array = _resolve_targets(context)
	if targets.is_empty():
		return false

	for target in targets:
		if target == null or not is_instance_valid(target) or not target.is_alive:
			continue
		if not context.manager._can_displace_target(target):
			continue

		match direction:
			Direction.PUSH_AWAY:
				await context.manager._apply_knockback(target, context.get_caster_cell(), effective_force, context.caster)
			Direction.PULL_TOWARD:
				await context.manager._apply_knockback(target, context.get_caster_cell(), -effective_force, context.caster)
			Direction.PULL_TO_FRONT:
				await _pull_to_front(context, target)

		if not is_instance_valid(target) or not target.is_alive:
			continue

		if first_target_only:
			break

	context.emit_skill_used()
	await context.get_tree().create_timer(0.2).timeout
	return false


func _resolve_force(context: SkillExecutionContext) -> int:
	if force != 0:
		return force
	var skill: SkillData = context.skill
	if skill != null:
		return int(skill.knockback_force)
	return 0


func _resolve_targets(context: SkillExecutionContext) -> Array:
	var result: Array = []
	var grid = context.get_grid()
	if grid == null or context.caster.data == null:
		return result

	for cell in context.affected_cells:
		var unit = grid.get_unit_on_cell(cell)
		if unit == null or not is_instance_valid(unit) or not unit.is_alive:
			continue
		if unit.data == null:
			continue
		if unit.data.team == context.caster.data.team:
			continue
		result.append(unit)

	return result


func _pull_to_front(context: SkillExecutionContext, target) -> void:
	## 將目標拉至施法者正前方格
	if context.caster == null or not is_instance_valid(context.caster):
		return
	if not context.caster.has_method("facing_dir") and not "facing_dir" in context.caster:
		# 無 facing_dir 時 fallback 為推近處理
		await context.manager._apply_knockback(target, context.get_caster_cell(), -1, context.caster)
		return

	var grid = context.get_grid()
	if grid == null:
		return

	var caster_cell: Vector2i = context.get_caster_cell()
	var facing: Vector2i = context.caster.facing_dir
	var front_cell: Vector2i = caster_cell + facing

	if not grid.is_valid_cell(front_cell):
		return
	if grid.is_obstacle_cell(front_cell):
		return
	if grid.get_unit_on_cell(front_cell) != null:
		return

	grid.set_unit_on_cell(target.grid_pos, null)
	grid.set_unit_on_cell(front_cell, target)
	await target.move_to_cell(front_cell, grid.cell_to_world(front_cell), grid.get_cell_height(front_cell))
	await context.manager._apply_surface_on_enter_effects(target, false)
