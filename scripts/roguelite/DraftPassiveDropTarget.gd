extends PanelContainer
class_name DraftPassiveDropTarget

signal passive_choice_dropped(payload: Dictionary)

@onready var RogueliteRun: Node = get_node("/root/RogueliteRun")

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	if RogueliteRun == null:
		return false
	if int(RogueliteRun.get_draft_picks_remaining()) <= 0:
		return false
	if RogueliteRun.has_method("get_selected_passive_ids") and RogueliteRun.has_method("get_team_passive_slot_count") \
			and RogueliteRun.get_selected_passive_ids().size() >= int(RogueliteRun.get_team_passive_slot_count()):
		return false
	var payload: Dictionary = data
	if String(payload.get("kind", "")) != "draft_choice_card":
		return false
	return String(payload.get("effect_type", "")) == "grant_passive"

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	passive_choice_dropped.emit(data)
