## BattleScene.gd -- Main battle scene entry using shared level template.

extends "res://scripts/battle/BaseBattleLevelScene.gd"

func _get_default_level_config() -> LevelConfigData:
	return preload("res://resources/levels/battle_scene_level.tres")
