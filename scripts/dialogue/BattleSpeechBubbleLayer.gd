class_name BattleSpeechBubbleLayer
extends CanvasLayer

const MAX_VISIBLE := 2
const MAX_QUEUE := 3
var _battle_manager: Node
var _visible: Array[Dictionary] = []
var _queue: Array[Dictionary] = []

func setup(battle_manager: Node) -> void:
	_battle_manager = battle_manager
	layer = 35

func enqueue(entry: Dictionary) -> void:
	if _queue.size() >= MAX_QUEUE:
		if int(entry.get("priority", 0)) <= int((_queue[0] as Dictionary).get("priority", 0)): return
		_queue.pop_front()
	_queue.append(entry)
	_try_show()

func clear_all() -> void:
	for entry in _visible:
		var control: Control = entry.get("control")
		if is_instance_valid(control): control.queue_free()
	_visible.clear(); _queue.clear()

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for index in range(_visible.size() - 1, -1, -1):
		var entry: Dictionary = _visible[index]
		var control: Control = entry.get("control")
		var unit = _find_unit(String(entry.get("speaker", "")))
		if not is_instance_valid(control) or unit == null or not unit.is_alive or now >= float(entry.get("expires", 0.0)):
			if is_instance_valid(control): control.queue_free()
			_visible.remove_at(index)
			continue
		var canvas_pos: Vector2 = get_viewport().get_canvas_transform() * unit.global_position
		control.position = canvas_pos + Vector2(-120, -72 - index * 58)
	_try_show()

func _try_show() -> void:
	while _visible.size() < MAX_VISIBLE and not _queue.is_empty():
		var entry: Dictionary = _queue.pop_front()
		var unit = _find_unit(String(entry.get("speaker", "")))
		if unit == null or not unit.is_alive: continue
		var bubble := PanelContainer.new()
		bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bubble.size = Vector2(240, 54)
		var label := Label.new(); label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; label.text = String(entry.get("text", "")); label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bubble.add_child(label); add_child(bubble)
		entry["control"] = bubble; entry["expires"] = Time.get_ticks_msec() / 1000.0 + clampf(float(entry.get("duration", 3.5)), 2.5, 5.0)
		_visible.append(entry)

func _find_unit(unit_id: String):
	if _battle_manager == null or not is_instance_valid(_battle_manager): return null
	for unit in _battle_manager.units_layer.get_children():
		if unit.has_meta("unit_id") and String(unit.get_meta("unit_id", "")) == unit_id: return unit
	return null
