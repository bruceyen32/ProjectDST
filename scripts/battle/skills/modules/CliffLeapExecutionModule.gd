## CliffLeapExecutionModule.gd — 高地跳向相鄰低地目標、擊退並落至原格。

class_name CliffLeapExecutionModule
extends SkillEffectModule

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")

@export var minimum_drop_height: int = 2
@export var damage_multiplier_per_height: float = 0.5

func bypasses_generic_melee_height_filter(_context: SkillExecutionContext) -> bool:
	return true

func blocks_when_rooted(_context: SkillExecutionContext) -> bool:
	return true

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	if context.manager == null or not context.is_caster_valid() or context.caster.data == null:
		return []
	var grid = context.get_grid()
	return cells.filter(func(cell):
		var target = grid.get_unit_on_cell(cell)
		return target != null and is_instance_valid(target) and target.is_alive and target.data != null \
			and target.data.team != context.caster.data.team and _get_push_cell(context, target) != Vector2i(-9999, -9999)
	)

func execute(context: SkillExecutionContext) -> bool:
	var target = context.get_target()
	if target == null or not is_instance_valid(target) or not target.is_alive or target.data == null or context.caster.data == null:
		return false
	if target.data.team == context.caster.data.team or _get_push_cell(context, target) == Vector2i(-9999, -9999):
		return false
	var grid = context.get_grid()
	var target_cell: Vector2i = target.grid_pos
	var fall_height: int = grid.get_cell_height(context.caster.grid_pos) - grid.get_cell_height(target_cell)
	await context.manager._apply_knockback(target, context.caster.grid_pos, 1, context.caster)
	if not is_instance_valid(target) or target.grid_pos == target_cell:
		return false
	var origin: Vector2i = context.caster.grid_pos
	grid.set_unit_on_cell(origin, null)
	grid.set_unit_on_cell(target_cell, context.caster)
	await context.caster.move_to_cell(target_cell, grid.cell_to_world(target_cell), grid.get_cell_height(target_cell))
	await context.manager._apply_surface_on_enter_effects(context.caster, false)
	if not context.is_caster_valid():
		return false
	var damage: int = int(context.skill.base_damage + context.caster.data.get_effective_attack() * (context.skill.damage_multiplier + float(fall_height) * damage_multiplier_per_height))
	if is_instance_valid(target) and target.is_alive:
		await CombatResolver.apply_combat_damage(context.manager, context.caster, target, damage, false, Color(0.9, 0.48, 0.28, 1), context.skill)
	context.emit_skill_used([target_cell])
	return false

func _get_push_cell(context: SkillExecutionContext, target) -> Vector2i:
	var grid = context.get_grid()
	if grid.get_cell_height(context.caster.grid_pos) - grid.get_cell_height(target.grid_pos) < minimum_drop_height:
		return Vector2i(-9999, -9999)
	var raw_dir := Vector2i(sign(target.grid_pos.x - context.caster.grid_pos.x), sign(target.grid_pos.y - context.caster.grid_pos.y))
	var direction := HexGrid.snap_to_hex_dir(raw_dir) if "map_radius" in grid else raw_dir
	var push_cell: Vector2i = target.grid_pos + direction
	if direction == Vector2i.ZERO or not grid.is_valid_cell(push_cell) or grid.is_obstacle_cell(push_cell):
		return Vector2i(-9999, -9999)
	if grid.get_unit_on_cell(push_cell) != null or grid.get_cell_terrain_variant(push_cell) in ["chasm", "deep_water"]:
		return Vector2i(-9999, -9999)
	if grid.get_cell_height(push_cell) > grid.get_cell_height(target.grid_pos):
		return Vector2i(-9999, -9999)
	return push_cell
