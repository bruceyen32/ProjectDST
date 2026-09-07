## HealModule.gd — 治療效果模組
##
## 對 affected_cells 中的友方單位進行治療，並可選擇性附加狀態效果。
## 治療量 = base_heal + caster_attack * heal_multiplier。
## 可直接讀取 SkillData 的 base_damage / damage_multiplier 作為治療參數。

class_name HealModule
extends SkillEffectModule

const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const BattlePassiveSystem = preload("res://scripts/battle/BattlePassiveSystem.gd")
const GameText = preload("res://scripts/localization/GameText.gd")

# ── 治療數值 ──────────────────────────────────────────────────
## 若為 true，治療量將使用 SkillData 中的 base_damage 與 damage_multiplier
@export var use_skill_values: bool = true

## 手動覆寫基礎治療量（use_skill_values = false 時生效）
@export var base_heal: int = 0

## 手動覆寫攻擊力乘數（use_skill_values = false 時生效）
@export var heal_multiplier: float = 0.0

## 是否只治療單一目標（target_cell），否則治療 affected_cells 中所有友方
@export var single_target_only: bool = true


# ── 附加狀態 ──────────────────────────────────────────────────
## 治療後是否套用 Guard 狀態
@export var apply_guard: bool = false
## Guard 持續回合數
@export var guard_rounds: int = 0
## Guard 狀態字典在 manager 上的屬性名
@export var guard_dict_key: String = "_guard_rounds_by_unit"
## Guard 顯示文字 key
@export var guard_text_key: String = "battle.status.guard"
## Guard 文字顏色
@export var guard_text_color: Color = Color(0.62, 0.87, 1.0, 1.0)

## 治療後是否套用 Death Ward 狀態
@export var apply_death_ward: bool = false
## Death Ward 持續回合數
@export var death_ward_rounds: int = 0
## Death Ward 狀態字典在 manager 上的屬性名
@export var death_ward_dict_key: String = "_death_ward_rounds_by_unit"
## Death Ward 顯示文字 key
@export var death_ward_text_key: String = "skill.tag.death_ward"
## Death Ward 文字顏色
@export var death_ward_text_color: Color = Color(1.0, 0.96, 0.65, 1.0)


func can_execute(context: SkillExecutionContext) -> bool:
	return enabled


func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null:
		return false
	if not context.is_caster_valid():
		return false

	var targets: Array = _resolve_targets(context)
	if targets.is_empty():
		return false

	var heal_amount: int = _calculate_heal(context)

	var affected_cells: Array = []
	for target in targets:
		if target == null or not is_instance_valid(target) or not target.is_alive:
			continue
		var target_was_critical: bool = target.data != null and target.current_hp * 100 <= target.data.get_effective_max_hp() * 35
		var target_was_low: bool = target.data != null and target.current_hp * 2 <= target.data.get_effective_max_hp()
		var target_was_full: bool = target.data != null and target.current_hp >= target.data.get_effective_max_hp()
		var final_heal := maxi(1, int(ceil(float(heal_amount) * (1.0 + float(BattlePassiveSystem.get_heal_bonus_percent(context.manager, context.caster)) / 100.0))))
		target.heal(final_heal)
		BattlePassiveSystem.apply_tidal_shelter(context.manager, target, context.caster)
		BattlePassiveSystem.on_heal_completed(context.manager, context.caster, target, context.skill, target_was_low)
		if BattlePassiveSystem.has_class_passive(context.manager, context.caster, "p0_cleric_last_tide"):
			if target_was_critical or target_was_full:
				StatusSystem.apply_status_rounds(context.manager._guard_rounds_by_unit, target, 2 if target_was_critical else 1)
				var tide_text := GameText.text("roguelite.passive.feedback.last_tide_critical", "Last Tide: 2 Guard") if target_was_critical else GameText.text("roguelite.passive.feedback.last_tide_full", "Last Tide: Guard")
				target.show_status_text(tide_text, Color(0.5, 0.8, 1.0, 1.0))
		if target_was_full and BattlePassiveSystem.has_class_passive(context.manager, context.caster, "p0_cleric_overflow"):
			StatusSystem.apply_status_rounds(context.manager._guard_rounds_by_unit, target, 1)
			target.show_status_text(GameText.text("roguelite.passive.feedback.overflow", "Overflow: Guard"), Color(0.62, 0.87, 1.0, 1.0))
		affected_cells.append(target.grid_pos)

		# ── 套用 Guard ──────────────────────────────────────
		if apply_guard and guard_rounds > 0:
			var guard_dict: Dictionary = _resolve_status_dict(context, guard_dict_key)
			if not guard_dict.is_empty():
				StatusSystem.apply_status_rounds(guard_dict, target, guard_rounds)
			if not guard_text_key.is_empty():
				target.show_status_text(GameText.text(guard_text_key, ""), guard_text_color)

		# ── 套用 Death Ward ─────────────────────────────────
		if apply_death_ward and death_ward_rounds > 0:
			var dw_dict: Dictionary = _resolve_status_dict(context, death_ward_dict_key)
			if not dw_dict.is_empty():
				StatusSystem.apply_status_rounds(dw_dict, target, death_ward_rounds)
			if not death_ward_text_key.is_empty():
				target.show_status_text(GameText.text(death_ward_text_key, ""), death_ward_text_color)

	context.emit_skill_used(affected_cells)
	await context.get_tree().create_timer(0.2).timeout
	return false


func _resolve_targets(context: SkillExecutionContext) -> Array:
	if single_target_only:
		var target = context.get_target()
		if target == null or not is_instance_valid(target) or not target.is_alive:
			return []
		if target.data == null:
			return []
		if target.data.team != context.caster.data.team:
			return []
		return [target]

	# 多目標模式：affected_cells 中的所有友方
	var result: Array = []
	var grid = context.get_grid()
	if grid == null:
		return result
	for cell in context.affected_cells:
		var unit = grid.get_unit_on_cell(cell)
		if unit == null or not is_instance_valid(unit) or not unit.is_alive:
			continue
		if unit.data == null:
			continue
		if unit.data.team != context.caster.data.team:
			continue
		result.append(unit)
	return result


func _calculate_heal(context: SkillExecutionContext) -> int:
	var skill: SkillData = context.skill
	if use_skill_values and skill != null:
		var base: int = int(skill.base_damage)
		var mult: float = float(skill.damage_multiplier)
		var caster_attack: int = context.caster.data.get_effective_attack()
		return maxi(1, int(base + float(caster_attack) * mult))

	var caster_attack: int = 0
	if context.caster != null and context.caster.data != null:
		caster_attack = context.caster.data.get_effective_attack()
	return maxi(1, int(float(base_heal) + float(caster_attack) * heal_multiplier))


func _resolve_status_dict(context: SkillExecutionContext, dict_key: String) -> Dictionary:
	if context.manager == null:
		return {}
	var val = context.manager.get(dict_key)
	if val is Dictionary:
		return val as Dictionary
	return {}
