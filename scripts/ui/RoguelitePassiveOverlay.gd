extends CanvasLayer
class_name RoguelitePassiveOverlay

signal closed

@onready var _panel: PanelContainer = $OverlayPanel
@onready var _title_label: Label = $OverlayPanel/Margin/RootVBox/Header/TitleLabel
@onready var _close_button: Button = $OverlayPanel/Margin/RootVBox/Header/CloseButton
@onready var _list: VBoxContainer = $OverlayPanel/Margin/RootVBox/Scroll/PassiveList

func _ready() -> void:
	_close_button.pressed.connect(func() -> void:
		closed.emit()
		queue_free()
	)
	if _panel != null:
		_panel.modulate = Color(1.0, 1.0, 1.0, 0.0)
		var tween := create_tween()
		tween.tween_property(_panel, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.16)

func open_with_rows(rows: Array) -> void:
	_title_label.text = GameText.text("roguelite.passive.overlay.title", "Team Passive Skills")
	_close_button.text = GameText.text("roguelite.common.close", "Close")
	for child in _list.get_children():
		child.queue_free()

	if rows.is_empty():
		var empty := Label.new()
		empty.text = GameText.text("roguelite.passive.overlay.empty", "No team passive skills selected.")
		empty.modulate = Color(0.78, 0.78, 0.72, 1.0)
		_list.add_child(empty)
		return

	for raw_row in rows:
		if typeof(raw_row) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw_row
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.tooltip_text = String(row.get("description", ""))
		_list.add_child(card)

		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 2)
		card.add_child(content)

		var title := Label.new()
		title.text = String(row.get("title", String(row.get("id", ""))))
		title.add_theme_font_size_override("font_size", 12)
		title.modulate = Color(0.94, 0.88, 0.64, 1.0)
		content.add_child(title)
