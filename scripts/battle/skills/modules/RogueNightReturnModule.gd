## RogueNightReturnModule.gd — 本回合下一次新版盜賊單體技能擊殺的歸返準備。

class_name RogueNightReturnModule
extends SkillEffectModule

const RogueState = preload("res://scripts/battle/skills/modules/RogueSkillState.gd")

func can_execute(context: SkillExecutionContext) -> bool:
	return enabled and context.is_caster_valid()

func execute(context: SkillExecutionContext) -> bool:
	if not can_execute(context):
		return true
	RogueState.arm_night_return(context.manager, context.caster, String(context.skill.skill_name_key))
	context.emit_skill_used([context.caster.grid_pos])
	return true

func on_turn_end(context: SkillExecutionContext) -> void:
	if context.caster != null and is_instance_valid(context.caster):
		RogueState.clear_night_return(context.manager, context.caster)

func clear_unit_state(manager, unit) -> void:
	RogueState.clear_night_return(manager, unit)
