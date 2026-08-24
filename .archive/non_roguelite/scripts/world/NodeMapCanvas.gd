extends Control
class_name NodeMapCanvas

signal node_pressed(node_id: String)

const PADDING := 24.0
const NODE_SIZE := Vector2(120, 34)

var _map_data: Dictionary = {}
var _current_node_id := ""
var _reachable_nodes: Dictionary = {}
var _node_buttons: Dictionary = {}

func _ready() -> void:
	resized.connect(_on_resized)

func set_map_data(map_data: Dictionary) -> void:
	_map_data = map_data
	_rebuild_buttons()
	_layout_buttons()
	_update_node_styles()
	queue_redraw()

func set_state(current_node_id: String, reachable_node_ids: PackedStringArray) -> void:
	_current_node_id = current_node_id
	_reachable_nodes.clear()
	for node_id in reachable_node_ids:
		_reachable_nodes[String(node_id)] = true
	_update_node_styles()
	queue_redraw()

func _rebuild_buttons() -> void:
	for child in get_children():
		child.queue_free()
	_node_buttons.clear()

	if _map_data.is_empty():
		return

	var node_order: Array[String] = _map_data.get("node_order", [])
	var nodes_by_id: Dictionary = _map_data.get("nodes_by_id", {})
	for node_id in node_order:
		if not nodes_by_id.has(node_id):
			continue
		var node: Dictionary = nodes_by_id[node_id]
		var button := Button.new()
		button.custom_minimum_size = NODE_SIZE
		button.size = NODE_SIZE
		button.text = String(node.get("name", node_id))
		button.clip_text = true
		button.tooltip_text = "%s (%s)" % [String(node.get("name", node_id)), String(node.get("type", "wild"))]
		button.pressed.connect(_on_node_button_pressed.bind(String(node_id)))
		add_child(button)
		_node_buttons[node_id] = button

func _layout_buttons() -> void:
	if _map_data.is_empty() or _node_buttons.is_empty():
		return

	var nodes_by_id: Dictionary = _map_data.get("nodes_by_id", {})
	var node_order: Array[String] = _map_data.get("node_order", [])

	var min_x := 0
	var max_x := 0
	var min_y := 0
	var max_y := 0
	var first := true
	for node_id in node_order:
		if not nodes_by_id.has(node_id):
			continue
		var node: Dictionary = nodes_by_id[node_id]
		var x := int(node.get("x", 0))
		var y := int(node.get("y", 0))
		if first:
			min_x = x
			max_x = x
			min_y = y
			max_y = y
			first = false
		else:
			min_x = mini(min_x, x)
			max_x = maxi(max_x, x)
			min_y = mini(min_y, y)
			max_y = maxi(max_y, y)

	if first:
		return

	var span_x := float(maxi(1, max_x - min_x))
	var span_y := float(maxi(1, max_y - min_y))
	var usable_w := maxf(1.0, size.x - PADDING * 2.0 - NODE_SIZE.x)
	var usable_h := maxf(1.0, size.y - PADDING * 2.0 - NODE_SIZE.y)

	for node_id in node_order:
		if not nodes_by_id.has(node_id):
			continue
		if not _node_buttons.has(node_id):
			continue
		var node: Dictionary = nodes_by_id[node_id]
		var normalized_x := float(int(node.get("x", 0)) - min_x) / span_x
		var normalized_y := float(int(node.get("y", 0)) - min_y) / span_y
		var px := PADDING + normalized_x * usable_w
		var py := PADDING + normalized_y * usable_h
		var button: Button = _node_buttons[node_id]
		button.position = Vector2(px, py)
		button.size = NODE_SIZE

func _update_node_styles() -> void:
	for node_id in _node_buttons.keys():
		var button: Button = _node_buttons[node_id]
		if node_id == _current_node_id:
			button.modulate = Color(1.0, 0.94, 0.68, 1.0)
			button.disabled = false
		elif _reachable_nodes.has(node_id):
			button.modulate = Color(0.72, 0.9, 0.74, 1.0)
			button.disabled = false
		else:
			button.modulate = Color(0.84, 0.87, 0.93, 1.0)
			button.disabled = false

func _draw() -> void:
	if _map_data.is_empty() or _node_buttons.is_empty():
		return

	var nodes_by_id: Dictionary = _map_data.get("nodes_by_id", {})
	var drawn_edges: Dictionary = {}

	for from_id in nodes_by_id.keys():
		if not _node_buttons.has(from_id):
			continue
		var from_node: Dictionary = nodes_by_id[from_id]
		var neighbors: Array = from_node.get("neighbors", [])
		for edge_raw in neighbors:
			var edge: Dictionary = edge_raw
			var to_id := String(edge.get("to", ""))
			if to_id.is_empty() or not _node_buttons.has(to_id):
				continue
			var key := _edge_key(String(from_id), to_id)
			if drawn_edges.has(key):
				continue
			drawn_edges[key] = true

			var from_btn: Button = _node_buttons[from_id]
			var to_btn: Button = _node_buttons[to_id]
			var color := Color(0.52, 0.58, 0.66, 0.8)
			if (from_id == _current_node_id and _reachable_nodes.has(to_id)) or (to_id == _current_node_id and _reachable_nodes.has(from_id)):
				color = Color(0.42, 0.78, 0.46, 0.95)
			_draw_edge(from_btn, to_btn, String(from_id), to_id, key, color)

func _edge_key(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a <= b else "%s|%s" % [b, a]

func _draw_edge(from_btn: Button, to_btn: Button, from_id: String, to_id: String, edge_key: String, color: Color) -> void:
	var from_center := from_btn.position + from_btn.size * 0.5
	var to_center := to_btn.position + to_btn.size * 0.5
	var vec := to_center - from_center
	if vec.length() < 0.001:
		return

	var dir := vec.normalized()
	var from_radius := minf(from_btn.size.x, from_btn.size.y) * 0.42
	var to_radius := minf(to_btn.size.x, to_btn.size.y) * 0.42
	var start := from_center + dir * from_radius
	var finish := to_center - dir * to_radius

	var bend := _compute_bend_offset(start, finish, from_id, to_id, edge_key)
	if is_zero_approx(bend):
		draw_line(start, finish, color, 3.0, true)
		return

	var mid := (start + finish) * 0.5
	var normal := Vector2(-dir.y, dir.x)
	var via := mid + normal * bend
	draw_line(start, via, color, 3.0, true)
	draw_line(via, finish, color, 3.0, true)

func _compute_bend_offset(start: Vector2, finish: Vector2, from_id: String, to_id: String, edge_key: String) -> float:
	if not _segment_hits_other_node(start, finish, from_id, to_id):
		return 0.0
	var bend_sign := 1.0 if int(hash(edge_key)) % 2 == 0 else -1.0
	return 28.0 * bend_sign

func _segment_hits_other_node(start: Vector2, finish: Vector2, from_id: String, to_id: String) -> bool:
	for node_id in _node_buttons.keys():
		var id := String(node_id)
		if id == from_id or id == to_id:
			continue
		var node_btn: Button = _node_buttons[id]
		var center := node_btn.position + node_btn.size * 0.5
		var closest := Geometry2D.get_closest_point_to_segment(center, start, finish)
		if center.distance_to(closest) <= 26.0:
			return true
	return false

func _on_node_button_pressed(node_id: String) -> void:
	node_pressed.emit(node_id)

func _on_resized() -> void:
	_layout_buttons()
	queue_redraw()
