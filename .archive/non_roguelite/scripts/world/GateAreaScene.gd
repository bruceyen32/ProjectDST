extends "res://scripts/world/BaseAreaScene.gd"

func _get_area_node_id() -> String:
	return "gate"

func _get_area_scene_path() -> String:
	return "res://scenes/world/GateAreaScene.tscn"

func _get_level_config_path() -> String:
	return "res://resources/levels/forest_area_level_24x24.tres"

func _get_default_area_name() -> String:
	return "關口"

func _get_encounter_definitions(center_x: int, center_y: int) -> Array[Dictionary]:
	return [
		{
			"cell": Vector2i(center_x + 2, center_y + 1),
			"data": {
				"id": "gate_checkpoint_01",
				"title": "關口盤查",
				"desc": "前方關口駐有武裝小隊，正逐一盤查來往旅人。",
				"primary": "正面應對（觸發戰鬥）",
				"secondary": "繞道前進",
			},
		},
	]
