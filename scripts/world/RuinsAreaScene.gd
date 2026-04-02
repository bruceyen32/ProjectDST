extends "res://scripts/world/BaseAreaScene.gd"

const QUEST_ID := "quest_town_lost_satchel"

func _get_area_node_id() -> String:
	return "ruins"

func _get_area_scene_path() -> String:
	return "res://scenes/world/RuinsAreaScene.tscn"

func _get_level_config_path() -> String:
	return "res://resources/levels/forest_area_level_24x24.tres"

func _get_default_area_name() -> String:
	return "遺跡"

func _get_encounter_definitions(center_x: int, center_y: int) -> Array[Dictionary]:
	return [
		{
			"cell": Vector2i(center_x + 1, center_y - 1),
			"data": {
				"id": "ruins_guard_01",
				"title": "殘垣守衛",
				"desc": "破碎石柱後有可疑人影巡邏，可能是遺跡守軍。",
				"primary": "潛入接觸（觸發戰鬥）",
				"secondary": "暫時撤離",
			},
		},
	]

## 處理皮袋回收互動：推進任務至 return_to_town 並移除此格互動
func _on_npc_interaction(interaction_id: String) -> bool:
	if interaction_id != "quest_satchel_recovery":
		return false

	var eb := get_node_or_null("/root/EventBus")
	if eb != null:
		if eb.has_method("set_quest_stage"):
			eb.set_quest_stage(QUEST_ID, "return_to_town")

	# 關閉面板、更新提示
	if _npc_panel != null:
		_npc_panel.visible = false
	_hint_label.text = "你取回了文件皮袋。\n目標更新：返回邊境城鎮，向冒險者公會回報。"

	# 移除此 NPC，避免重複觸發
	_remove_npc_by_interaction_id(interaction_id)
	iso_grid.clear_highlights()
	_draw_exit_highlight()
	_draw_npc_highlight()
	_draw_encounter_highlight()
	return true
