## DamageModule.gd — 傷害效果模組
##
## 對 affected_cells 中的敵方單位造成傷害。
## 可從 SkillData 讀取數值或手動覆寫。
## 支援擊退整合、擊中地表效果、投射物播放。

class_name DamageModule
extends SkillEffectModule

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const GameText = preload("res://scripts/localization/GameText.gd")

# ── 傷害數值 ──────────────────────────────────────────────────
## 若為 true，傷害使用 SkillData 的 base_damage / damage_multiplier
@export var use_skill_values: bool = true

## 手動覆寫基礎傷害（use_skill_values = false 時生效）
@export var base_damage: int = 0

## 手動覆寫攻擊力乘數（use_skill_values = false 時生效）
@export var damage_multiplier: float = 0.0


# ── 擊退設定 ──────────────────────────────────────────────────
## 是否在傷害後自動施加擊退
@export var auto_knockback: bool = true

## 擊退強度覆寫（0 = 使用 SkillData.knockback_force）
@export var knockback_force: int = 0


# ── 地表效果 ──────────────────────────────────────────────────
## 擊中單位後是否施加地表轉換（空 = 不施加）
@export var surface_effect_when_hit: String = ""


# ── 投射物 ───────────────────────────────────────────────────
## 是否播放投射物動畫
@export var play_projectile: bool = false

## 投射物顏色（R,G,B）
@export var projectile_color: Color = Color(1.0, 1.0, 1.0, 1.0)

## 投射物飛行速度
@export var projectile_speed: float = 800.0


# ── 傷害後效果 ────────────────────────────────────────────────
## 是否對所有受傷害目標只位移一次（第一個命中目標）
@export var knockback_first_only: bool = true


func can_execute(context: SkillExecutionContext) -> bool:
	return enabled


func execute(context: SkillExecutionContext) -> bool:
	if context.manager == null:
		return false
	if not context.is_caster_valid():
		return false

	var effective_damage: Dictionary = _resolve_damage_values(context)
	var effective_force: int = _resolve_knockback_force(context)
	var surface_hit: String = _resolve_surface_when_hit(context)

	var grid = context.get_grid()
	if grid == null:
		return false

	# ── 播放投射物（可選）───────────────────────────────────
	if play_projectile:
		await context.manager._play_projectile(
			grid.cell_to_world(context.get_caster_cell()),
			grid.cell_to_world(context.target_cell),
			projectile_color,
			projectile_speed
		)

	# ── 遍歷 affected_cells 中的敵方單位 ──────────────────────
	var knockback_applied: bool = false
	for cell in context.affected_cells:
		var target = grid.get_unit_on_cell(cell)
		if target == null:
			# 空地：無單位時跳過（不處理地表，由 SurfacePaintModule 負責）
			continue
		if not is_instance_valid(target) or not target.is_alive:
			continue
		if target.data == null:
			continue
		if context.caster.data == null:
			continue
		# 只對敵方生效
		if target.data.team == context.caster.data.team:
			continue

		var caster_attack: int = context.caster.data.get_effective_attack()
		var dmg: int = maxi(1, int(float(effective_damage["base"]) + float(caster_attack) * effective_damage["multiplier"]))

		# 使用 CombatResolver 處理傷害（含反擊、護甲破壞等）
		var has_displacement: bool = (effective_force != 0)
		var hit_result: Dictionary = await CombatResolver.apply_combat_damage(
			context.manager, context.caster, target, dmg, has_displacement, Color.WHITE, context.skill
		)
		var displaced_target = hit_result.get("final_target", target)
		_apply_mechanical_overload(context, displaced_target)

		# ── 擊退 ────────────────────────────────────────────
		if has_displacement and is_instance_valid(displaced_target) and displaced_target.is_alive:
			if context.manager._can_displace_target(displaced_target):
				if not knockback_first_only or not knockback_applied:
					await context.manager._apply_knockback(displaced_target, context.get_caster_cell(), effective_force, context.caster)
					knockback_applied = true

		# ── 擊中地表 ────────────────────────────────────────
		if not surface_hit.is_empty():
			await context.manager._apply_surface_effect(context.skill, cell, surface_hit)

	context.emit_skill_used()
	await context.get_tree().create_timer(0.2).timeout
	return false


func _resolve_damage_values(context: SkillExecutionContext) -> Dictionary:
	if use_skill_values and context.skill != null:
		return {
			"base": int(context.skill.base_damage),
			"multiplier": float(context.skill.damage_multiplier),
		}
	return {
		"base": base_damage,
		"multiplier": damage_multiplier,
	}


func _resolve_knockback_force(context: SkillExecutionContext) -> int:
	if not auto_knockback:
		return 0
	if knockback_force != 0:
		return knockback_force
	if context.skill != null:
		return int(context.skill.knockback_force)
	return 0


func _resolve_surface_when_hit(context: SkillExecutionContext) -> String:
	if not surface_effect_when_hit.is_empty():
		return surface_effect_when_hit
	if context.skill != null:
		var skill_surface: String = String(context.skill.surface_effect_when_hit).strip_edges()
		if not skill_surface.is_empty():
			return skill_surface
	return ""

## Lightning is deliberately useful against mechanical enemies without becoming
## a hard gate: it costs their next turn one AP, while movement, LoS and focus
## fire remain valid answers for parties that did not bring lightning.
func _apply_mechanical_overload(context: SkillExecutionContext, target) -> void:
	if target == null or not is_instance_valid(target) or target.data == null:
		return
	if context.skill == null or int(context.skill.damage_type) != SkillData.DamageType.LIGHTNING:
		return
	if String(target.data.creature_type) != "mechanical":
		return
	context.manager.apply_ap_max_penalty(target, 1, 1)
	target.show_status_text(GameText.text("battle.status.overload", "Overload"), Color(0.72, 0.8, 1.0, 1.0))
