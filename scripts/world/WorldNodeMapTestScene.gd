extends Control

@onready var EventBus: Node = get_node("/root/EventBus")

const MAIN_MENU_SCENE := "res://scenes/ui/MainMenuScene.tscn"
const TEST_LEVEL_MENU_SCENE := "res://scenes/ui/TestLevelSelectScene.tscn"
const CAMP_SCENE := "res://scenes/world/CampScene.tscn"
const TEST_MAP_PATH := "res://resources/world/node_maps/prototype_frontier_map.json"
const EVENT_DB_PATH := "res://resources/world/events/prototype_world_events.json"
const DIALOGUE_DB_PATH := "res://resources/world/dialogues/prototype_world_dialogues.json"
const SAVE_PATH := "user://world_node_map_test.cfg"
const DEBUG_EVENT_FLOW := true

var _map_data: Dictionary = {}
var _event_db: Dictionary = {}
var _dialogue_db: Dictionary = {}
var _current_node_id := ""
var _supplies: int = 8
var _elapsed_time: int = 0
var _tags: Dictionary = {}
var _event_trigger_counts: Dictionary = {}
var _pending_combat_scene := ""
var _pending_combat_payload: Dictionary = {}
var _dialogue_active: bool = false
var _history: Array[String] = []

var _status_label: Label
var _current_node_label: Label
var _description_label: Label
var _map_canvas: NodeMapCanvas
var _neighbor_list: VBoxContainer
var _log_view: RichTextLabel
var _combat_hint_label: Label
var _launch_combat_button: Button

func _ready() -> void:
	randomize()
	_build_ui()
	_load_map_and_start()

func _build_ui() -> void:
	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_left", 20)
	root.add_theme_constant_override("margin_top", 20)
	root.add_theme_constant_override("margin_right", 20)
	root.add_theme_constant_override("margin_bottom", 20)
	add_child(root)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(panel)

	var content := VBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)

	var title := Label.new()
	title.text = "世界節點地圖測試"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	content.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "在節點間移動、觸發事件，並驗證敘事分支導向戰鬥。"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.modulate = Color(0.8, 0.84, 0.9, 1.0)
	content.add_child(subtitle)

	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 8)
	content.add_child(nav_row)

	var back_test_btn := Button.new()
	back_test_btn.text = "返回測試關卡"
	back_test_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_test_btn.pressed.connect(func() -> void:
		_change_scene(TEST_LEVEL_MENU_SCENE)
	)
	nav_row.add_child(back_test_btn)

	var back_main_btn := Button.new()
	back_main_btn.text = "返回主選單"
	back_main_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_main_btn.pressed.connect(func() -> void:
		_change_scene(MAIN_MENU_SCENE)
	)
	nav_row.add_child(back_main_btn)

	var camp_btn := Button.new()
	camp_btn.text = "回到營地"
	camp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	camp_btn.pressed.connect(func() -> void:
		_change_scene(CAMP_SCENE)
	)
	nav_row.add_child(camp_btn)

	var reset_btn := Button.new()
	reset_btn.text = "重置本輪測試"
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.pressed.connect(_reset_test_run)
	nav_row.add_child(reset_btn)

	content.add_child(HSeparator.new())

	_status_label = Label.new()
	_status_label.text = "狀態"
	content.add_child(_status_label)

	_current_node_label = Label.new()
	_current_node_label.add_theme_font_size_override("font_size", 18)
	content.add_child(_current_node_label)

	_description_label = Label.new()
	_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description_label.modulate = Color(0.84, 0.88, 0.94, 1.0)
	content.add_child(_description_label)

	_combat_hint_label = Label.new()
	_combat_hint_label.text = "尚未排程戰鬥。"
	_combat_hint_label.modulate = Color(0.73, 0.79, 0.87, 1.0)
	content.add_child(_combat_hint_label)

	_launch_combat_button = Button.new()
	_launch_combat_button.text = "立即進入已排程戰鬥"
	_launch_combat_button.disabled = false
	_launch_combat_button.custom_minimum_size = Vector2(0, 40)
	_launch_combat_button.pressed.connect(_launch_pending_combat)
	content.add_child(_launch_combat_button)

	content.add_child(HSeparator.new())

	var map_title := Label.new()
	map_title.text = "節點地圖"
	map_title.add_theme_font_size_override("font_size", 16)
	content.add_child(map_title)

	_map_canvas = NodeMapCanvas.new()
	_map_canvas.custom_minimum_size = Vector2(0, 240)
	_map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_canvas.node_pressed.connect(_on_map_node_pressed)
	content.add_child(_map_canvas)

	content.add_child(HSeparator.new())

	var neighbor_title := Label.new()
	neighbor_title.text = "可移動節點"
	neighbor_title.add_theme_font_size_override("font_size", 16)
	content.add_child(neighbor_title)

	_neighbor_list = VBoxContainer.new()
	_neighbor_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_neighbor_list.add_theme_constant_override("separation", 6)
	content.add_child(_neighbor_list)

	content.add_child(HSeparator.new())

	var log_title := Label.new()
	log_title.text = "事件紀錄"
	log_title.add_theme_font_size_override("font_size", 16)
	content.add_child(log_title)

	_log_view = RichTextLabel.new()
	_log_view.fit_content = false
	_log_view.scroll_following = true
	_log_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_view.custom_minimum_size = Vector2(0, 200)
	content.add_child(_log_view)

