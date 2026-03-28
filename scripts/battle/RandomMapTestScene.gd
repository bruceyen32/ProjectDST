## RandomMapTestScene.gd -- Sandbox for testing the random map generator.
## Opens directly in Level Editor Mode so the Generate Random Map panel is
## visible immediately.  Use Save Config to write the result to disk, then
## tweak it manually with the standard tile / spawn brushes.

extends "res://scripts/battle/BaseBattleLevelScene.gd"

func _get_default_level_config() -> LevelConfigData:
	return load("res://resources/levels/random_map_test_level.tres") as LevelConfigData
