extends SceneTree

const EnemyAIContextScript = preload("res://scripts/battle/ai/EnemyAIContext.gd")
const StealthSystem = preload("res://scripts/battle/StealthSystem.gd")

class MockData:
	extends RefCounted
	var team: int
	func _init(next_team: int) -> void:
		team = next_team

class MockUnit:
	extends Node
	var is_alive := true
	var data: MockData
	func _init(team: int) -> void:
		data = MockData.new(team)

class MockManager:
	extends Node
	var all_units: Array = []
	var _rogue_stealth_units: Dictionary = {}

func _init() -> void:
	var manager := MockManager.new()
	var enemy := MockUnit.new(1)
	var rogue := MockUnit.new(0)
	var ally := MockUnit.new(0)
	root.add_child(manager)
	root.add_child(enemy)
	root.add_child(rogue)
	root.add_child(ally)
	manager.all_units = [enemy, rogue, ally]
	var context = EnemyAIContextScript.new()
	context.manager = manager
	context.actor = enemy
	assert(context.get_player_units().size() == 2, "both visible players are AI targets")
	assert(StealthSystem.apply_stealth(manager, rogue), "rogue enters stealth")
	var visible: Array = context.get_player_units()
	assert(visible.size() == 1 and visible[0] == ally, "stealthed rogue is removed from AI target perception")
	assert(not context.is_visible_hostile(rogue), "stealthed rogue is not an AI-visible hostile")
	print("Enemy AI stealth visibility validation passed.")
	quit(0)