func _load_map_and_start() -> void:
	var loaded := NodeMapLoader.load_map(TEST_MAP_PATH)
	if not bool(loaded.get("ok", false)):
		var errors: PackedStringArray = loaded.get("errors", PackedStringArray())
		push_error("WorldNodeMapTestScene failed to load map: %s" % "; ".join(errors))
		_status_label.text = "Map load failed"
		return

	_map_data = loaded.get("map", {})
	_map_canvas.set_map_data(_map_data)
	var warnings: PackedStringArray = loaded.get("warnings", PackedStringArray())
	for warning in warnings:
		_log("[warn] %s" % warning)
	_load_event_db()
	_load_dialogue_db()
	var entry_options := _consume_world_map_entry_options()

	if not _try_load_saved_state():
		_start_new_run()
	else:
		_log("已載入測試存檔。")
	_apply_world_map_entry_options(entry_options)
	_refresh_ui()

func _start_new_run() -> void:
	_current_node_id = String(_map_data.get("start_node", ""))
	_supplies = 8
	_elapsed_time = 0
	_tags.clear()
	_event_trigger_counts.clear()
	_pending_combat_scene = ""
	_pending_combat_payload.clear()
	_history.clear()
	_log("開始新測試：%s" % String(_map_data.get("display_name", "未知地圖")))
	_apply_node_events(_get_current_node())
	_save_state()

func _reset_test_run() -> void:
	_start_new_run()
	_refresh_ui()

func _refresh_ui() -> void:
	var current := _get_current_node()
	if current.is_empty():
		_status_label.text = "No current node"
		return

	_status_label.text = "地圖：%s | 糧食：%d | 時間：%d | 標籤：%s" % [
		String(_map_data.get("display_name", "未知地圖")),
		_supplies,
		_elapsed_time,
		_get_tag_summary(),
	]
	_current_node_label.text = "目前節點：%s（%s）" % [String(current.get("name", "未知")), String(current.get("type", "wild"))]
	_description_label.text = String(current.get("description", ""))
	_map_canvas.set_state(_current_node_id, _get_reachable_node_ids(current))

	if _pending_combat_scene.is_empty():
		_combat_hint_label.text = "尚未排程戰鬥。請先移動到會觸發戰鬥分支的節點（例如：鐵門外圍）。"
	else:
		_combat_hint_label.text = "已排程戰鬥：%s" % _pending_combat_scene

	for child in _neighbor_list.get_children():
		child.queue_free()

	var neighbors: Array = current.get("neighbors", [])
	if neighbors.is_empty():
		var dead_end := Label.new()
		dead_end.text = "沒有可連接節點。"
		_neighbor_list.add_child(dead_end)
		return

	for edge_raw in neighbors:
		var edge: Dictionary = edge_raw
		var target_id := String(edge.get("to", ""))
		var target := _get_node_by_id(target_id)
		if target.is_empty():
			continue

		var cost: Dictionary = edge.get("cost", {})
		var supplies_cost := int(cost.get("supplies", 0))
		var time_cost := int(cost.get("time", 0))
		var button := Button.new()
		button.text = "前往 %s（糧食 -%d，時間 +%d）" % [String(target.get("name", target_id)), supplies_cost, time_cost]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.disabled = _supplies < supplies_cost
		button.pressed.connect(func() -> void:
			_try_move_to_node(target_id)
		)
		_neighbor_list.add_child(button)

