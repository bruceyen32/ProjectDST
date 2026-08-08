class_name EnemyActionPlan
extends RefCounted

## AI 選出的不可變行動描述。執行器必須在真正執行前重新驗證。

enum ActionType {
	END_TURN,
	MOVE,
	BASIC_ATTACK,
	SKILL,
	DEFEND,
}

var action_type: ActionType = ActionType.END_TURN
var actor = null
var target_unit = null
var target_cell: Vector2i = Vector2i.ZERO
var move_path: Array[Vector2i] = []
var skill = null
var estimated_ap_cost: int = 0
var utility_score: float = 0.0
var score_breakdown: Dictionary = {}
var metrics: Dictionary = {}
var intent_key: String = ""

func describe() -> String:
	var target_text := ""
	if target_unit != null and is_instance_valid(target_unit):
		target_text = " unit=%s" % target_unit.name
	return "%s%s cell=%s ap=%d score=%.2f" % [
		ActionType.keys()[action_type],
		target_text,
		str(target_cell),
		estimated_ap_cost,
		utility_score,
	]
