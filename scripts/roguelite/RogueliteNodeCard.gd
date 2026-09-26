extends Button
class_name RogueliteNodeCard

signal node_selected(node_id: String)
const Art = preload("res://scripts/roguelite/RogueliteRouteArt.gd")
var _node_id := ""
var _icon: TextureRect
var _selected := false
var _status := "locked"

func _ready() -> void:
	$Margin.hide()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_icon = Art.image(null, self)
	_icon.position = Vector2(6, 6)
	_icon.size = Vector2(64, 64)
	pressed.connect(func() -> void: node_selected.emit(_node_id))
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)

func bind(node: Dictionary) -> void:
	_node_id = String(node.get("id", ""))
	_status = String(node.get("status", "locked"))
	_selected = bool(node.get("selected", false))
	_icon.texture = Art.icon(String(node.get("type", "battle")))
	_icon.modulate.a = 1.0 if _status in ["available", "completed"] else 0.58
	focus_mode = Control.FOCUS_NONE
	tooltip_text = "%s · %s" % [String(node.get("title", _node_id)), GameText.text("roguelite.node.status.%s" % _status, _status)]
	queue_redraw()

func _draw() -> void:
	if _selected or is_hovered():
		draw_arc(Vector2(38, 38), 34, -0.2, TAU - 0.35, 40, Color(0.55, 0.22, 0.12), 2, true)
	if _status == "completed":
		draw_line(Vector2(28, 75), Vector2(35, 81), Color(0.30, 0.36, 0.22), 2, true)
		draw_line(Vector2(35, 81), Vector2(49, 70), Color(0.30, 0.36, 0.22), 2, true)
	elif _status == "available":
		draw_circle(Vector2(38, 78), 3, Color(0.55, 0.22, 0.12))
