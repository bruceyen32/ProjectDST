class_name SurfaceSymbiosisModule
extends SkillEffectModule

const GameText = preload("res://scripts/localization/GameText.gd")

## A small passive sustain hook used by fungus enemies.  It rewards holding their
## prepared ground without making any one terrain tile mandatory for victory.
@export var surface_ids: PackedStringArray = ["mud", "water"]
@export var heal_amount: int = 6

func on_turn_start(context: SkillExecutionContext) -> void:
	if context.manager == null or not context.is_caster_valid():
		return
	var grid = context.get_grid()
	if grid == null or String(grid.get_cell_surface_id(context.caster.grid_pos)) not in surface_ids:
		return
	if context.caster.current_hp >= context.caster.data.get_effective_max_hp():
		return
	context.caster.heal(heal_amount)
	context.caster.show_status_text(GameText.text("battle.status.symbiosis", "Symbiosis"), Color(0.62, 0.9, 0.58, 1.0))