func _get_reachable_node_ids(current: Dictionary) -> PackedStringArray:
	var reachable := PackedStringArray()
	var neighbors: Array = current.get("neighbors", [])
	for edge_raw in neighbors:
		var edge: Dictionary = edge_raw
		var target_id := String(edge.get("to", ""))
		if target_id.is_empty():
			continue
		reachable.append(target_id)
	return reachable

func _try_move_to_node(target_id: String) -> void:
	if target_id == _current_node_id:
		_log("已在節點：%s" % target_id)
		return
	var edge := _find_edge_to(_get_current_node(), target_id)
	if edge.is_empty():
		_log("節點 %s 並非目前位置的鄰接節點。" % target_id)
		return
	_move_to_edge(edge)

func _find_edge_to(from_node: Dictionary, target_id: String) -> Dictionary:
	var neighbors: Array = from_node.get("neighbors", [])
	for edge_raw in neighbors:
		var edge: Dictionary = edge_raw
		if String(edge.get("to", "")) == target_id:
			return edge
	return {}

func _move_to_edge(edge: Dictionary) -> void:
	var target_id := String(edge.get("to", ""))
	if target_id.is_empty():
		return

	var cost: Dictionary = edge.get("cost", {})
	var supplies_cost := int(cost.get("supplies", 0))
	var time_cost := int(cost.get("time", 0))
	if _supplies < supplies_cost:
		_log("糧食不足，無法前往 %s。" % target_id)
		return

	_supplies -= supplies_cost
	_elapsed_time += time_cost
	_process_events(edge.get("path_events", []), "path")
	_current_node_id = target_id
	_log("已移動到節點：%s" % target_id)
	_apply_node_events(_get_current_node())
	_save_state()
	_refresh_ui()
	if not _pending_combat_scene.is_empty() and not _dialogue_active:
		_log("偵測到戰鬥分支，準備進入戰鬥。")
		call_deferred("_launch_pending_combat")

func _on_map_node_pressed(node_id: String) -> void:
	_try_move_to_node(node_id)

func _apply_node_events(node: Dictionary) -> void:
	_process_events(node.get("node_events", []), "node")

