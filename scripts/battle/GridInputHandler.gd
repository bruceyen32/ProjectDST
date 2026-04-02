## GridInputHandler.gd — 等距網格滑鼠輸入處理器
## 負責把螢幕點擊座標轉換為格子座標，並發出 EventBus 訊號

class_name GridInputHandler
extends Node2D

@onready var EventBus: Node = get_node("/root/EventBus")

@export var grid: Node2D = null

var _last_hovered_cell: Vector2i = Vector2i(-1, -1)

# ─────────────────────────────────────────────────────────────
func _unhandled_input(event: InputEvent) -> void:
	if grid == null:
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
