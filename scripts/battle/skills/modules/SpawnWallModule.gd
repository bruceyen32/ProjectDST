## SpawnWallModule.gd — 生成牆體模組
##
## 在目標格上生成可摧毀的牆體，含 HP 與持續回合。

class_name SpawnWallModule
extends SkillEffectModule

# ── 基本設定 ──────────────────────────────────────────────────
## 牆體 HP
@export var wall_hp: int = 2

## 牆體持續回合數
@export var duration_rounds: int = 3

## 是否只允許空地格（無單位、無障礙）
@export var empty_cell_only: bool = true


func can_execute(context: SkillExecutionContext) -> bool:
	return enabled


func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null:
		return false

	var grid = context.get_grid()
	if grid == null:
		return false

	var cell: Vector2i = context.target_cell
	if not grid.is_valid_cell(cell):
		return false
	if grid.is_obstacle_cell(cell):
		return false
	if empty_cell_only and grid.get_unit_on_cell(cell) != null:
		return false

	grid.set_spawned_wall(cell, wall_hp, duration_rounds)
	grid.draw_base_map()
	context.emit_skill_used([cell])
	await context.get_tree().create_timer(0.2).timeout
	return false
