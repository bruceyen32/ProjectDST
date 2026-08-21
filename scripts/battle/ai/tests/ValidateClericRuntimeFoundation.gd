extends SceneTree

const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")
const FirstHitWardModuleScript = preload("res://scripts/battle/skills/modules/FirstHitWardModule.gd")

class FakeData:
	extends RefCounted
	var team: int = 0

class FakeUnit:
	extends Node
	var data := FakeData.new()
	var current_hp: int = 50
	var is_alive: bool = true
	var grid_pos := Vector2i.ZERO

	func heal(amount: int) -> void:
		current_hp += amount

	func show_status_text(_text: String, _color: Color) -> void:
		pass

class FakeGrid:
	extends RefCounted
	var surfaces: Dictionary = {}

	func get_cell_surface_id(cell: Vector2i) -> String:
		return String(surfaces.get(cell, "none"))

	func is_valid_cell(_cell: Vector2i) -> bool:
		return true

	func get_neighbors(cell: Vector2i) -> Array:
		return [cell + Vector2i.RIGHT, cell + Vector2i.LEFT, cell + Vector2i.UP, cell + Vector2i.DOWN]

class FakeManager:
	extends RefCounted
	var hex_grid := FakeGrid.new()
	var iso_grid = null
	var _skill_runtime_context: Dictionary = {}

func _init() -> void:
	_validate_blessed_water_quota()
	_validate_blessed_water_component()
	_validate_first_hit_ward()
	print("Cleric runtime foundation validation passed.")
	quit()

func _validate_blessed_water_quota() -> void:
	var manager := FakeManager.new()
	var ally := FakeUnit.new()
	ally.data.team = 0
	ally.grid_pos = Vector2i(2, 3)
	manager.hex_grid.surfaces[ally.grid_pos] = "water"
	SurfaceSystem.register_blessed_water(manager, ally.grid_pos, 0, 7)
	SurfaceSystem._try_apply_blessed_water_recovery(manager, ally)
	assert(ally.current_hp == 57, "First Blessed Water entry must heal")
	SurfaceSystem._try_apply_blessed_water_recovery(manager, ally)
	assert(ally.current_hp == 57, "Repeated entry in the same action cycle must not heal")
	SurfaceSystem.reset_blessed_water_recovery_for_turn(manager, ally)
	SurfaceSystem._try_apply_blessed_water_recovery(manager, ally)
	assert(ally.current_hp == 64, "Blessed Water quota must reset on the unit's next turn")
	manager.hex_grid.surfaces[ally.grid_pos] = "electrified_water"
	SurfaceSystem.prune_blessed_water_metadata(manager)
	SurfaceSystem.reset_blessed_water_recovery_for_turn(manager, ally)
	SurfaceSystem._try_apply_blessed_water_recovery(manager, ally)
	assert(ally.current_hp == 64, "Converted water must lose its blessing")
	ally.free()

func _validate_blessed_water_component() -> void:
	var manager := FakeManager.new()
	var first := Vector2i(4, 4)
	var second := Vector2i(5, 4)
	var other_team := Vector2i(6, 4)
	for cell in [first, second, other_team]:
		manager.hex_grid.surfaces[cell] = "water"
	SurfaceSystem.register_blessed_water(manager, first, 0, 4)
	SurfaceSystem.register_blessed_water(manager, second, 0, 4)
	SurfaceSystem.register_blessed_water(manager, other_team, 1, 4)
	var component := SurfaceSystem.get_connected_blessed_water_cells(manager, first, 0)
	assert(component.size() == 2 and component.has(first) and component.has(second), "Component must include only connected Blessed Water owned by the caster team")

func _validate_first_hit_ward() -> void:
	var manager := FakeManager.new()
	var target := FakeUnit.new()
	var enemy := FakeUnit.new()
	target.data.team = 0
	enemy.data.team = 1
	manager._skill_runtime_context[FirstHitWardModuleScript.STATE_KEY] = {target.get_instance_id(): 0.7}
	assert(FirstHitWardModuleScript.consume_damage_reduction(manager, target, enemy, 100) == 30, "Ward must reduce the first enemy hit by 70%")
	assert(FirstHitWardModuleScript.consume_damage_reduction(manager, target, enemy, 100) == 100, "Ward must be consumed after one hit")
	manager._skill_runtime_context[FirstHitWardModuleScript.STATE_KEY] = {target.get_instance_id(): 0.7}
	var ally_attacker := FakeUnit.new()
	ally_attacker.data.team = 0
	assert(FirstHitWardModuleScript.consume_damage_reduction(manager, target, ally_attacker, 100) == 100, "Friendly damage must not consume Ward")
	target.free()
	enemy.free()
	ally_attacker.free()
