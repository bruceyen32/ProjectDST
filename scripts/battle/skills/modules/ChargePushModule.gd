## ChargePushModule.gd — 指定敵人的貼身突進與擊退。
## 可用於任何「衝至目標相鄰格，再向外推移」的近戰技能。

class_name ChargePushModule
extends SkillEffectModule

const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const GameText = preload("res://scripts/localization/GameText.gd")

@export var max_up: int = 0
@export var max_down: int = 1
@export var apply_off_balance_on_collision_or_fall: bool = true

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	if context.manager == null or not context.is_caster_valid() or context.caster.data == null:
		return []
	var grid = context.get_grid()
	return cells.filter(func(cell):
		var target = grid.get_unit_on_cell(cell)
		return target != null and is_instance_valid(target) and target.is_alive and target.data != null \
			and target.data.team != context.caster.data.team \
			and context.manager.can_target_with_height(context.caster.grid_pos, target.grid_pos, max_up, max_down) \
			and _get_landing_cell(context, target) != Vector2i(-9999, -9999)
	)

func execute(context: SkillExecutionContext) -> bool:
	var target = context.get_target()
	if target == null or not is_instance_valid(target) or not target.is_alive or target.data == null or context.caster.data == null:
		return false
	if target.data.team == context.caster.data.team or not context.manager.can_target_with_height(context.caster.grid_pos, target.grid_pos, max_up, max_down):
		return false
	var landing: Vector2i = _get_landing_cell(context, target)
	if landing == Vector2i(-9999, -9999):
		return false
	var grid = context.get_grid()
	var origin: Vector2i = context.caster.grid_pos
	if landing != origin:
		grid.set_unit_on_cell(origin, null)
		grid.set_unit_on_cell(landing, context.caster)
		await context.caster.move_to_cell(landing, grid.cell_to_world(landing), grid.get_cell_height(landing))
	if not is_instance_valid(target) or not target.is_alive:
		return false
	var result: Dictionary = await context.manager._apply_knockback(target, context.caster.grid_pos, context.skill.knockback_force, context.caster)
	if apply_off_balance_on_collision_or_fall and (bool(result.get("collided", false)) or int(result.get("fall_height", 0)) > 0):
		StatusSystem.apply_off_balance(context.manager, target)
		target.show_status_text(GameText.text("battle.status.off_balance", "Off Balance"), Color(1, 0.82, 0.5, 1))
	context.emit_skill_used([context.target_cell])
	return false

func blocks_when_rooted(_context: SkillExecutionContext) -> bool:
	return true

func _get_landing_cell(context: SkillExecutionContext, target) -> Vector2i:
	var grid = context.get_grid()
	var raw_dir := Vector2i(sign(target.grid_pos.x - context.caster.grid_pos.x), sign(target.grid_pos.y - context.caster.grid_pos.y))
	var direction := HexGrid.snap_to_hex_dir(raw_dir) if "map_radius" in grid else raw_dir
	if direction == Vector2i.ZERO:
		return Vector2i(-9999, -9999)
	var landing: Vector2i = target.grid_pos - direction
	if landing == context.caster.grid_pos:
		return landing
	if not grid.is_valid_cell(landing) or grid.get_cell_height(landing) > grid.get_cell_height(context.caster.grid_pos):
		return Vector2i(-9999, -9999)
	if not grid.can_traverse(context.caster.grid_pos, landing, context.caster):
		return Vector2i(-9999, -9999)
	return landing
