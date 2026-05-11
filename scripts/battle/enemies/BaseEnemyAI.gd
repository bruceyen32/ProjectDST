class_name BaseEnemyAI
extends Node

const EnemyAI = preload("res://scripts/battle/EnemyAI.gd")

var owner_unit = null

func run_turn(manager) -> void:
	if owner_unit == null or not is_instance_valid(owner_unit):
		manager.advance_turn()
		return
	await EnemyAI.run_enemy_ai(manager, owner_unit)

func select_action(manager) -> Dictionary:
	return {}

func get_priority_targets(manager) -> Array:
	return []