func _process_events(raw_events: Variant, scope: String) -> void:
	if typeof(raw_events) != TYPE_ARRAY:
		return

	var warnings := PackedStringArray()
	var direct_events: Array[Dictionary] = []
	var pooled_events: Dictionary = {}

	for i in range(raw_events.size()):
		var event_raw: Variant = raw_events[i]
		if typeof(event_raw) != TYPE_DICTIONARY:
			continue
		var event_ref: Dictionary = event_raw
		var context := "%s:%s:%d" % [scope, _current_node_id, i]
		var event := WorldEventEngine.resolve_event(event_ref, _event_db, warnings, context)
		if event.is_empty():
			continue
		if DEBUG_EVENT_FLOW:
			_log("[debug] 事件解析：id=%s event_id=%s pool=%s dialogue=%s combat=%s" % [
				String(event.get("id", "")),
				String(event.get("event_id", "")),
				String(event.get("pool", "")),
				String(event.get("dialogue_id", "")),
				String(event.get("combat_scene", "")),
			])

		var pool := String(event.get("pool", "")).strip_edges()
		if pool.is_empty():
			direct_events.append(event)
			continue

		if not pooled_events.has(pool):
			pooled_events[pool] = []
		pooled_events[pool].append(event)

	for warning in warnings:
		_log("[warn] %s" % warning)

	for event in direct_events:
		if _is_event_allowed(event):
			_apply_event(event, scope)
		elif DEBUG_EVENT_FLOW:
			_log("[debug] direct 事件被條件擋下：%s" % String(event.get("id", "")))

	for pool in pooled_events.keys():
		var available: Array[Dictionary] = []
		for event in pooled_events[pool]:
			if _is_event_allowed(event):
				available.append(event)
		if available.is_empty():
			if DEBUG_EVENT_FLOW:
				_log("[debug] pool '%s' 無可用事件" % String(pool))
			continue
		var picked := WorldEventEngine.choose_weighted(available)
		if not picked.is_empty():
			if DEBUG_EVENT_FLOW:
				_log("[debug] pool '%s' 選中事件：%s" % [String(pool), String(picked.get("id", ""))])
			_apply_event(picked, "%s/%s" % [scope, pool])

func _is_event_allowed(event: Dictionary) -> bool:
	var state := {
		"supplies": _supplies,
		"elapsed_time": _elapsed_time,
		"tags": _tags,
	}
	if not WorldEventEngine.check_conditions(event, state):
		return false
	return WorldEventEngine.can_trigger(event, _event_trigger_counts)

func _apply_event(event: Dictionary, scope: String) -> void:
	var title := String(event.get("title", "Unknown Event"))
	var desc := String(event.get("description", ""))
	var key := WorldEventEngine.event_key(event)
	_log("[%s] %s（%s）- %s" % [scope, title, key, desc])
	_event_trigger_counts[key] = int(_event_trigger_counts.get(key, 0)) + 1

	var effects: Variant = event.get("effects", {})
	if typeof(effects) == TYPE_DICTIONARY:
		_apply_effects(effects)

	var combat_scene := String(event.get("combat_scene", ""))
	if not combat_scene.is_empty():
		_pending_combat_scene = combat_scene
		var payload: Variant = event.get("combat_payload", {})
		_pending_combat_payload = payload if typeof(payload) == TYPE_DICTIONARY else {}
		_log("已建立戰鬥分支：%s" % combat_scene)

	var dialogue_id := String(event.get("dialogue_id", "")).strip_edges()
	if not dialogue_id.is_empty():
		_open_dialogue(dialogue_id)

func _load_dialogue_db() -> void:
	_dialogue_db.clear()
	var file := FileAccess.open(DIALOGUE_DB_PATH, FileAccess.READ)
	if file == null:
		push_error("WorldNodeMapTestScene failed to open dialogue db: %s" % DIALOGUE_DB_PATH)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("WorldNodeMapTestScene dialogue db root must be object: %s" % DIALOGUE_DB_PATH)
		return
	var root: Dictionary = parsed
	var dialogues: Array = root.get("dialogues", [])
	for raw in dialogues:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var dialogue: Dictionary = raw
		var id := String(dialogue.get("id", "")).strip_edges()
		if id.is_empty():
			continue
		_dialogue_db[id] = dialogue

func _open_dialogue(dialogue_id: String) -> void:
	if _dialogue_active:
		return
	if not _dialogue_db.has(dialogue_id):
		_log("[warn] 找不到對話流程：%s" % dialogue_id)
		return
	_dialogue_active = true
	var overlay := WorldDialogueOverlay.new()
	overlay.dialogue_completed.connect(_on_dialogue_completed)
	add_child(overlay)
	overlay.start_dialogue(_dialogue_db[dialogue_id])
	_log("開始對話流程：%s" % dialogue_id)

