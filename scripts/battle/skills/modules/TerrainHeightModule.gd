## TerrainHeightModule.gd — 可配置的地格升降與短暫高台
class_name TerrainHeightModule
extends SkillEffectModule

const BattlePassiveSystem = preload("res://scripts/battle/BattlePassiveSystem.gd")

@export var height_delta: int = 1
@export var duration_rounds: int = 0 # 0 = permanent

static var _temporary_heights_by_manager: Dictionary = {}

func execute(context: SkillExecutionContext) -> bool:
	var grid = context.get_grid()
	if grid == null:
		return false
	if await apply_height_change(context.manager, grid, context.target_cell, height_delta, duration_rounds, context.caster, context.skill):
		grid.draw_base_map()
		context.emit_skill_used([context.target_cell])
	return false

func apply_height_change(manager, grid, cell: Vector2i, delta: int, temporary_rounds: int, source_unit = null, skill = null) -> bool:
	if grid == null or not grid.is_valid_cell(cell):
		return false
	var old_height: int = grid.get_cell_height(cell)
	var new_height: int = clampi(old_height + delta, -1, 6)
	if new_height == old_height:
		return false
	if temporary_rounds > 0:
		_register_temporary_height(manager, cell, old_height, temporary_rounds)
	grid.set_cell_height(cell, new_height)
	await _sync_unit_height(grid, cell)
	BattlePassiveSystem.on_terrain_height_changed(manager, source_unit, cell, old_height, new_height, skill)
	return true

func advance_round(manager) -> void:
	if manager == null:
		return
	var manager_id: int = manager.get_instance_id()
	var entries: Dictionary = _temporary_heights_by_manager.get(manager_id, {})
	if entries.is_empty():
		return
	var grid = manager.hex_grid if manager.hex_grid != null else manager.iso_grid
	for cell in entries.keys().duplicate():
		var entry: Dictionary = entries[cell]
		entry["rounds"] = int(entry.get("rounds", 0)) - 1
		if int(entry["rounds"]) > 0:
			entries[cell] = entry
			continue
		grid.set_cell_height(cell, int(entry.get("original_height", 0)))
		await _sync_unit_height(grid, cell)
		entries.erase(cell)
	if entries.is_empty():
		_temporary_heights_by_manager.erase(manager_id)
	else:
		_temporary_heights_by_manager[manager_id] = entries
	grid.draw_base_map()

func clear_all_state(manager) -> void:
	if manager == null:
		_temporary_heights_by_manager.clear()
		return
	_temporary_heights_by_manager.erase(manager.get_instance_id())

static func _register_temporary_height(manager, cell: Vector2i, original_height: int, rounds: int) -> void:
	if manager == null:
		return
	var manager_id: int = manager.get_instance_id()
	var entries: Dictionary = _temporary_heights_by_manager.get(manager_id, {})
	var entry: Dictionary = entries.get(cell, {
		"original_height": original_height,
		"rounds": 0,
	})
	entry["rounds"] = maxi(int(entry.get("rounds", 0)), rounds)
	entries[cell] = entry
	_temporary_heights_by_manager[manager_id] = entries

static func _sync_unit_height(grid, cell: Vector2i) -> void:
	var unit = grid.get_unit_on_cell(cell)
	if unit == null or not is_instance_valid(unit):
		return
	await unit.move_to_cell(cell, grid.cell_to_world(cell), grid.get_cell_height(cell))
