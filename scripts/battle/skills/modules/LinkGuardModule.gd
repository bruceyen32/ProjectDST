## LinkGuardModule.gd — 傷害轉移連結模組
##
## 在施法者與目標之間建立傷害轉移連結。
## 施法者受到的傷害會轉移給被連結的目標。

class_name LinkGuardModule
extends SkillEffectModule

const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const GameText = preload("res://scripts/localization/GameText.gd")

# ── 基本設定 ──────────────────────────────────────────────────
## 連結持續回合數
@export var duration_rounds: int = 1

## Guard 狀態持續回合數（施加給被連結者）
@export var guard_rounds: int = 1

## Guard 狀態字典 key
@export var guard_dict_key: String = "_guard_rounds_by_unit"

## Guard 顯示文字 key
@export var guard_text_key: String = "battle.status.guard"

## Guard 文字顏色
@export var guard_text_color: Color = Color(0.62, 0.87, 1.0, 1.0)

## Link 顯示文字 key
@export var link_text_key: String = "battle.status.link"

## Link 文字顏色
@export var link_text_color: Color = Color(0.75, 0.92, 1.0, 1.0)

## 是否啟用攔截計數器（vow_of_intercept 特有）
@export var enable_intercept_counter: bool = false


func can_execute(context: SkillExecutionContext) -> bool:
	return enabled


func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null:
		return false
	if not context.is_caster_valid():
		return false

	var target = context.get_target()
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return false
	if target == context.caster:
		return false
	if target.data == null or context.caster.data == null:
		return false
	if target.data.team != context.caster.data.team:
		return false

	# 設定傷害轉移目標
	var caster_id: int = context.caster.get_instance_id()
	context.manager._damage_transfer_target_by_guardian[caster_id] = target.get_instance_id()

	# 施加 damage_transfer 狀態給施法者
	var dt_dict: Dictionary = _resolve_status_dict(context, "_damage_transfer_rounds_by_guardian")
	if not dt_dict.is_empty():
		StatusSystem.apply_status_rounds(dt_dict, context.caster, duration_rounds)

	# 施加 Guard 給被連結者
	if guard_rounds > 0:
		var guard_dict: Dictionary = _resolve_status_dict(context, guard_dict_key)
		if not guard_dict.is_empty():
			StatusSystem.apply_status_rounds(guard_dict, target, guard_rounds)

	if not guard_text_key.is_empty():
		target.show_status_text(GameText.text(guard_text_key, ""), guard_text_color)

	# 攔截計數器（vow_of_intercept）
	if enable_intercept_counter:
		context.manager._intercept_counter_ready_by_guardian[caster_id] = true

	if not link_text_key.is_empty():
		target.show_status_text(GameText.text(link_text_key, ""), link_text_color)

	context.emit_skill_used([target.grid_pos])
	await context.get_tree().create_timer(0.2).timeout
	return false


func _resolve_status_dict(context: SkillExecutionContext, dict_key: String) -> Dictionary:
	if context.manager == null:
		return {}
	var val = context.manager.get(dict_key)
	if val is Dictionary:
		return val as Dictionary
	return {}
