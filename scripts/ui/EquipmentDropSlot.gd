extends PanelContainer
class_name EquipmentDropSlot

const EquipmentDataCsvLoader = preload("res://scripts/units/EquipmentDataCsvLoader.gd")
const EquipmentDataClass = preload("res://scripts/units/EquipmentData.gd")

signal item_dropped(unit_id: String, equip_type: int, payload: Dictionary)
signal unequip_requested(unit_id: String, equip_type: int)

var unit_id: String = ""
var equip_type: int = 0
var slot_title: String = ""
var equipped_item_id: String = ""
var equipped_item_name: String = ""
var equipped_item_tooltip: String = ""
var icon_texture: Texture2D = null

@onready var _icon_rect: TextureRect = %IconRect

func _ready() -> void:
	gui_input.connect(_on_gui_input)
	_apply_visuals()

func set_equipped_visual(display_name: String, icon: Texture2D, item_id: String = "", detail_tooltip: String = "") -> void:
	equipped_item_name = display_name
	icon_texture = icon
	equipped_item_id = item_id.strip_edges().to_lower()
	equipped_item_tooltip = detail_tooltip
	tooltip_text = detail_tooltip
	_apply_visuals()

func _apply_visuals() -> void:
	if _icon_rect != null:
		_icon_rect.texture = icon_texture
	if equipped_item_id.is_empty():
		modulate = Color(1.0, 1.0, 1.0, 0.35)
	else:
		modulate = Color(1.0, 1.0, 1.0, 1.0)

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var payload: Dictionary = data
	if String(payload.get("kind", "")) != "bag_item":
		return false
	var item_id := String(payload.get("item_id", "")).strip_edges().to_lower()
	if item_id.is_empty():
		return false
	var eq = EquipmentDataCsvLoader.find_equipment(item_id)
	if eq == null:
		return false
	return _is_slot_compatible(equip_type, int(eq.equip_type))

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	item_dropped.emit(unit_id, equip_type, data)

func _get_drag_data(_at_position: Vector2) -> Variant:
	if equipped_item_id.is_empty():
		return null
	var preview := PanelContainer.new()
	preview.custom_minimum_size = Vector2(56, 68)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 2)
	preview.add_child(content)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(32, 32)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.texture = icon_texture
	content.add_child(icon)

	var label := Label.new()
	label.text = equipped_item_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 9)
	content.add_child(label)

	set_drag_preview(preview)
	return {
		"kind": "equipped_item",
		"item_id": equipped_item_id,
		"unit_id": unit_id,
		"equip_type": equip_type,
	}

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_RIGHT and mouse_event.pressed:
			unequip_requested.emit(unit_id, equip_type)
			accept_event()

func _is_slot_compatible(slot_type_value: int, item_type_value: int) -> bool:
	if slot_type_value == item_type_value:
		return true
	var is_slot_hand := slot_type_value == EquipmentDataClass.EquipType.LEFT_HAND or slot_type_value == EquipmentDataClass.EquipType.RIGHT_HAND
	var is_item_hand := item_type_value == EquipmentDataClass.EquipType.LEFT_HAND or item_type_value == EquipmentDataClass.EquipType.RIGHT_HAND
	if is_slot_hand and is_item_hand:
		return true
	var is_slot_ring := slot_type_value == EquipmentDataClass.EquipType.RING_1 or slot_type_value == EquipmentDataClass.EquipType.RING_2
	var is_item_ring := item_type_value == EquipmentDataClass.EquipType.RING_1 or item_type_value == EquipmentDataClass.EquipType.RING_2
	return is_slot_ring and is_item_ring
