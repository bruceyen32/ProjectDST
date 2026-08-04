## DelayedMarkerModule.gd — 延遲標記 / 定時爆炸模組
##
## 在目標格放置一個延遲標記，經過指定回合後爆炸造成範圍傷害。
##
## ⚠️ 此模組需要 advance_round 管線支援才能完全運作。
##    目前 advance_round 透過 manager._delayed_detonation_markers 間接操作。
##    完整整合將在後續階段中完成。

class_name DelayedMarkerModule
extends SkillEffectModule

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const GameText = preload("res://scripts/localization/GameText.gd")

# ── 基本設定 ──────────────────────────────────────────────────
## 延遲回合數（放置後幾回合爆炸）
@export var delay_rounds: int = 1

## 爆炸半徑
@export var explosion_radius: int = 1

## 基礎傷害
@export var base_damage: int = 22

## 攻擊力乘數
@export var attack_multiplier: float = 0.8

## 是否允許放置在有地表效果的格子上
@export var requires_surface_or_status: bool = true

## 標記文字 key
@export var marker_text_key: String = "battle.status.delayed"

## 標記文字顏色
@export var marker_text_color: Color = Color(1.0, 0.72, 0.35, 1.0)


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

	if requires_surface_or_status:
		if not _is_cell_valid_for_marker(context, cell):
			return false

	# 將標記存入 manager 的延遲爆炸字典
	context.manager._delayed_detonation_markers[cell] = {
		"rounds": maxi(1, delay_rounds),
		"radius": maxi(0, explosion_radius),
		"base_damage": maxi(0, base_damage),
		"attack_multiplier": maxf(0.0, attack_multiplier),
		"caster_id": context.caster.get_instance_id(),
		"caster_team": int(context.caster.data.team) if context.caster.data != null else 0,
	}

	# 若目標格上有單位，顯示標記文字
	var target = grid.get_unit_on_cell(cell)
	if target != null and is_instance_valid(target) and target.is_alive:
		if not marker_text_key.is_empty():
			target.show_status_text(GameText.text(marker_text_key, ""), marker_text_color)

	context.emit_skill_used([cell])
	await context.get_tree().create_timer(0.2).timeout
	return false


func _is_cell_valid_for_marker(context: SkillExecutionContext, cell: Vector2i) -> bool:
	## 檢查格子是否符合放置條件：有地表 or 格上單位有狀態
	var grid = context.get_grid()
	if grid == null:
		return false

	var surface_id: String = grid.get_cell_surface_id(cell)
	if surface_id != "none":
		return true

	var unit = grid.get_unit_on_cell(cell)
	if unit == null or not is_instance_valid(unit) or not unit.is_alive:
		return false

	# 檢查單位是否有任何狀態（簡化版 — 完整檢查需要 StatusSystem）
	return _has_any_status_on_unit(context.manager, unit)


func _has_any_status_on_unit(manager, unit) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	# 檢查關鍵狀態 （透過 manager.get 安全存取）
	var status_keys: Array[String] = [
		"_off_balance_rounds_by_unit",
		"_root_rounds_by_unit",
		"_bleed_rounds_by_unit",
		"_stun_rounds_by_unit",
		"_burning_rounds_by_unit",
		"_shocked_rounds_by_unit",
		"_armor_break_rounds_by_unit",
		"_guard_rounds_by_unit",
	]
	var unit_id: int = unit.get_instance_id()
	for key in status_keys:
		var dict = manager.get(key)
		if dict is Dictionary:
			var rounds: int = int((dict as Dictionary).get(unit_id, 0))
			if rounds > 0:
				return true
	return false
