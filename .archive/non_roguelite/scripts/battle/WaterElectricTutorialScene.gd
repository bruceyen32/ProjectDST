## WaterElectricTutorialScene.gd -- Tutorial battle focused on water and lightning interaction.

extends "res://scripts/battle/BaseBattleLevelScene.gd"

func _get_default_level_config() -> LevelConfigData:
	return preload("res://resources/levels/water_electric_tutorial_level_16x16.tres")
