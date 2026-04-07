extends Button

signal node_selected(node_id: String)

@onready var _title_label: Label = %TitleLabel
@onready var _type_label: Label = %TypeLabel
@onready var _status_label: Label = %StatusLabel

var _node_id: String = ""

func _ready() -> void:
	pressed.connect(func() -> void:
		node_selected.emit(_node_id)
	)

func bind(node: Dictionary) -> void:
	_node_id = String(node.get("id", ""))
	_title_label.text = String(node.get("title", _node_id))
	_type_label.text = GameText.text("roguelite.node.type.%s" % String(node.get("type", "battle")), String(node.get("type", "battle")).capitalize())
	var status := String(node.get("status", "locked"))
	_status_label.text = GameText.text("roguelite.node.status.%s" % status, status.capitalize())
	disabled = status != "available"
	modulate = _status_color(status)

func _status_color(status: String) -> Color:
	match status:
		"completed":
			return Color(0.66, 0.94, 0.72, 1.0)
		"available":
			return Color(1.0, 0.93, 0.74, 1.0)
		_:
			return Color(0.78, 0.8, 0.86, 0.88)