func _on_dialogue_completed(result: Dictionary) -> void:
	_dialogue_active = false
	_apply_dialogue_result(result)
	_save_state()
	_refresh_ui()
	if not _pending_combat_scene.is_empty():
		_log("對話結束，進入戰鬥。")
		call_deferred("_launch_pending_combat")

func _apply_dialogue_result(result: Dictionary) -> void:
	if result.is_empty():
		return
	var add_tags: Variant = result.get("add_tags", [])
	if typeof(add_tags) == TYPE_ARRAY:
		for value in add_tags:
			var tag := String(value).strip_edges()
			if not tag.is_empty():
				_tags[tag] = true

	var remove_tags: Variant = result.get("remove_tags", [])
	if typeof(remove_tags) == TYPE_ARRAY:
		for value in remove_tags:
			var tag := String(value).strip_edges()
			if _tags.has(tag):
				_tags.erase(tag)

	var patch: Variant = result.get("combat_payload_patch", {})
	if typeof(patch) == TYPE_DICTIONARY:
		_pending_combat_payload = _merge_dict_deep(_pending_combat_payload, patch)
		_log("已套用對話分支的戰鬥配置。")

func _merge_dict_deep(base_dict: Dictionary, patch_dict: Dictionary) -> Dictionary:
	var out: Dictionary = base_dict.duplicate(true)
	for key in patch_dict.keys():
		var patch_val: Variant = patch_dict[key]
		if out.has(key) and typeof(out[key]) == TYPE_DICTIONARY and typeof(patch_val) == TYPE_DICTIONARY:
			out[key] = _merge_dict_deep(out[key], patch_val)
		else:
			out[key] = patch_val
	return out

func _load_event_db() -> void:
	_event_db.clear()
	var loaded := WorldEventEngine.load_event_db(EVENT_DB_PATH)
	if not bool(loaded.get("ok", false)):
		var errors: PackedStringArray = loaded.get("errors", PackedStringArray())
		push_error("WorldNodeMapTestScene failed to load event db: %s" % "; ".join(errors))
		return
	_event_db = loaded.get("events", {})
	var warnings: PackedStringArray = loaded.get("warnings", PackedStringArray())
	for warning in warnings:
		_log("[warn] %s" % warning)

func _apply_effects(effects: Dictionary) -> void:
	_supplies = maxi(0, _supplies + int(effects.get("supplies_delta", 0)))
	_elapsed_time = maxi(0, _elapsed_time + int(effects.get("time_delta", 0)))

	var add_tags: Variant = effects.get("add_tags", [])
	if typeof(add_tags) == TYPE_ARRAY:
		for value in add_tags:
			var tag := String(value).strip_edges()
			if not tag.is_empty():
				_tags[tag] = true

	var remove_tags: Variant = effects.get("remove_tags", [])
	if typeof(remove_tags) == TYPE_ARRAY:
		for value in remove_tags:
			var tag := String(value).strip_edges()
			if _tags.has(tag):
				_tags.erase(tag)

func _launch_pending_combat() -> void:
	if _pending_combat_scene.is_empty():
		_log("目前沒有可進入的戰鬥分支。")
		return
	if DEBUG_EVENT_FLOW:
		_log("[debug] 準備切換戰鬥場景：%s" % _pending_combat_scene)

	var packed := load(_pending_combat_scene) as PackedScene
	if packed == null:
		_log("[debug] 戰鬥場景載入失敗：%s" % _pending_combat_scene)
		push_error("Failed to load combat scene: %s" % _pending_combat_scene)
		return

	var next_scene := packed.instantiate()
	if next_scene != null and _pending_combat_payload.has("difficulty_index"):
		next_scene.set("difficulty_index", int(_pending_combat_payload["difficulty_index"]))
	if EventBus != null and EventBus.has_method("set_pending_combat_init_payload"):
		EventBus.set_pending_combat_init_payload(_pending_combat_payload)

	var tree := get_tree()
	var current := tree.current_scene
	tree.root.add_child(next_scene)
	tree.current_scene = next_scene
	if DEBUG_EVENT_FLOW:
		_log("[debug] 已切換到戰鬥場景。")
	_pending_combat_scene = ""
	_pending_combat_payload.clear()
	if current != null:
		current.queue_free()

