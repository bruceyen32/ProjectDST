extends Control

@onready var RogueliteRun: Node = get_node("/root/RogueliteRun")

const NodeCardScene = preload("res://scenes/roguelite/RogueliteNodeCard.tscn")
const PartyStatusOverlayScene = preload("res://scenes/roguelite/RoguelitePartyStatusOverlay.tscn")

@onready var _title_label: Label = %TitleLabel
@onready var _status_label: Label = %StatusLabel
@onready var _map_scroll: ScrollContainer = %MapScroll
@onready var _map_canvas: Control = %MapCanvas
@onready var _edge_layer: Control = %EdgeLayer
@onready var _node_layer: Control = %NodeLayer
@onready var _detail_title_label: Label = %DetailTitleLabel
@onready var _detail_desc_label: Label = %DetailDescLabel
@onready var _enter_button: Button = %EnterButton
@onready var _back_button: Button = %BackButton
@onready var _party_status_button: Button = %PartyStatusButton

var _node_positions: Dictionary = {}
var _node_rows_by_id: Dictionary = {}
var _active_party_status_overlay: RoguelitePartyStatusOverlay = null

const NODE_STEP_Y := 120.0
const NODE_MARGIN_X := 84.0
const NODE_MARGIN_Y := 100.0
const NODE_CARD_SIZE := Vector2(76.0, 92.0)
const NODE_CENTER_OFFSET := Vector2(38.0, 38.0)
const EDGE_POINT_COUNT := 14

