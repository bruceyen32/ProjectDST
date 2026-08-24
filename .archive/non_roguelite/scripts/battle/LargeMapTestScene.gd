## LargeMapTestScene.gd -- Large-map validation using shared level template.

extends "res://scripts/battle/BaseBattleLevelScene.gd"

func _get_default_level_config() -> LevelConfigData:
	return preload("res://resources/levels/large_map_test_level.tres")
