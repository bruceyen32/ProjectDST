class_name EnemyTeamBlackboard
extends RefCounted

## 同一場戰鬥、由敵方共享的短期戰術意圖。

var round_number: int = -1
var focus_target_id: int = 0
var reserved_cells: Dictionary = {} ## Vector2i -> unit instance id
var planned_surface_cells: Dictionary = {} ## Vector2i -> surface id
var protected_unit_ids: Dictionary = {} ## unit instance id -> true
var kill_windows: Dictionary = {} ## target instance id -> planned attacker instance id

func begin_round(next_round_number: int) -> void:
	if round_number == next_round_number:
		return
	round_number = next_round_number
	focus_target_id = 0
	reserved_cells.clear()
	planned_surface_cells.clear()
	protected_unit_ids.clear()
	kill_windows.clear()

func reserve_cell(cell: Vector2i, unit_id: int) -> bool:
	if reserved_cells.has(cell) and int(reserved_cells[cell]) != unit_id:
		return false
	reserved_cells[cell] = unit_id
	return true

func is_cell_reserved_by_other(cell: Vector2i, unit_id: int) -> bool:
	return reserved_cells.has(cell) and int(reserved_cells[cell]) != unit_id

func release_reservations_for(unit_id: int) -> void:
	for cell in reserved_cells.keys():
		if int(reserved_cells[cell]) == unit_id:
			reserved_cells.erase(cell)
