extends SceneTree

const BattlePassiveSystem = preload("res://scripts/battle/BattlePassiveSystem.gd")
const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
const StealthSystem = preload("res://scripts/battle/StealthSystem.gd")
const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")

class MockData:
	extends RefCounted
	var team: int
	var move_rate := 3
	var max_ap := 8
	var max_hp := 100
	func _init(new_team: int) -> void:
		team = new_team
	func get_effective_max_hp() -> int:
		return max_hp

class MockUnit:
	extends Node2D
	var data: MockData
	var grid_pos := Vector2i.ZERO
	var current_hp := 100
	var current_ap := 4
	var movement_buffer := 0
	var is_alive := true
	var cooldown_reduction := 0
	func _init(team: int, unit_id: String = "") -> void:
		data = MockData.new(team)
		if unit_id != "":
			set_meta("unit_id", unit_id)
	func show_status_text(_text: String, _color: Color) -> void:
		pass
	func set_stealth_indicator(_active: bool) -> void:
		pass
	func set_off_balance_indicator(_active: bool) -> void:
		pass
	func reduce_skill_cooldown_by_key(_key: String, amount: int) -> bool:
		cooldown_reduction += amount
		return true
	func reduce_skill_cooldowns(amount: int) -> int:
		cooldown_reduction += amount
		return 1
	func take_damage(amount: int, _defer_death: bool = false, _color: Color = Color.WHITE) -> void:
		current_hp = maxi(0, current_hp - amount)
		is_alive = current_hp > 0
	func heal(amount: int) -> void:
		current_hp = mini(data.max_hp, current_hp + amount)

class MockGrid:
	extends RefCounted
	var units: Dictionary = {}
	var surfaces: Dictionary = {}
	var heights: Dictionary = {}
	func get_neighbors(cell: Vector2i) -> Array[Vector2i]:
		return [cell + Vector2i(1, 0), cell + Vector2i(-1, 0), cell + Vector2i(0, 1), cell + Vector2i(0, -1)]
	func get_unit_on_cell(cell: Vector2i):
		return units.get(cell, null)
	func get_cell_surface_id(cell: Vector2i) -> String:
		return String(surfaces.get(cell, "none"))
	func get_cell_height(cell: Vector2i) -> int:
		return int(heights.get(cell, 0))
	func is_valid_cell(_cell: Vector2i) -> bool:
		return true

