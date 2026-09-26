## GridInputHandler.gd — 等距網格滑鼠輸入處理器
## 負責把螢幕點擊座標轉換為格子座標，並發出 EventBus 訊號

class_name GridInputHandler
extends Node2D

@onready var EventBus: Node = get_node("/root/EventBus")

@export var grid: Node2D = null

var _last_hovered_cell: Vector2i = Vector2i(-1, -1)
var _named_unit: Node = null

func _process(_delta: float) -> void:
	if _is_projection_rotation_in_progress():
		return
	_update_named_unit_at_world_position(get_global_mouse_position())

func _update_named_unit_at_world_position(world_position: Vector2) -> void:
	var hovered: Node = _find_unit_at_display_position(world_position)
	if grid != null:
		var cell: Vector2i = grid.world_to_cell(grid.to_local(world_position))
		if hovered == null and grid.is_valid_cell(cell):
			hovered = grid.get_unit_on_cell(cell)
	if hovered == _named_unit:
		return
	if is_instance_valid(_named_unit):
		var previous_label := _named_unit.get_node_or_null("UnitNameLabel") as Label
		if previous_label != null:
			previous_label.hide()
	_named_unit = hovered
	if is_instance_valid(_named_unit):
		var current_label := _named_unit.get_node_or_null("UnitNameLabel") as Label
		if current_label != null:
			current_label.show()

func _find_unit_at_display_position(world_position: Vector2) -> Node:
	if grid == null:
		return null
	var closest_unit: Node = null
	var closest_distance := INF
	var hover_radius := maxf(28.0, float(grid.get("hex_size")) * 0.72)
	for cell in grid.get_all_cells():
		var candidate = grid.get_unit_on_cell(cell)
		if not is_instance_valid(candidate):
			continue
		var distance: float = candidate.global_position.distance_to(world_position)
		if distance <= hover_radius and distance < closest_distance:
			closest_unit = candidate
			closest_distance = distance
	return closest_unit

# ─────────────────────────────────────────────────────────────
func _unhandled_input(event: InputEvent) -> void:
	if grid == null:
		return
	if _is_projection_rotation_in_progress():
		return

	if event is InputEventMouseMotion:
		var local_pos = grid.to_local(get_global_mouse_position())
		var cell = grid.world_to_cell(local_pos)
		EventBus.mouse_world_hovered.emit(local_pos, cell)
		if cell != _last_hovered_cell:
			_last_hovered_cell = cell
			if grid.is_valid_cell(cell):
				EventBus.cell_hovered.emit(cell)

	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var local_pos = grid.to_local(get_global_mouse_position())
			var cell = grid.world_to_cell(local_pos)
			if grid.is_valid_cell(cell):
				EventBus.cell_clicked.emit(cell)
				EventBus.camp_world_clicked.emit(local_pos, cell)
				get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			EventBus.action_cancelled.emit()
			get_viewport().set_input_as_handled()

	elif event is InputEventKey:
		if event.pressed and event.keycode == KEY_ESCAPE:
			EventBus.action_cancelled.emit()
			get_viewport().set_input_as_handled()

func _is_projection_rotation_in_progress() -> bool:
	return grid != null and "projection_rotation_in_progress" in grid and grid.projection_rotation_in_progress
