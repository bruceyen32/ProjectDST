class_name BattleDialogueHistory
extends RefCounted
var _battle_counts: Dictionary = {}
var _run_service: Node
func setup(run_service: Node) -> void: _run_service = run_service
func can_play(rule: Dictionary) -> bool:
	var maximum := int(rule.get("max_per_battle", 0)); return maximum <= 0 or int(_battle_counts.get(String(rule.get("dialogue_id", "")), 0)) < maximum
func mark_played(dialogue_id: String, scope: String = "battle") -> void:
	_battle_counts[dialogue_id] = int(_battle_counts.get(dialogue_id, 0)) + 1
	if _run_service != null and is_instance_valid(_run_service): _run_service.record_seen_dialogue(dialogue_id, scope)

func has_seen(dialogue_id: String, scope: String) -> bool:
	return _run_service != null and is_instance_valid(_run_service) and scope != "battle" and scope != "none" and _run_service.has_seen_dialogue(dialogue_id, scope)
