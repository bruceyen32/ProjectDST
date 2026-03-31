## WorldMapConnectionLayer.gd
## 負責繪製世界地圖節點之間的連線。
## 使用 @tool，可在編輯器中即時反映連線變化（拖曳節點時同步更新）。
## 作為 MapRoot (Node2D) 的子節點，讀取同層的 WorldMapNodePin 兄弟節點。

@tool
class_name WorldMapConnectionLayer
extends Node2D

## 上一幀的圖釘位置快取，用來偵測變動並觸發重繪
var _prev_positions: Dictionary = {}  # instance_id(int) -> Vector2

func _process(_delta: float) -> void:
	# 只在編輯器模式下持續監測位置變化
	if not Engine.is_editor_hint():
		return
	var parent := get_parent()
	if parent == null:
		return
	var dirty := false
	for child in parent.get_children():
		if not child.has_method("get_node_id"):
			continue
		var pin := child
		var iid  := pin.get_instance_id()
		var prev: Vector2 = _prev_positions.get(iid, Vector2.INF)
		if prev != pin.position:
			_prev_positions[iid] = pin.position
			dirty = true
	if dirty:
		queue_redraw()

func _draw() -> void:
	var parent := get_parent()
	if parent == null:
		return

	# 建立 node_id → position 的查找表
	var pos_map: Dictionary = {}   # String -> Vector2
	for child in parent.get_children():
		if not child.has_method("get_node_id"):
			continue
		var pin := child
		if pin.node_data != null and not (pin.node_data.node_id as String).is_empty():
			pos_map[pin.node_data.node_id as String] = pin.position as Vector2

	# 繪製連線（去重：A→B 和 B→A 只畫一次）
	var drawn: Dictionary = {}   # pair_key(String) -> true
	for child in parent.get_children():
		if not child.has_method("get_node_id"):
			continue
		var pin := child
		if pin.node_data == null:
			continue
		var from_id : String = pin.node_data.node_id as String
		if not pos_map.has(from_id):
			continue
		var from_pos : Vector2 = pos_map[from_id]

		for to_id: String in pin.node_data.connected_node_ids:
			# 排序後合成 key，確保 A-B 與 B-A 視為同一條線
			var a : String = from_id
			var b : String = to_id
			if a > b:
				var tmp : String = a; a = b; b = tmp
			var key : String = a + "<>" + b
			if drawn.has(key):
				continue
			drawn[key] = true

			if not pos_map.has(to_id):
				continue
			var to_pos: Vector2 = pos_map[to_id]

			# 陰影線
			draw_line(from_pos + Vector2(1.0, 1.5), to_pos + Vector2(1.0, 1.5),
					Color(0.0, 0.0, 0.0, 0.20), 3.5, true)
			# 主連線（羊皮紙色調）
			draw_line(from_pos, to_pos,
					Color(0.76, 0.72, 0.56, 0.82), 2.5, true)

## 供遊戲執行時呼叫，強制重繪一次（當遊戲狀態改變時）
func refresh() -> void:
	queue_redraw()
