## GaleLineModule.gd — 長直線風傷、定向推移與火／蒸汽的風向交互
class_name GaleLineModule
extends SkillEffectModule

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")

@export var fire_duration_rounds: int = 3

func execute(context: SkillExecutionContext) -> bool:
	var grid = context.get_grid()
	if grid == null or context.affected_cells.is_empty():
		return false
	var direction: Vector2i = Vector2i(context.affected_cells[0]) - context.get_caster_cell()
	if direction == Vector2i.ZERO:
		return false
	for cell in context.affected_cells:
		await _damage_and_push(context, grid, cell, direction)
	_apply_surface_wind(context, grid, direction)
	grid.draw_base_map()
	context.emit_skill_used(context.affected_cells)
	return false

func _damage_and_push(context: SkillExecutionContext, grid, cell: Vector2i, direction: Vector2i) -> void:
	var target = grid.get_unit_on_cell(cell)
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if target.data == null or context.caster == null or context.caster.data == null:
		return
	if target.data.team == context.caster.data.team:
		return
	var damage := maxi(1, int(context.skill.base_damage + context.caster.data.get_effective_attack() * context.skill.damage_multiplier))
	var hit_result: Dictionary = await CombatResolver.apply_combat_damage(context.manager, context.caster, target, damage, true, Color(0.72, 0.9, 1.0, 1.0), context.skill)
	var displaced_target = hit_result.get("final_target", target)
	if is_instance_valid(displaced_target) and displaced_target.is_alive and context.manager._can_displace_target(displaced_target):
		# The source is one cell upwind, making every hit travel in the chosen line direction.
		await context.manager._apply_knockback(displaced_target, displaced_target.grid_pos - direction, 1, context.caster)

func _apply_surface_wind(context: SkillExecutionContext, grid, direction: Vector2i) -> void:
	var fires: Array = []
	var steams: Array = []
	for cell in context.affected_cells:
		match String(grid.get_cell_surface_id(cell)):
			"fire": fires.append(cell)
			"steam": steams.append(cell)
	for fire_cell in fires:
		var distance := 2 if context.manager._count_team_passive("passive_windborne_flame") > 0 else 1
		var destination: Vector2i = fire_cell + direction * distance
		if _can_receive_surface(grid, destination):
			grid.set_cell_surface(destination, "fire", false, fire_duration_rounds)
	# Steam commonly sits on water.  Restore the old underlying surface first, then
	# let the whole snapshot advance over empty ground or water and preserve water
	# as the destination's expiry restore surface.
	var steam_snapshots: Array[Dictionary] = []
	for steam_cell in steams:
		steam_snapshots.append({
			"cell": steam_cell,
			"restore_surface": String(grid.surface_expiry_restore_by_cell.get(steam_cell, "")),
		})
	for snapshot in steam_snapshots:
		var source_cell: Vector2i = snapshot["cell"]
		var source_restore := String(snapshot["restore_surface"])
		if source_restore.is_empty():
			grid.clear_cell_surface(source_cell)
		else:
			grid.set_cell_surface(source_cell, source_restore, false)
	for snapshot in steam_snapshots:
		var source_cell: Vector2i = snapshot["cell"]
		var destination: Vector2i = source_cell + direction
		if _can_receive_steam(grid, destination):
			var destination_restore := "water" if grid.get_cell_surface_id(destination) == "water" else ""
			grid.set_cell_surface(destination, "steam", false, fire_duration_rounds, destination_restore)
		else:
			var source_restore := String(snapshot["restore_surface"])
			grid.set_cell_surface(source_cell, "steam", false, fire_duration_rounds, source_restore)

func _can_receive_surface(grid, cell: Vector2i) -> bool:
	return grid.is_valid_cell(cell) and not grid.is_obstacle_cell(cell) and grid.get_cell_surface_id(cell) == "none"

func _can_receive_steam(grid, cell: Vector2i) -> bool:
	if not grid.is_valid_cell(cell) or grid.is_obstacle_cell(cell):
		return false
	return grid.get_cell_surface_id(cell) in ["none", "water"]
