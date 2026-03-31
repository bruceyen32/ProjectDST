extends PanelContainer
class_name SharedBagDropArea

signal equipped_item_dropped(payload: Dictionary)

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	return String((data as Dictionary).get("kind", "")) == "equipped_item"

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	equipped_item_dropped.emit(data)