extends "res://scripts/world/BaseAreaScene.gd"

func _get_area_node_id() -> String:
	return "forest"

func _get_area_scene_path() -> String:
	return "res://scenes/world/ForestAreaScene.tscn"

func _get_level_config_path() -> String:
	return "res://resources/levels/forest_area_level_24x24.tres"

func _get_default_area_name() -> String:
	return "森林區域"

func _get_encounter_definitions(center_x: int, center_y: int) -> Array[Dictionary]:
	return [
		{
			"cell": Vector2i(center_x, center_y - 2),
			"data": {
				"id": "forest_ambush_01",
				"title": "異常痕跡",
				"desc": "地上有新鮮拖行痕跡與破碎箭桿，可能有伏擊者。",
				"primary": "調查（觸發戰鬥）",
				"secondary": "稍後再來",
			},
		},
	]

func _get_enemy_unit_ids_for_encounter(_encounter_id: String) -> Array[String]:
	return ["enemy_warrior", "enemy_archer_fast", "enemy_archer_scout"]
