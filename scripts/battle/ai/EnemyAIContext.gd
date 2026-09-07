class_name EnemyAIContext
extends RefCounted

## 單次決策使用的戰場查詢入口。後續可在此集中快取昂貴的可達格／技能目標計算。

const StealthSystem = preload("res://scripts/battle/StealthSystem.gd")

var manager = null
var actor = null
var difficulty_policy: AIDifficultyPolicy = null
var blackboard: EnemyTeamBlackboard = null
var profile: EnemyAIProfile = null
var modifiers: Array[EnemyBehaviorModifier] = []
var active_behavior_overrides: Dictionary = {}
var active_boss_phase: BossPhaseProfile = null
var boss_behavior_modules: Array[BossBehaviorModule] = []

func setup(next_manager, next_actor, next_policy: AIDifficultyPolicy, next_blackboard: EnemyTeamBlackboard) -> EnemyAIContext:
	manager = next_manager
	actor = next_actor
	difficulty_policy = next_policy
	blackboard = next_blackboard
	return self

func get_grid():
	if manager == null:
		return null
	if "hex_grid" in manager and manager.hex_grid != null:
		return manager.hex_grid
	return manager.iso_grid if "iso_grid" in manager else null

func get_enemy_units() -> Array:
	return _get_living_units_for_team(1)

func get_player_units() -> Array:
	var players := _get_living_units_for_team(0)
	if actor == null or not is_instance_valid(actor):
		return players
	return players.filter(func(unit): return StealthSystem.can_hostile_single_target(manager, actor, unit))

func is_visible_hostile(unit) -> bool:
	if unit == null or not is_instance_valid(unit) or unit.data == null:
		return false
	if actor == null or not is_instance_valid(actor) or actor.data == null:
		return false
	return int(unit.data.team) != int(actor.data.team) and StealthSystem.can_hostile_single_target(manager, actor, unit)

func get_taunt_target():
	if manager == null or actor == null or not manager.has_method("get_taunt_attack_target"):
		return null
	var target = manager.get_taunt_attack_target(actor)
	return target if is_visible_hostile(target) else null

func get_unit_by_instance_id(instance_id: int):
	if instance_id <= 0 or manager == null or not ("all_units" in manager):
		return null
	for unit in manager.all_units:
		if unit != null and is_instance_valid(unit) and unit.get_instance_id() == instance_id:
			return unit
	return null

func grid_distance(from_cell: Vector2i, to_cell: Vector2i) -> int:
	if manager != null and manager.has_method("_attack_grid_distance"):
		return int(manager._attack_grid_distance(from_cell, to_cell))
	var grid = get_grid()
	if grid != null and "map_radius" in grid:
		return grid.hex_distance(from_cell, to_cell)
	return abs(from_cell.x - to_cell.x) + abs(from_cell.y - to_cell.y)

func get_neighbors(cell: Vector2i) -> Array[Vector2i]:
	var grid = get_grid()
	if grid == null:
		return []
	if grid.has_method("get_neighbors"):
		return grid.get_neighbors(cell)
	var result: Array[Vector2i] = []
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var candidate := cell + Vector2i(dx, dy)
			if grid.is_valid_cell(candidate):
				result.append(candidate)
	return result

func _get_living_units_for_team(team: int) -> Array:
	if manager == null or not ("all_units" in manager):
		return []
	return manager.all_units.filter(func(unit):
		return unit != null and is_instance_valid(unit) and unit.is_alive and unit.data != null and int(unit.data.team) == team
	)
