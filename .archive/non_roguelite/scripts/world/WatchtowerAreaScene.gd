extends "res://scripts/world/BaseAreaScene.gd"

const QUEST_ID := "quest_town_lost_satchel"

func _get_area_node_id() -> String:
	return "watchtower"

func _get_area_scene_path() -> String:
	return "res://scenes/world/WatchtowerAreaScene.tscn"

func _get_level_config_path() -> String:
	return "res://resources/levels/forest_area_level_24x24.tres"

func _get_default_area_name() -> String:
	return "哨塔"

func _get_encounter_definitions(center_x: int, center_y: int) -> Array[Dictionary]:
	return [
		{
			"cell": Vector2i(center_x, center_y - 3),
			"data": {
				"id": "watchtower_breach_01",
				"title": "塔下封鎖",
				"desc": "哨塔下方被敵方封鎖，需突破防線才能接近。",
				"primary": "強行突破（觸發戰鬥）",
				"secondary": "整理隊形",
			},
		},
	]

## 處理皮袋任務線索互動：推進任務至 go_ruins 並移除此格 NPC
func _on_npc_interaction(interaction_id: String) -> bool:
	if interaction_id != "quest_scout_clue":
		return false

	var eb := get_node_or_null("/root/EventBus")
	if eb != null:
		if eb.has_method("set_quest_stage"):
			eb.set_quest_stage(QUEST_ID, "go_ruins")

	# 關閉面板、更新提示
	if _npc_panel != null:
		_npc_panel.visible = false
	_hint_label.text = "斥候：「遺跡在東南方向，小心拾荒者設了陷阱。」\n目標更新：前往沉陷遺跡回收遺失的文件皮袋。"

	# 移除此 NPC，避免重複觸發
	_remove_npc_by_interaction_id(interaction_id)
	iso_grid.clear_highlights()
	_draw_exit_highlight()
	_draw_npc_highlight()
	_draw_encounter_highlight()
	return true
