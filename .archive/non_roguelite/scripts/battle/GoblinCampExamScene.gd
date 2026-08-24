## GoblinCampExamScene.gd -- Advanced validation stage combining elemental tactics.

extends "res://scripts/battle/BaseBattleLevelScene.gd"

func _get_default_level_config() -> LevelConfigData:
	return load("res://resources/levels/goblin_camp_exam_level_20x20.tres") as LevelConfigData
