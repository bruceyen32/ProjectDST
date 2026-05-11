extends RefCounted

const TrapThrowerEnemyAI = preload("res://scripts/battle/enemies/TrapThrowerEnemyAI.gd")
const WarriorEnemyAI = preload("res://scripts/battle/enemies/WarriorEnemyAI.gd")

static func create_ai(ai_behavior_tag: String):
	match ai_behavior_tag:
		"warrior":
			return WarriorEnemyAI.new()
		"trap_thrower":
			return TrapThrowerEnemyAI.new()
		_:
			return null