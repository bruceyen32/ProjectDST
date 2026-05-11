extends Button

class_name RogueliteNodeCard

signal node_selected(node_id: String)

@onready var _title_label: Label = %TitleLabel
@onready var _type_label: Label = %TypeLabel
@onready var _status_label: Label = %StatusLabel

var _node_id: String = ""

const TYPE_ICON := {
	"battle": "B",
	"event": "?",
	"supply": "S",
	"elite": "E",
	"boss": "X",
}

func _ready() -> void:
	pressed.connect(func() -> void:
		node_selected.emit(_node_id)
	)

func bind(node: Dictionary) -> void:
	_node_id = String(node.get("id", ""))
	var node_type := String(node.get("type", "battle"))
	var floor := int(node.get("floor", 0))
	_title_label.text = String(TYPE_ICON.get(node_type, "N"))
	_type_label.text = "%s%d" % [GameText.text("roguelite.tower.floor_short", "F"), floor]
	var status := String(node.get("status", "locked"))
	_status_label.text = GameText.text("roguelite.node.type.%s" % node_type, node_type.capitalize())
	disabled = false
	modulate = Color(1.0, 1.0, 1.0, 1.0)
	focus_mode = Control.FOCUS_NONE
	tooltip_text = "%s\n%s" % [
		String(node.get("title", _node_id)),
		GameText.text("roguelite.node.status.%s" % status, status.capitalize()),
	]
	_apply_node_style(status, bool(node.get("selected", false)))

func _status_color(status: String) -> Color:
	match status:
		"completed":
			return Color(0.66, 0.94, 0.72, 1.0)
		"available":
			return Color(1.0, 0.93, 0.74, 1.0)
		_:
			return Color(0.78, 0.8, 0.86, 0.88)

func _apply_node_style(status: String, selected: bool) -> void:
	var base := _status_color(status)
	var ring := Color(0.16, 0.19, 0.24, 0.95)
	if selected:
		ring = Color(1.0, 0.82, 0.28, 1.0)

	var normal := StyleBoxFlat.new()
	normal.bg_color = base
	normal.border_width_left = 2
	normal.border_width_top = 2
	normal.border_width_right = 2
	normal.border_width_bottom = 2
	normal.border_color = ring
	normal.corner_radius_top_left = 999
	normal.corner_radius_top_right = 999
	normal.corner_radius_bottom_right = 999
	normal.corner_radius_bottom_left = 999
	add_theme_stylebox_override("normal", normal)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_width_left = 3
	hover.border_width_top = 3
	hover.border_width_right = 3
	hover.border_width_bottom = 3
	add_theme_stylebox_override("hover", hover)

	var disabled_style := normal.duplicate() as StyleBoxFlat
	disabled_style.bg_color = base.darkened(0.18)
	disabled_style.border_color = Color(0.28, 0.31, 0.36, 0.9)
	add_theme_stylebox_override("disabled", disabled_style)

	_title_label.modulate = Color(0.1, 0.11, 0.14, 0.94)
	_type_label.modulate = Color(0.22, 0.25, 0.31, 0.88)
	_status_label.modulate = Color(0.18, 0.21, 0.29, 0.9)
