extends "res://scripts/world/BaseAreaScene.gd"

func _get_area_node_id() -> String:
	return "crossroad"

func _get_area_scene_path() -> String:
	return "res://scenes/world/CrossroadAreaScene.tscn"

func _get_level_config_path() -> String:
	return "res://resources/levels/forest_area_level_24x24.tres"

func _get_default_area_name() -> String:
	return "十字路口"

func _get_encounter_definitions(center_x: int, center_y: int) -> Array[Dictionary]:
	return [
		{
			"cell": Vector2i(center_x - 2, center_y),
			"data": {
				"id": "crossroad_skirmish_01",
				"title": "路口騷動",
				"desc": "交會處傳來短促兵刃聲，疑似小股敵兵盤踞。",
				"primary": "前往調查（觸發戰鬥）",
				"secondary": "先觀望",
			},
		},
	]
