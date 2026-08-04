## ApplyStatusModule.gd — 施加狀態效果模組
##
## 對指定目標施加一個狀態，含回合數與可選條件。
## 可設定目標選擇器（自身 / 目標格上的單位 / 所有受影響格的敵方）。

class_name ApplyStatusModule
extends SkillEffectModule

const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")

enum TargetSelector {
	CASTER = 0,          # 施放者自身
	TARGET_CELL = 1,     # 目標格上的單位（敵方判定依 skill target_type）
	ALL_ENEMIES = 2,     # affected_cells 中的所有敵方單位
	ALL_ALLIES = 3,      # affected_cells 中的所有友方單位
}

# ── 基本設定 ──────────────────────────────────────────────────
## 要施加的狀態 ID（對應 StatusSystem 中管理的狀態字典鍵）
@export var status_id: String = ""

## 狀態持續回合數
@export var rounds: int = 1

## 目標選擇方式
@export var target_selector: TargetSelector = TargetSelector.TARGET_CELL

## 若為 TARGET_CELL，是否只對敵方生效（否則只對友方生效）
@export var target_enemy: bool = true

## 施加狀態時顯示的文字 key（battle.status.*；空則不顯示）
@export var status_text_key: String = ""

## 狀態文字顏色（R,G,B）
@export var status_text_color: Color = Color(1.0, 1.0, 1.0, 1.0)

## 是否中斷目標當前行動（對敵方）
@export var interrupt_target: bool = false


func can_execute(context: SkillExecutionContext) -> bool:
	return enabled and not status_id.is_empty() and rounds > 0


func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null:
		return false

	var targets: Array = _resolve_targets(context)
	if targets.is_empty():
		return false

	for target in targets:
		if target == null or not is_instance_valid(target) or not target.is_alive:
			continue
		if target.data == null:
			continue
		_apply_to_target(context, target)

	context.emit_skill_used()
	await context.get_tree().create_timer(0.2).timeout
	return false


func _resolve_targets(context: SkillExecutionContext) -> Array:
	match target_selector:
		TargetSelector.CASTER:
			return [context.caster] if context.is_caster_valid() else []
		TargetSelector.TARGET_CELL:
			var target = context.get_target()
			if target == null or not is_instance_valid(target) or not target.is_alive:
				return []
			if target.data == null:
				return []
			if target_enemy and target.data.team == context.caster.data.team:
				return []
			if not target_enemy and target.data.team != context.caster.data.team:
				return []
			return [target]
		TargetSelector.ALL_ENEMIES:
			return _filter_by_team(context, false)
		TargetSelector.ALL_ALLIES:
			return _filter_by_team(context, true)
		_:
			return []


func _filter_by_team(context: SkillExecutionContext, want_ally: bool) -> Array:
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
		var is_ally: bool = (unit.data.team == context.caster.data.team)
		if want_ally and not is_ally:
			continue
		if not want_ally and is_ally:
			continue
		result.append(unit)

	return result


func _apply_to_target(context: SkillExecutionContext, target) -> void:
	var status_dict: Dictionary = _resolve_status_dict(context)
	if status_dict.is_empty():
		return

	StatusSystem.apply_status_rounds(status_dict, target, rounds)

	if not status_text_key.is_empty():
		target.show_status_text(
			GameText.text(status_text_key, ""),
			status_text_color
		)

	if interrupt_target:
		context.manager._interrupt_unit_action(target)


func _resolve_status_dict(context: SkillExecutionContext) -> Dictionary:
	## 透過 context.manager 上的屬性名取得對應的狀態字典。
	## 模組的 status_id 應對應 manager 上的屬性名（如 "_guard_rounds_by_unit"）。
	if context.manager == null:
		return {}
	var status_id_str: String = status_id.strip_edges()
	if status_id_str == "":
		return {}
	var val = context.manager.get(status_id_str)
	if val is Dictionary:
		return val as Dictionary
	return {}
