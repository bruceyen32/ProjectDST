## ApCooldownModule.gd — AP / 冷卻操作模組
##
## 對指定目標進行 AP 加減或技能冷卻縮減。

class_name ApCooldownModule
extends SkillEffectModule

const BattlePassiveSystem = preload("res://scripts/battle/BattlePassiveSystem.gd")

enum Operation {
	ADD_AP = 0,           # 增加 AP
	SUBTRACT_AP = 1,      # 減少 AP
	REDUCE_COOLDOWNS = 2, # 減少技能冷卻回合
}

enum TargetSelector {
	CASTER = 0,
	TARGET_CELL = 1,
	ALL_ALLIES = 2,
}

# ── 基本設定 ──────────────────────────────────────────────────
## 操作類型
@export var operation: Operation = Operation.ADD_AP

## AP 變動量 / CD 縮減回合數
@export var amount: int = 1

## 目標選擇方式
@export var target_selector: TargetSelector = TargetSelector.TARGET_CELL

## 若為 TARGET_CELL，是否限友方
@export var target_ally: bool = true

## 多目標上限（0 = 無限制；如 clockwork_benediction 限 2 人）
@export var max_targets: int = 0


func can_execute(context: SkillExecutionContext) -> bool:
	return enabled and amount > 0


func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null:
		return false

	var targets: Array = _resolve_targets(context)
	if targets.is_empty():
		return false

	var affected_cells: Array = []
	var count: int = 0
	for target in targets:
		if target == null or not is_instance_valid(target) or not target.is_alive:
			continue
		if max_targets > 0 and count >= max_targets:
			break
		_apply_to_target(context, target)
		affected_cells.append(target.grid_pos)
		count += 1

	context.emit_skill_used(affected_cells)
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
			if target.data == null or context.caster.data == null:
				return []
			if target_ally and target.data.team != context.caster.data.team:
				return []
			if not target_ally and target.data.team == context.caster.data.team:
				return []
			return [target]
		TargetSelector.ALL_ALLIES:
			return _collect_allies_in_area(context)
		_:
			return []


func _collect_allies_in_area(context: SkillExecutionContext) -> Array:
	var result: Array = []
	var grid = context.get_grid()
	if grid == null or context.caster.data == null:
		return result

	var seen: Dictionary = {}
	for cell in context.affected_cells:
		var unit = grid.get_unit_on_cell(cell)
		if unit == null or not is_instance_valid(unit) or not unit.is_alive:
			continue
		if unit.data == null:
			continue
		if unit.data.team != context.caster.data.team:
			continue
		var uid: int = unit.get_instance_id()
		if seen.has(uid):
			continue
		seen[uid] = true
		result.append(unit)

	return result


func _apply_to_target(context: SkillExecutionContext, target) -> void:
	match operation:
		Operation.ADD_AP:
			if target.data == null:
				return
			var old_ap: int = int(target.current_ap)
			var effective_max_ap := int(target.data.max_ap)
			if context.manager.has_method("get_effective_max_ap"):
				effective_max_ap = int(context.manager.get_effective_max_ap(target))
			var effective_amount := amount
			if BattlePassiveSystem.skill_has_mutation(context.skill, "tithe_rapid_liturgy") \
					and target.current_hp * 2 <= target.data.get_effective_max_hp():
				effective_amount += 1
			target.current_ap = clampi(old_ap + effective_amount, 0, effective_max_ap)
			if target.current_ap != old_ap and context.manager.has_method("emit_signal"):
				context.manager.EventBus.unit_ap_changed.emit(target, old_ap, target.current_ap)

		Operation.SUBTRACT_AP:
			if target.data == null:
				return
			var old_ap: int = int(target.current_ap)
			target.current_ap = clampi(old_ap - amount, 0, int(target.data.max_ap))
			if target.current_ap != old_ap and context.manager.has_method("emit_signal"):
				context.manager.EventBus.unit_ap_changed.emit(target, old_ap, target.current_ap)

		Operation.REDUCE_COOLDOWNS:
			if target.has_method("reduce_skill_cooldowns"):
				target.reduce_skill_cooldowns(amount)
