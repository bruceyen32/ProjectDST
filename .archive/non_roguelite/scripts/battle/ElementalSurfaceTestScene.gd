## ElementalSurfaceTestScene.gd -- Elemental surface validation using shared level template.

extends "res://scripts/battle/BaseBattleLevelScene.gd"

func _get_default_level_config() -> LevelConfigData:
	return preload("res://resources/levels/elemental_surface_test_level.tres")
