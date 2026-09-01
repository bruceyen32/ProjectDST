## Fixed encounter for validating enemy pressure, guarding and telegraphed rift execution.
extends "res://scripts/battle/BaseBattleLevelScene.gd"

const TEST_LEVEL_MENU_SCENE := "res://scenes/ui/TestLevelSelectScene.tscn"

func _get_default_level_config() -> LevelConfigData:
	return load("res://resources/levels/enemy_skill_pipeline_level.tres") as LevelConfigData

func _ready() -> void:
	super._ready()
	if battle_ui != null and battle_ui.has_method("set_victory_return"):
		battle_ui.set_victory_return(TEST_LEVEL_MENU_SCENE, "返回測試關卡選單")