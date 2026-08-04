## ProjectileModule.gd — 投射物播放模組
##
## 在 execute_pre_damage 階段播放投射物動畫（從施法者飛向目標格）。
## 不處理傷害本身 — 通常作為 DamageModule / HealModule 的前置模組。

class_name ProjectileModule
extends SkillEffectModule

# ── 基本設定 ──────────────────────────────────────────────────
## 投射物顏色
@export var projectile_color: Color = Color(1.0, 1.0, 1.0, 1.0)

## 投射物飛行速度
@export var projectile_speed: float = 800.0


func can_execute(context: SkillExecutionContext) -> bool:
	return enabled


func execute_pre_damage(context: SkillExecutionContext) -> void:
	if context.manager == null or not context.is_caster_valid():
		return

	var grid = context.get_grid()
	if grid == null:
		return

	await context.manager._play_projectile(
		grid.cell_to_world(context.get_caster_cell()),
		grid.cell_to_world(context.target_cell),
		projectile_color,
		projectile_speed
	)


func execute(context: SkillExecutionContext) -> bool:
	# 投射物本身不產生遊戲邏輯效果 — 交由後續模組（如 DamageModule）處理
	return false
