## SurfacePaintModule.gd — 地表塗抹效果模組
##
## 對 affected_cells 中的格子施加地表效果，可設定持續回合數。
## 支援安全檢查：不覆蓋障礙格、可選只覆蓋空地或只覆蓋特定地表。

class_name SurfacePaintModule
extends SkillEffectModule

const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")
const BattlePassiveSystem = preload("res://scripts/battle/BattlePassiveSystem.gd")

# ── 基本設定 ──────────────────────────────────────────────────
## 要施加的地表 ID（如 "fire"、"water"、"steam"、"oil"、"ice"、"holy"）
@export var surface_id: String = ""

## 地表持續回合數（0 = 永久/由系統衰減管理）
@export var duration_rounds: int = 0

## 是否只對空地格（無單位）施加
@export var empty_cells_only: bool = false

## 是否只對無地表格施加（不覆蓋現有地表）
@export var no_surface_only: bool = false

## 地表 owner team（-1 = 無；-2 = 使用施法者隊伍）
@export var owner_team: int = -1

## 是否標記地表歸屬（對應 holy 地表等需要辨識敵我的地表）
@export var mark_owner: bool = false


func can_execute(context: SkillExecutionContext) -> bool:
	return enabled and not surface_id.is_empty()


func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null:
		return false

	var grid = context.get_grid()
	if grid == null:
		return false

	var painted_cells: Array = []
	for cell in context.affected_cells:
		if not grid.is_valid_cell(cell):
			continue
		if grid.is_obstacle_cell(cell):
			continue
		if empty_cells_only and grid.get_unit_on_cell(cell) != null:
			continue
		if no_surface_only and grid.get_cell_surface_id(cell) != "none":
			continue

		_set_surface_on_cell(grid, cell, context.skill)

		# ── 處理歸屬標記 ────────────────────────────────
		var actual_owner: int = owner_team
		if mark_owner or owner_team == -2:
			# 使用施法者隊伍作為地主
			if context.caster != null and context.caster.data != null:
				actual_owner = int(context.caster.data.team)
		if actual_owner >= 0:
			_mark_surface_owner(context, cell, actual_owner)

		painted_cells.append(cell)

	if surface_id == "oil" and not painted_cells.is_empty():
		var ignited_oils: Array = SurfaceSystem.ignite_oils_touching_fire(context.manager, painted_cells)
		if not ignited_oils.is_empty():
			context.runtime_context["ignited_oil_cells"] = ignited_oils

	grid.draw_base_map()
	context.emit_skill_used(painted_cells)
	await context.get_tree().create_timer(0.2).timeout
	return false


func _set_surface_on_cell(grid, cell: Vector2i, skill = null) -> void:
	var effective_duration := duration_rounds
	if surface_id == "oil" and BattlePassiveSystem.skill_has_mutation(skill, "tar_quick_mix"):
		effective_duration += 1
	if effective_duration > 0:
		grid.set_cell_surface(cell, surface_id, true, effective_duration)
	else:
		grid.set_cell_surface(cell, surface_id)


func _mark_surface_owner(context: SkillExecutionContext, cell: Vector2i, team: int) -> void:
	if context.manager == null:
		return
	var runtime_context: Dictionary = context.manager._skill_runtime_context
	if not runtime_context.has("holy_surface_owner_by_cell"):
		runtime_context["holy_surface_owner_by_cell"] = {}
	var owners: Dictionary = runtime_context["holy_surface_owner_by_cell"] as Dictionary
	owners[cell] = team
	runtime_context["holy_surface_owner_by_cell"] = owners
