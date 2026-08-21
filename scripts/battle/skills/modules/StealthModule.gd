## Applies the shared stealth state to the caster.

class_name StealthModule
extends SkillEffectModule

const StealthSystem = preload("res://scripts/battle/StealthSystem.gd")
const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")
const GameText = preload("res://scripts/localization/GameText.gd")

@export var preserve_next_attack: bool = false
@export var preserve_next_attack_in_steam: bool = false
@export var status_text_key: String = "battle.status.stealth"
@export var status_text_color: Color = Color(0.58, 0.82, 0.92, 1.0)


func can_execute(context: SkillExecutionContext) -> bool:
	return enabled and context != null and context.manager != null and context.is_caster_valid()


func execute(context: SkillExecutionContext) -> bool:
	if not can_execute(context):
		return false
	var preserve := preserve_next_attack
	if preserve_next_attack_in_steam and SurfaceSystem.is_unit_in_steam(context.manager, context.caster):
		preserve = true
	if StealthSystem.apply_stealth(context.manager, context.caster, preserve) \
	and not status_text_key.is_empty() and context.caster.has_method("show_status_text"):
		context.caster.show_status_text(GameText.text(status_text_key, "Stealth"), status_text_color)
	return false
