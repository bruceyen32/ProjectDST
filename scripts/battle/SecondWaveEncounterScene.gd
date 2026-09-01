extends "res://scripts/battle/BaseBattleLevelScene.gd"
func _get_default_level_config() -> LevelConfigData:
	return load("res://resources/levels/enemy_second_wave_level.tres") as LevelConfigData
