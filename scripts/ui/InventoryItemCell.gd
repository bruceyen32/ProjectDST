extends PanelContainer
class_name InventoryItemCell

var item_id: String = ""
var bag_index: int = -1
var icon_texture: Texture2D = null
var item_name: String = ""
var item_tooltip: String = ""

@onready var _icon_rect: TextureRect = %IconRect
@onready var _name_label: Label = %NameLabel

func _ready() -> void:
	_apply_visuals()

func setup(new_item_id: String, new_bag_index: int, new_name: String, new_icon: Texture2D, new_tooltip: String = "") -> void:
	item_id = new_item_id
	bag_index = new_bag_index
	item_name = new_name
	icon_texture = new_icon
	item_tooltip = new_tooltip
	if _icon_rect != null:
		_icon_rect.texture = icon_texture
	if _name_label != null:
		_name_label.text = item_name
	tooltip_text = item_tooltip if not item_tooltip.is_empty() else "%s\nID: %s" % [item_name, item_id]
	_apply_visuals()

func _apply_visuals() -> void:
	if _icon_rect != null:
		_icon_rect.texture = icon_texture
	if _name_label != null:
		_name_label.text = item_name

func _get_drag_data(_at_position: Vector2) -> Variant:
	if item_id.is_empty() or bag_index < 0:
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
	label.text = item_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 9)
	content.add_child(label)

	set_drag_preview(preview)
	return {
		"kind": "bag_item",
		"item_id": item_id,
		"bag_index": bag_index,
	}
