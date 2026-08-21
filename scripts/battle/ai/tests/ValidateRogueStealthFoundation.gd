extends SceneTree

const StealthSystem = preload("res://scripts/battle/StealthSystem.gd")
const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")
const TargetingSystem = preload("res://scripts/battle/TargetingSystem.gd")
const BasicAttackSystem = preload("res://scripts/battle/BasicAttackSystem.gd")
const EnemyAIScript = preload("res://scripts/battle/EnemyAI.gd")
const BattleActionServiceScript = preload("res://scripts/battle/ai/BattleActionService.gd")
const BattleManagerScript = preload("res://scripts/battle/BattleManager.gd")
const WarriorEnemyAIScript = preload("res://scripts/battle/enemies/WarriorEnemyAI.gd")
const TrapThrowerEnemyAIScript = preload("res://scripts/battle/enemies/TrapThrowerEnemyAI.gd")
const BattleUnitScene = preload("res://scenes/units/BattleUnit.tscn")
const UnitDataScript = preload("res://scripts/units/UnitData.gd")


class FakeData:
	extends RefCounted
	var team: int = 0

	func _init(next_team: int) -> void:
		team = next_team


class FakeUnit:
	extends RefCounted
	var is_alive: bool = true
	var data: FakeData
	var grid_pos: Vector2i = Vector2i.ZERO
	var stealth_indicator: bool = false

	func _init(team: int, cell: Vector2i = Vector2i.ZERO) -> void:
		data = FakeData.new(team)
		grid_pos = cell

	func set_stealth_indicator(active: bool) -> void:
		stealth_indicator = active


class FakeGrid:
	extends RefCounted
	var surfaces: Dictionary = {}

	func get_cell_surface_id(cell: Vector2i) -> String:
		return String(surfaces.get(cell, "none"))

	func is_valid_cell(_cell: Vector2i) -> bool:
		return true


class FakeManager:
	extends RefCounted
	var _rogue_stealth_units: Dictionary = {}
	var all_units: Array = []
	var hex_grid = null
	var iso_grid: FakeGrid = FakeGrid.new()


func _init() -> void:
	# Keep these references live so strict parsing covers every integration seam.
	assert(TargetingSystem != null)
	assert(BasicAttackSystem != null)
	assert(EnemyAIScript != null)
	assert(BattleActionServiceScript != null)
	assert(BattleManagerScript != null)
	assert(WarriorEnemyAIScript != null)
	assert(TrapThrowerEnemyAIScript != null)

	var manager := FakeManager.new()
	var rogue := FakeUnit.new(0, Vector2i(1, 2))
	var ally := FakeUnit.new(0)
	var enemy := FakeUnit.new(1)
	manager.all_units = [rogue, ally, enemy]

	assert(StealthSystem.apply_stealth(manager, rogue))
	assert(StealthSystem.is_stealthed(manager, rogue))
	assert(rogue.stealth_indicator)
	assert(StealthSystem.can_hostile_single_target(manager, ally, rogue))
	assert(not StealthSystem.can_hostile_single_target(manager, enemy, rogue))
	assert(StealthSystem.consume_stealth_on_attack(manager, rogue))
	assert(not StealthSystem.is_stealthed(manager, rogue))

	# Steam-enhanced stealth protects the whole next multi-hit action, not only
	# its first CombatResolver call.
	assert(StealthSystem.apply_stealth(manager, rogue, true))
	assert(not StealthSystem.consume_stealth_on_attack(manager, rogue))
	assert(not StealthSystem.consume_stealth_on_attack(manager, rogue))
	assert(StealthSystem.is_stealthed(manager, rogue))
	StealthSystem.finish_active_attack(manager, rogue)
	assert(StealthSystem.consume_stealth_on_attack(manager, rogue))
	assert(not StealthSystem.is_stealthed(manager, rogue))

	manager.iso_grid.surfaces[rogue.grid_pos] = "steam"
	assert(SurfaceSystem.is_steam_cell(manager, rogue.grid_pos))
	assert(SurfaceSystem.is_unit_in_steam(manager, rogue))
	manager.iso_grid.surfaces[rogue.grid_pos] = "fire"
	assert(not SurfaceSystem.is_unit_in_steam(manager, rogue))

	StealthSystem.apply_stealth(manager, rogue)
	StealthSystem.clear_all(manager)
	assert(manager._rogue_stealth_units.is_empty())
	assert(not rogue.stealth_indicator)

	# Real battle visuals fade only the character body; tactical UI stays opaque.
	var visual_unit = BattleUnitScene.instantiate()
	visual_unit.data = UnitDataScript.new()
	# SceneTree._init runs before @onready bindings, so bind the scene children
	# explicitly while exercising the same runtime API.
	visual_unit.sprite = visual_unit.get_node("Sprite2D")
	visual_unit.health_bar = visual_unit.get_node("HealthBar")
	visual_unit._setup_body_shape()
	manager.all_units = [visual_unit]
	assert(StealthSystem.apply_stealth(manager, visual_unit))
	assert(is_equal_approx(visual_unit.sprite.self_modulate.a, 0.5))
	assert(is_equal_approx((visual_unit.get_node("BodyMain") as CanvasItem).self_modulate.a, 0.5))
	assert(is_equal_approx(visual_unit.health_bar.self_modulate.a, 1.0))
	assert(StealthSystem.remove_stealth(manager, visual_unit))
	assert(is_equal_approx(visual_unit.sprite.self_modulate.a, 1.0))
	assert(is_equal_approx((visual_unit.get_node("BodyMain") as CanvasItem).self_modulate.a, 1.0))
	visual_unit.free()

	print("Rogue stealth foundation validation passed.")
	quit()