func _ready() -> void:
	_title_label.text = GameText.text("roguelite.tower.title", "Tower Route")
	_enter_button.text = GameText.text("roguelite.tower.enter", "Enter Node")
	_back_button.text = GameText.text("roguelite.tower.back_town", "Return to Town")
	_party_status_button.text = GameText.text("roguelite.tower.party_status", "Party Status")
	_enter_button.pressed.connect(_on_enter_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_party_status_button.pressed.connect(_on_party_status_pressed)
	# 每次打開地圖都先清除選擇，改成點擊節點後才顯示詳情。
	RogueliteRun.select_tower_node("")
	resized.connect(_on_scene_resized)
	call_deferred("_refresh")

func _on_scene_resized() -> void:
	call_deferred("_refresh")

func _refresh() -> void:
	_status_label.text = "%s: %d  |  %s" % [
		GameText.text("roguelite.town.supplies", "Supplies"),
		RogueliteRun.get_supplies(),
		GameText.text("roguelite.tower.status_hint", "Choose one branch and commit to it."),
	]
	_back_button.disabled = true
	_back_button.tooltip_text = GameText.text("roguelite.tower.back_town_locked", "Cannot return to town after tower push starts.")
	for child in _edge_layer.get_children():
		child.queue_free()
	for child in _node_layer.get_children():
		child.queue_free()
	_node_positions.clear()
	_node_rows_by_id.clear()
	var nodes: Array[Dictionary] = RogueliteRun.get_tower_nodes()
	var min_x := 9999
	var max_x := 0
	var max_y := 0
	for node in nodes:
		var node_x := int(node.get("x", 0))
		min_x = mini(min_x, node_x)
		max_x = maxi(max_x, node_x)
		max_y = maxi(max_y, int(node.get("y", 0)))
	if min_x == 9999:
		min_x = 0
	var viewport_width := maxf(520.0, _map_scroll.size.x)
	var span_x := maxi(1, max_x - min_x)
	var content_left := NODE_MARGIN_X
	var content_right := maxf(content_left + 120.0, viewport_width - NODE_MARGIN_X - NODE_CARD_SIZE.x)
	var step_x := (content_right - content_left) / float(span_x)
	_map_canvas.custom_minimum_size = Vector2(
		viewport_width,
		maxf(1250.0, NODE_MARGIN_Y * 2.0 + NODE_CARD_SIZE.y + float(max_y + 1) * NODE_STEP_Y)
	)
	for node in nodes:
		var card: Button = NodeCardScene.instantiate() as Button
		var map_x := content_left + float(int(node.get("x", 0)) - min_x) * step_x
		var map_y := NODE_MARGIN_Y + float(max_y - int(node.get("y", 0))) * NODE_STEP_Y
		card.position = Vector2(map_x, map_y)
		card.node_selected.connect(_on_node_selected)
		_node_layer.add_child(card)
		card.bind(node)
		var node_id := String(node.get("id", ""))
		_node_positions[node_id] = card.position + NODE_CENTER_OFFSET
		_node_rows_by_id[node_id] = node
	_build_route_lines()
	_update_detail_panel({})
	call_deferred("_focus_map_on_progress")

func _on_node_selected(node_id: String) -> void:
	RogueliteRun.select_tower_node(node_id)
	_update_detail_panel(RogueliteRun.get_selected_tower_node())

func _update_detail_panel(node: Dictionary) -> void:
	if node.is_empty():
		_detail_title_label.text = GameText.text("roguelite.tower.no_selection", "No node selected")
		_detail_desc_label.text = GameText.text("roguelite.tower.no_selection_desc", "Pick an available node from the route map.")
		_enter_button.disabled = true
		return
	_detail_title_label.text = String(node.get("title", ""))
	_detail_desc_label.text = String(node.get("description", ""))
	var node_id := String(node.get("id", ""))
	var row: Dictionary = _node_rows_by_id.get(node_id, {}) as Dictionary
	var status := String(row.get("status", "locked"))
	_enter_button.disabled = status != "available"

func _build_route_lines() -> void:
	for edge in RogueliteRun.get_tower_edges():
		var from_id := String(edge.get("from", ""))
		var to_id := String(edge.get("to", ""))
		if not _node_positions.has(from_id) or not _node_positions.has(to_id):
			continue
		var line := Line2D.new()
		line.width = 4.0
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		line.default_color = _edge_color(from_id, to_id)
		var from_pos: Vector2 = _node_positions[from_id]
		var to_pos: Vector2 = _node_positions[to_id]
		for p in _curve_points(from_pos, to_pos):
			line.add_point(p)
		_edge_layer.add_child(line)

func _curve_points(from_pos: Vector2, to_pos: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	var dir := signf(to_pos.x - from_pos.x)
	var bend := absf(to_pos.x - from_pos.x) * 0.15
	var c1 := from_pos + Vector2(dir * bend, (to_pos.y - from_pos.y) * 0.33)
	var c2 := to_pos - Vector2(dir * bend, (to_pos.y - from_pos.y) * 0.33)
	for i in range(EDGE_POINT_COUNT):
		var t := float(i) / float(EDGE_POINT_COUNT - 1)
		var omt := 1.0 - t
		var point := omt * omt * omt * from_pos + 3.0 * omt * omt * t * c1 + 3.0 * omt * t * t * c2 + t * t * t * to_pos
		points.append(point)
	return points

func _edge_color(from_id: String, to_id: String) -> Color:
	var from_status := String((_node_rows_by_id.get(from_id, {}) as Dictionary).get("status", "locked"))
	var to_status := String((_node_rows_by_id.get(to_id, {}) as Dictionary).get("status", "locked"))
	if from_status == "completed" and to_status == "completed":
		return Color(0.54, 0.84, 0.62, 0.95)
	if to_status == "available":
		return Color(0.96, 0.83, 0.36, 0.98)
	if from_status == "completed":
		return Color(0.68, 0.78, 0.9, 0.9)
	return Color(0.42, 0.46, 0.52, 0.82)

func _focus_map_on_progress() -> void:
	if _map_scroll == null:
		return
	var focus := _pick_progress_focus_point()
	if focus == Vector2.ZERO:
		return
	var viewport := _map_scroll.size
	var content := _map_canvas.custom_minimum_size
	var target_v := int(clampf(focus.y - viewport.y * 0.5, 0.0, maxf(0.0, content.y - viewport.y)))
	_map_scroll.scroll_horizontal = 0
	_map_scroll.scroll_vertical = target_v

func _pick_progress_focus_point() -> Vector2:
	var selected_id := String(RogueliteRun.get_selected_tower_node().get("id", ""))
	if selected_id != "" and _node_positions.has(selected_id):
		return _node_positions[selected_id]

	var available: Array[Vector2] = []
	var completed: Array[Vector2] = []
	for node_id in _node_rows_by_id.keys():
		var row: Dictionary = _node_rows_by_id[node_id] as Dictionary
		var status := String(row.get("status", "locked"))
		if not _node_positions.has(node_id):
			continue
		if status == "available":
			available.append(_node_positions[node_id])
		elif status == "completed":
			completed.append(_node_positions[node_id])
	if not available.is_empty():
		return _average_point(available)
	if not completed.is_empty():
		return _average_point(completed)
	return Vector2.ZERO

func _average_point(points: Array[Vector2]) -> Vector2:
	if points.is_empty():
		return Vector2.ZERO
	var sum := Vector2.ZERO
	for p in points:
		sum += p
	return sum / float(points.size())

func _on_enter_pressed() -> void:
	var result: Dictionary = RogueliteRun.enter_selected_node()
	if not bool(result.get("ok", false)):
		_status_label.text = String(result.get("message", ""))
		return
	var scene_path := String(result.get("scene", "")).strip_edges()
	if scene_path == "":
		_refresh()
		return
	var error := get_tree().change_scene_to_file(scene_path)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [scene_path, error])

func _on_back_pressed() -> void:
	_status_label.text = GameText.text("roguelite.tower.back_town_locked", "Cannot return to town after tower push starts.")

func _on_party_status_pressed() -> void:
	if _active_party_status_overlay != null and is_instance_valid(_active_party_status_overlay):
		return
	_active_party_status_overlay = PartyStatusOverlayScene.instantiate()
	add_child(_active_party_status_overlay)
	_active_party_status_overlay.open_with_run(RogueliteRun)
	_active_party_status_overlay.closed.connect(func() -> void:
		_active_party_status_overlay = null
		_refresh()
	)