class MockManager:
	extends Node
	var hex_grid: MockGrid
	var iso_grid = null
	var EventBus: Node
	var round_number := 1
	var all_units: Array = []
	var _team_passive_ids: Array[String] = []
	var _skill_runtime_context: Dictionary = {}
	var _rogue_stealth_units: Dictionary = {}
	var _burning_rounds_by_unit: Dictionary = {}
	var _guard_rounds_by_unit: Dictionary = {}
	var _counter_rounds_by_unit: Dictionary = {}
	var _root_rounds_by_unit: Dictionary = {}
	var _off_balance_rounds_by_unit: Dictionary = {}
	var _frozen_rounds_by_unit: Dictionary = {}
	var _armor_break_rounds_by_unit: Dictionary = {}
	var _timed_statuses_by_id: Dictionary = {}
	var PASSIVE_PIN_PUNISH := "passive_pin_punish"
	var PASSIVE_BREACH_STRIKE := "passive_breach_strike"
	var PASSIVE_CONDUCTANCE := "passive_conductance"
	var PASSIVE_AREA_SURGE := "passive_area_surge"
	var PASSIVE_REACH_EXTEND := "passive_reach_extend"
	var PASSIVE_SHOVE_EXTENSION := "passive_shove_extension"
	var TAG_DISPLACE := "[displace]"
	var TAG_AOE := "[aoe]"
	var TAG_RANGED := "[ranged]"
	var TAG_PROJECTILE := "[projectile]"
	var TAG_SHOCK := "[shock]"
	func _get_mage_tuning_int(_section: String, _key: String, fallback: int) -> int:
		return fallback

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var run = get_root().get_node_or_null("RogueliteRun")
	var event_bus = get_root().get_node_or_null("EventBus")
	assert(run != null and event_bus != null, "roguelite autoloads are required")
	run.start_new_run()
	var manager := MockManager.new()
	manager.name = "P2RuntimeManager"
	manager.hex_grid = MockGrid.new()
	manager.EventBus = event_bus
	get_root().add_child(manager)

	var rogue := MockUnit.new(0, "player_rogue")
	var enemy := MockUnit.new(1)
	manager.add_child(rogue)
	manager.add_child(enemy)
	manager.all_units = [rogue, enemy]
	assert(bool(run.debug_grant_class_passive("player_rogue", "p0_rogue_afterimage").get("ok", false)), "afterimage granted")
	assert(bool(run.debug_grant_class_passive("player_rogue", "p0_rogue_clean_exit").get("ok", false)), "clean exit granted")
	var ambush = SkillDataCsvLoader.load_skill("rogue_ambush_stab")
	assert(StealthSystem.apply_stealth(manager, rogue), "rogue enters stealth")
	BattlePassiveSystem.after_skill_damage(manager, rogue, enemy, ambush, 10)
	StealthSystem.consume_stealth_on_attack(manager, rogue)
	assert(not StealthSystem.is_stealthed(manager, rogue), "backstab consumes stealth before movement")
	BattlePassiveSystem.on_unit_moved(manager, rogue, Vector2i.ZERO, Vector2i(1, 0))
	assert(StealthSystem.is_stealthed(manager, rogue), "afterimage restores stealth after the next move")
	enemy.is_alive = false
	var buffer_before := rogue.movement_buffer
	BattlePassiveSystem.after_skill_damage(manager, rogue, enemy, ambush, 10)
	assert(rogue.movement_buffer == buffer_before + rogue.data.move_rate, "clean exit grants one free movement cell budget")

	var warrior := MockUnit.new(0, "player_warrior")
	var enemy_two := MockUnit.new(1)
	enemy.is_alive = true
	enemy.current_hp = 100
	manager.add_child(warrior)
	manager.add_child(enemy_two)
	manager.hex_grid.units[warrior.grid_pos + Vector2i(1, 0)] = enemy
	manager.hex_grid.units[warrior.grid_pos + Vector2i(-1, 0)] = enemy_two
	assert(bool(run.debug_grant_class_passive("player_warrior", "p0_warrior_last_line").get("ok", false)), "last line granted")
	assert(BattlePassiveSystem.apply_incoming_damage_modifiers(manager, warrior, 100) == 80, "last line reduces surrounded incoming damage")
	BattlePassiveSystem.on_unit_turn_started(manager, warrior)
	assert(warrior.movement_buffer == -warrior.data.move_rate, "last line charges one extra movement AP while surrounded")
	var shoulder = SkillDataCsvLoader.load_skill("warrior_shoulder_charge")
	shoulder.set_meta("roguelite_mutation_ids", ["shoulder_heavy_impact"])
	enemy_two.is_alive = true
	BattlePassiveSystem.after_skill_damage(manager, warrior, enemy_two, shoulder, 10)
	assert(int(manager._root_rounds_by_unit.get(enemy_two.get_instance_id(), 0)) == 1, "rule mutation applies Root instead of only changing numbers")

	var cleric := MockUnit.new(0, "player_cleric")
	var ally := MockUnit.new(0)
	ally.grid_pos = Vector2i(2, 0)
	manager.add_child(cleric)
	manager.add_child(ally)
	manager.hex_grid.surfaces[ally.grid_pos] = "water"
	SurfaceSystem.register_blessed_water(manager, ally.grid_pos, 0, 4)
	assert(bool(run.debug_grant_class_passive("player_cleric", "p0_cleric_current_pull").get("ok", false)), "current pull granted")
	BattlePassiveSystem.on_knockback_resolved(manager, ally, cleric, 0, 0)
	assert(ally.movement_buffer == ally.data.move_rate, "current pull grants free movement in blessed water")

	# The shipping fixed party has no Shaman slot yet; debug-grant the Shaman
	# rules to the warrior-owned fixture so the owner-scoped runtime can still be exercised.
	var shaman := MockUnit.new(0, "player_warrior")
	var raised_ally := MockUnit.new(0)
	shaman.current_ap = 2
	raised_ally.current_ap = 2
	raised_ally.grid_pos = Vector2i(3, 0)
	manager.add_child(shaman)
	manager.add_child(raised_ally)
	manager.hex_grid.units[raised_ally.grid_pos] = raised_ally
	for passive_id in ["p0_shaman_pathgift", "p0_shaman_wind_ladder", "p0_shaman_fault_memory"]:
		assert(bool(run.debug_grant_class_passive("player_warrior", passive_id).get("ok", false)), "shaman passive granted")
	var lift = SkillDataCsvLoader.load_skill("shaman_earth_lift")
	lift.set_meta("roguelite_mutation_ids", ["lift_efficient_pillar"])
	BattlePassiveSystem.on_terrain_height_changed(manager, shaman, raised_ally.grid_pos, 0, 1, lift)
	assert(raised_ally.movement_buffer == raised_ally.data.move_rate, "pathgift grants movement on first raised ally")
	assert(raised_ally.current_ap == 3, "wind ladder grants AP to a raised ally")
	assert(int(manager._guard_rounds_by_unit.get(raised_ally.get_instance_id(), 0)) == 1, "earth lift mutation guards a raised ally")
	BattlePassiveSystem.on_terrain_height_changed(manager, shaman, Vector2i(4, 0), 0, 1, lift)
	assert(shaman.current_ap == 3, "fault memory refunds AP on the second terrain change")

	print("[RogueliteP2RuntimeRulesSmokeTest] PASS")
	quit(0)
