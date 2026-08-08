## JumpDownImpactModule.gd — 一般跳下落地時的範圍傷害與擊退反應。

class_name JumpDownImpactModule
extends SkillEffectModule

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const GameText = preload("res://scripts/localization/GameText.gd")

@export var minimum_fall_height: int = 2
@export var base_damage: int = 8
@export var damage_multiplier_per_height: float = 0.3
@export var knockback_force: int = 1
@export var status_text_key: String = "battle.status.cliff_crash"

func on_jump_down(context: SkillExecutionContext, origin_cell: Vector2i, landing_cell: Vector2i) -> void:
	if not enabled or not context.is_caster_valid():
		return
	var grid = context.get_grid()
	var fall_height: int = grid.get_cell_height(origin_cell) - grid.get_cell_height(landing_cell)
	if fall_height < minimum_fall_height:
		return
	context.caster.show_status_text(GameText.text(status_text_key, "Cliff Crash"), Color(0.92, 0.48, 0.28, 1))
	var damage: int = int(base_damage + context.caster.data.get_effective_attack() * float(fall_height) * damage_multiplier_per_height)
	var targets: Array = []
	for cell in grid.get_neighbors(landing_cell):
		var target = grid.get_unit_on_cell(cell)
		if target != null and is_instance_valid(target) and target.is_alive and target.data != null and target.data.team != context.caster.data.team:
			targets.append(target)
	for target in targets:
		if not is_instance_valid(target) or not target.is_alive:
			continue
		var hit_result: Dictionary = await CombatResolver.apply_combat_damage(context.manager, context.caster, target, damage, true, Color(0.92, 0.48, 0.28, 1), context.skill)
		var displaced_target = hit_result.get("final_target", target)
		if is_instance_valid(displaced_target) and displaced_target.is_alive and context.manager._can_displace_target(displaced_target):
			await context.manager._apply_knockback(displaced_target, landing_cell, knockback_force, context.caster)
