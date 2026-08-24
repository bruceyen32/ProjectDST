## OilFireTutorialScene.gd -- Tutorial battle entry focused on oil and fire interaction.

extends "res://scripts/battle/BaseBattleLevelScene.gd"

func _get_default_level_config() -> LevelConfigData:
	return preload("res://resources/levels/oil_fire_tutorial_level_16x16.tres")
