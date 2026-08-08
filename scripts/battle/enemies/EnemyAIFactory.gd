extends RefCounted

const EnemyAIControllerScript = preload("res://scripts/battle/ai/EnemyAIController.gd")

static func create_ai(ai_behavior_tag: String):
	var controller = EnemyAIControllerScript.new()
	# 保留舊 API；沒有 UnitData 時 controller 會在首回合由 owner_unit 完成設定。
	controller.configure_behavior_tag(ai_behavior_tag)
	return controller

static func create_ai_for_unit(data):
	if data == null:
		return null
	var controller = EnemyAIControllerScript.new()
	controller.configure_for_unit(data)
	return controller