func _try_load_saved_state() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return false

	var saved_map_id := String(cfg.get_value("world_test", "map_id", ""))
	if saved_map_id != String(_map_data.get("map_id", "")):
		return false

	var saved_node := String(cfg.get_value("world_test", "current_node", ""))
	if not _get_node_by_id(saved_node).is_empty():
		_current_node_id = saved_node
	else:
		_current_node_id = String(_map_data.get("start_node", ""))

	_supplies = maxi(0, int(cfg.get_value("world_test", "supplies", 8)))
	_elapsed_time = maxi(0, int(cfg.get_value("world_test", "elapsed_time", 0)))
	_pending_combat_scene = String(cfg.get_value("world_test", "pending_combat_scene", ""))
	var payload: Variant = cfg.get_value("world_test", "pending_combat_payload", {})
	_pending_combat_payload = payload if typeof(payload) == TYPE_DICTIONARY else {}

	_tags.clear()
	var saved_tags: PackedStringArray = cfg.get_value("world_test", "tags", PackedStringArray())
	for tag in saved_tags:
		_tags[String(tag)] = true

	var saved_counts: Variant = cfg.get_value("world_test", "event_trigger_counts", {})
	if typeof(saved_counts) == TYPE_DICTIONARY:
		_event_trigger_counts = saved_counts.duplicate(true)
	else:
		_event_trigger_counts.clear()
	return true

func _save_state() -> void:
	if _map_data.is_empty():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("world_test", "map_id", String(_map_data.get("map_id", "")))
	cfg.set_value("world_test", "current_node", _current_node_id)
	cfg.set_value("world_test", "supplies", _supplies)
	cfg.set_value("world_test", "elapsed_time", _elapsed_time)
	cfg.set_value("world_test", "pending_combat_scene", _pending_combat_scene)
	cfg.set_value("world_test", "pending_combat_payload", _pending_combat_payload)
	cfg.set_value("world_test", "tags", PackedStringArray(_tags.keys()))
	cfg.set_value("world_test", "event_trigger_counts", _event_trigger_counts)
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("Failed to save world node map test state (error=%d)" % err)

func _get_current_node() -> Dictionary:
	return _get_node_by_id(_current_node_id)

func _get_node_by_id(node_id: String) -> Dictionary:
	if _map_data.is_empty():
		return {}
	var nodes: Dictionary = _map_data.get("nodes_by_id", {})
	if not nodes.has(node_id):
		return {}
	return nodes[node_id]

func _get_tag_summary() -> String:
	if _tags.is_empty():
		return "無"
	var list := PackedStringArray(_tags.keys())
	list.sort()
	return ", ".join(list)

func _log(message: String) -> void:
	_history.append(message)
	if _history.size() > 120:
		_history.pop_front()
	if _log_view != null:
		_log_view.clear()
		for line in _history:
			_log_view.append_text(line + "\n")

func _change_scene(scene_path: String) -> void:
	var error := get_tree().change_scene_to_file(scene_path)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [scene_path, error])

func _consume_world_map_entry_options() -> Dictionary:
	if EventBus == null or not EventBus.has_method("consume_pending_world_map_entry_options"):
		return {}
	var options: Variant = EventBus.consume_pending_world_map_entry_options()
	return options if typeof(options) == TYPE_DICTIONARY else {}

func _apply_world_map_entry_options(options: Dictionary) -> void:
	if options.is_empty():
		return
	var force_node_id := String(options.get("force_node_id", "")).strip_edges()
	if not force_node_id.is_empty() and not _get_node_by_id(force_node_id).is_empty():
		_current_node_id = force_node_id
		_log("已套用世界地圖入口節點：%s" % force_node_id)
	if bool(options.get("clear_pending_combat", false)):
		_pending_combat_scene = ""
		_pending_combat_payload.clear()
	_save_state()
