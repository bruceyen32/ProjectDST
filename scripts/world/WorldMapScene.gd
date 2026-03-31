## WorldMapScene.gd
## 正式世界地圖場景主腳本。
##
## 職責：
##   - 從場景中的 WorldMapNodePin 子節點讀取地圖拓撲（節點位置、連線、資料）
##   - 負責全螢幕顯示：背景（佔位）+ 節點圖釘 + HUD + 詳情面板
##   - 管理遊戲狀態：current_node、supplies、elapsed_time、tags
##   - 觸發事件、對話、戰鬥分支（與現有 WorldEventEngine / WorldDialogueOverlay 相容）
##   - 使用 @tool，使設計師在編輯器中即可看到連線及圖釘效果
##
## 編輯器使用方式：
##   1. 在 MapRoot 下新增 WorldMapNodePin 子節點
##   2. 在 Inspector 中指定 node_data（WorldNodeData .tres）
##   3. 直接拖曳節點調整位置；連線會即時更新
##   4. 在 WorldNodeData 的 connected_node_ids 中填入相鄰節點 ID

@tool
class_name WorldMapScene
extends Control

@onready var EventBus: Node = get_node_or_null("/root/EventBus")

const _PinScript      := preload("res://scripts/world/WorldMapNodePin.gd")
const _NodeDataScript := preload("res://scripts/world/WorldNodeData.gd")

# ──────────────────────────────────────
#  常數
# ──────────────────────────────────────
const CAMP_SCENE       := "res://scenes/world/CampScene.tscn"
const MAIN_MENU_SCENE  := "res://scenes/ui/MainMenuScene.tscn"
const EVENT_DB_PATH    := "res://resources/world/events/prototype_world_events.json"
const DIALOGUE_DB_PATH := "res://resources/world/dialogues/prototype_world_dialogues.json"
const SAVE_PATH        := "user://world_map_state.cfg"
const PIN_CLICK_RADIUS := 26.0   # 點擊偵測半徑（稍大於視覺半徑以便操作）

# ──────────────────────────────────────
#  遊戲狀態
# ──────────────────────────────────────
var _current_node_id        := ""
var _supplies               : int = 8
var _elapsed_time           : int = 0
var _tags                   : Dictionary = {}
var _event_trigger_counts   : Dictionary = {}
var _pending_combat_scene   := ""
var _pending_combat_payload : Dictionary = {}
var _dialogue_active        : bool = false

var _map_data : Dictionary = {}    # 由 pin 子節點建構的地圖拓撲字典
var _pins     : Dictionary = {}    # node_id(String) -> WorldMapNodePin
var _event_db : Dictionary = {}
var _dialogue_db : Dictionary = {}

# ──────────────────────────────────────
#  UI 參照（_ready() 中動態建立）
# ──────────────────────────────────────
var _hud_node_label     : Label = null
var _hud_supplies_label : Label = null
var _hud_time_label     : Label = null

var _info_panel         : PanelContainer = null
var _info_name_label    : Label = null
var _info_type_label    : Label = null
var _info_desc_label    : Label = null
var _info_cost_label    : Label = null
var _info_action_btn    : Button = null
var _info_combat_btn    : Button = null
var _selected_node_id   := ""

# ──────────────────────────────────────
#  生命週期
# ──────────────────────────────────────

func _ready() -> void:
	if Engine.is_editor_hint():
		return

	_build_map_from_pins()
	if _map_data.is_empty():
		push_error("WorldMapScene: 無法從 WorldMapNodePin 子節點建構地圖資料，請確認 MapRoot 下有正確的節點。")
		return

	_load_event_db()
	_load_dialogue_db()
	_build_hud()
	_build_info_panel()

	var entry_opts := _consume_entry_options()
	if not _try_load_state():
		_start_new_run()
	_apply_entry_options(entry_opts)
	_refresh_pins()

# ──────────────────────────────────────
#  地圖資料建構（從 Pin 子節點讀取）
# ──────────────────────────────────────

func _build_map_from_pins() -> void:
	var map_root := $MapRoot as Node2D
	if map_root == null:
		push_error("WorldMapScene: 缺少 MapRoot (Node2D) 子節點")
		return

	_pins.clear()
	var nodes_by_id : Dictionary = {}
	var node_order  : Array[String] = []
	var start_node  := ""

	for child in map_root.get_children():
		if not child.has_method("get_node_id"):
			continue
		var pin : _PinScript = child as _PinScript
		if pin == null or pin.node_data == null or pin.node_data.node_id.is_empty():
			push_warning("WorldMapScene: 有一個 WorldMapNodePin 缺少 node_data 或 node_id，已跳過")
			continue

		var nd : _NodeDataScript = pin.node_data as _NodeDataScript
		_pins[nd.node_id] = pin

		if nd.is_start_node:
			start_node = nd.node_id

		# 建構 neighbors 陣列（對應 NodeMapLoader 輸出格式）
		var neighbors : Array = []
		for cid : String in nd.connected_node_ids:
			neighbors.append({
				"to":          cid,
				"cost":        { "supplies": nd.move_cost_supplies, "time": nd.move_cost_time },
				"path_events": [],
			})

		# 建構 node_events 陣列
		var node_events : Array = []
		for eid : String in nd.node_event_ids:
			node_events.append({ "event_id": eid })

		nodes_by_id[nd.node_id] = {
			"id":          nd.node_id,
			"name":        nd.display_name,
			"type":        nd.node_type,
			"description": nd.description,
			"neighbors":   neighbors,
			"node_events": node_events,
		}
		node_order.append(nd.node_id)

	# 若沒有明確的 start_node，預設使用第一個
	if start_node.is_empty() and not node_order.is_empty():
		start_node = node_order[0]

	_map_data = {
		"map_id":           "frontier_world_map",
		"display_name":     "邊境大地圖",
		"start_node":       start_node,
		"default_move_cost": { "supplies": 1, "time": 1 },
		"nodes_by_id":      nodes_by_id,
		"node_order":       node_order,
	}

# ──────────────────────────────────────
#  UI 建構
# ──────────────────────────────────────

func _build_hud() -> void:
	var hud := PanelContainer.new()
	hud.anchor_left   = 0.0
	hud.anchor_top    = 0.0
	hud.anchor_right  = 0.0
	hud.anchor_bottom = 0.0
	hud.offset_right  = 360.0
	hud.offset_bottom = 90.0
	hud.add_theme_constant_override("margin_left",   12)
	hud.add_theme_constant_override("margin_top",    10)
	hud.add_theme_constant_override("margin_right",  12)
	hud.add_theme_constant_override("margin_bottom", 10)
	add_child(hud)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 28)
	hud.add_child(hbox)

	# 輔助函式：建立一個標題+數值的垂直欄位，並回傳數值 Label
	var make_stat := func(title: String) -> Label:
		var vb := VBoxContainer.new()
		hbox.add_child(vb)
		var t := Label.new()
		t.text = title
		t.add_theme_font_size_override("font_size", 10)
		t.modulate = Color(0.60, 0.60, 0.60)
		vb.add_child(t)
		var v := Label.new()
		v.text = "—"
		v.add_theme_font_size_override("font_size", 15)
		vb.add_child(v)
		return v

	_hud_node_label     = make_stat.call("目前位置")
	_hud_supplies_label = make_stat.call("糧食")
	_hud_time_label     = make_stat.call("天數")

func _build_info_panel() -> void:
	_info_panel = PanelContainer.new()
	_info_panel.anchor_left   = 0.775
	_info_panel.anchor_top    = 0.0
	_info_panel.anchor_right  = 1.0
	_info_panel.anchor_bottom = 1.0
	_info_panel.visible = false
	add_child(_info_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left",   14)
	margin.add_theme_constant_override("margin_top",    14)
	margin.add_theme_constant_override("margin_right",  14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_info_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	# 關閉列
	var close_row := HBoxContainer.new()
	vbox.add_child(close_row)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_row.add_child(spacer)
	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.flat = true
	close_btn.pressed.connect(func() -> void:
		_info_panel.visible = false
		_selected_node_id = ""
	)
	close_row.add_child(close_btn)

	# 節點名稱
	_info_name_label = Label.new()
	_info_name_label.add_theme_font_size_override("font_size", 22)
	_info_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_info_name_label)

	# 類型標籤
	_info_type_label = Label.new()
	_info_type_label.modulate = Color(0.66, 0.78, 0.92)
	vbox.add_child(_info_type_label)

	vbox.add_child(HSeparator.new())

	# 描述文字
	_info_desc_label = Label.new()
	_info_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_desc_label.modulate = Color(0.84, 0.88, 0.94)
	vbox.add_child(_info_desc_label)

	# 移動成本提示
	_info_cost_label = Label.new()
	_info_cost_label.add_theme_font_size_override("font_size", 12)
	_info_cost_label.modulate = Color(0.76, 0.76, 0.54)
	_info_cost_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_info_cost_label)

	# 移動 / 狀態按鈕
	_info_action_btn = Button.new()
	_info_action_btn.custom_minimum_size = Vector2(0, 44)
	_info_action_btn.pressed.connect(_on_info_action_pressed)
	vbox.add_child(_info_action_btn)

	# 戰鬥按鈕（有排程戰鬥時才顯示）
	_info_combat_btn = Button.new()
	_info_combat_btn.text = "⚔ 進入已排程戰鬥"
	_info_combat_btn.custom_minimum_size = Vector2(0, 44)
	_info_combat_btn.visible = false
	_info_combat_btn.pressed.connect(_launch_pending_combat)
	vbox.add_child(_info_combat_btn)

	# 將導航按鈕推到底部
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(push)

	vbox.add_child(HSeparator.new())

	var camp_btn := Button.new()
	camp_btn.text = "↩ 返回營地"
	camp_btn.pressed.connect(func() -> void: _change_scene(CAMP_SCENE))
	vbox.add_child(camp_btn)

	var menu_btn := Button.new()
	menu_btn.text = "主選單"
	menu_btn.pressed.connect(func() -> void: _change_scene(MAIN_MENU_SCENE))
	vbox.add_child(menu_btn)

# ──────────────────────────────────────
#  遊戲流程
# ──────────────────────────────────────

func _start_new_run() -> void:
	_current_node_id = String(_map_data.get("start_node", ""))
	_supplies        = 8
	_elapsed_time    = 0
	_tags.clear()
	_event_trigger_counts.clear()
	_pending_combat_scene = ""
	_pending_combat_payload.clear()
	# 觸發起始節點事件
	var cur := _get_node_by_id(_current_node_id)
	if not cur.is_empty():
		_process_events(cur.get("node_events", []), "node")

func _refresh_pins() -> void:
	if _map_data.is_empty():
		return

	var cur      := _get_node_by_id(_current_node_id)
	var reachable := _get_reachable_ids(cur)

	for node_id : String in _pins:
		var pin : _PinScript = _pins[node_id] as _PinScript
		if pin == null:
			continue
		if node_id == _current_node_id:
			pin.set_display_state("current")
		elif reachable.has(node_id):
			pin.set_display_state("reachable")
		else:
			pin.set_display_state("normal")

	# HUD 更新
	if _hud_node_label != null:
		_hud_node_label.text = String(cur.get("name", _current_node_id))
	if _hud_supplies_label != null:
		_hud_supplies_label.text = str(_supplies)
	if _hud_time_label != null:
		_hud_time_label.text = "第 %d 天" % _elapsed_time

	# 戰鬥按鈕可見性
	if _info_combat_btn != null:
		_info_combat_btn.visible = not _pending_combat_scene.is_empty()

	# 若詳情面板正開啟，同步刷新
	if _info_panel != null and _info_panel.visible and not _selected_node_id.is_empty():
		_show_node_info(_selected_node_id)

func _get_reachable_ids(node: Dictionary) -> Dictionary:
	var result : Dictionary = {}
	for edge_raw in node.get("neighbors", []):
		var edge : Dictionary = edge_raw
		var tid := String(edge.get("to", ""))
		if not tid.is_empty():
			result[tid] = true
	return result

# ──────────────────────────────────────
#  輸入處理
# ──────────────────────────────────────

func _input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or _dialogue_active:
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not (mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT):
		return

	# 若點擊落在詳情面板上，讓 UI 自行處理，不觸發地圖點擊
	if _info_panel != null and _info_panel.visible:
		if _info_panel.get_global_rect().has_point(mb.global_position):
			return

	# 尋找最近的圖釘
	var mouse_pos := mb.position   # 視窗像素座標，與 pin.position 空間一致
	var best_id   := ""
	var best_dist := PIN_CLICK_RADIUS
	for node_id : String in _pins:
		var pin : Node2D = _pins[node_id] as Node2D
		if pin == null:
			continue
		var d : float = pin.position.distance_to(mouse_pos)
		if d < best_dist:
			best_dist = d
			best_id   = node_id

	if not best_id.is_empty():
		_selected_node_id = best_id
		_show_node_info(best_id)
		accept_event()

# ──────────────────────────────────────
#  詳情面板
# ──────────────────────────────────────

func _show_node_info(node_id: String) -> void:
	var nd := _get_node_by_id(node_id)
	if nd.is_empty() or _info_panel == null:
		return

	_info_panel.visible = true
	_info_name_label.text = String(nd.get("name", node_id))

	var type := String(nd.get("type", "wild"))
	const TYPE_LABELS := { "town": "🏘 城鎮", "stronghold": "⚔ 據點", "encounter": "❗ 遭遇點", "wild": "🌿 荒野" }
	_info_type_label.text = TYPE_LABELS.get(type, type)

	_info_desc_label.text = String(nd.get("description", ""))

	if node_id == _current_node_id:
		_info_action_btn.text     = "📍 你在這裡"
		_info_action_btn.disabled = true
		_info_cost_label.text     = ""
	else:
		var edge := _find_edge_to(_get_node_by_id(_current_node_id), node_id)
		if not edge.is_empty():
			var cost : Dictionary = edge.get("cost", {})
			var sup  := int(cost.get("supplies", 1))
			var days := int(cost.get("time", 1))
			_info_cost_label.text = "花費：糧食 ×%d　時間 %d 天" % [sup, days]
			if _supplies >= sup:
				_info_action_btn.text     = "前往此地"
				_info_action_btn.disabled = false
			else:
				_info_action_btn.text     = "糧食不足（需 %d，現有 %d）" % [sup, _supplies]
				_info_action_btn.disabled = true
		else:
			_info_action_btn.text     = "無法直接前往"
			_info_action_btn.disabled = true
			_info_cost_label.text     = "從目前位置無直接路徑"

	_info_combat_btn.visible = not _pending_combat_scene.is_empty()

func _on_info_action_pressed() -> void:
	if _selected_node_id.is_empty() or _selected_node_id == _current_node_id:
		return
	_try_move_to_node(_selected_node_id)
	_info_panel.visible = false
	_selected_node_id   = ""

# ──────────────────────────────────────
#  節點移動
# ──────────────────────────────────────

func _try_move_to_node(target_id: String) -> void:
	if target_id == _current_node_id:
		return
	var edge := _find_edge_to(_get_node_by_id(_current_node_id), target_id)
	if edge.is_empty():
		return
	var cost : Dictionary = edge.get("cost", {})
	var sup  := int(cost.get("supplies", 0))
	if _supplies < sup:
		return
	_supplies     -= sup
	_elapsed_time += int(cost.get("time", 0))
	_process_events(edge.get("path_events", []), "path")
	_current_node_id = target_id
	var cur := _get_node_by_id(_current_node_id)
	_process_events(cur.get("node_events", []), "node")
	_save_state()
	_refresh_pins()
	if not _pending_combat_scene.is_empty() and not _dialogue_active:
		call_deferred("_launch_pending_combat")

func _find_edge_to(from_node: Dictionary, target_id: String) -> Dictionary:
	for edge_raw in from_node.get("neighbors", []):
		var edge : Dictionary = edge_raw
		if String(edge.get("to", "")) == target_id:
			return edge
	return {}

# ──────────────────────────────────────
#  事件處理
# ──────────────────────────────────────

func _process_events(raw_events: Variant, scope: String) -> void:
	if typeof(raw_events) != TYPE_ARRAY:
		return
	var events_arr : Array = raw_events
	var warnings := PackedStringArray()
	var direct  : Array[Dictionary] = []
	var pooled  : Dictionary = {}

	for i in range(events_arr.size()):
		var ev_raw : Variant = events_arr[i]
		if typeof(ev_raw) != TYPE_DICTIONARY:
			continue
		var ev_ref : Dictionary = ev_raw
		var ctx := "%s:%s:%d" % [scope, _current_node_id, i]
		var ev := WorldEventEngine.resolve_event(ev_ref, _event_db, warnings, ctx)
		if ev.is_empty():
			continue
		var pool := String(ev.get("pool", "")).strip_edges()
		if pool.is_empty():
			direct.append(ev)
		else:
			if not pooled.has(pool):
				pooled[pool] = []
			pooled[pool].append(ev)

	for w in warnings:
		push_warning(w)

	for ev in direct:
		if _is_event_allowed(ev):
			_apply_event(ev)

	for pool in pooled.keys():
		var avail : Array[Dictionary] = []
		for ev : Dictionary in pooled[pool]:
			if _is_event_allowed(ev):
				avail.append(ev)
		if avail.is_empty():
			continue
		var picked := WorldEventEngine.choose_weighted(avail)
		if not picked.is_empty():
			_apply_event(picked)

func _is_event_allowed(event: Dictionary) -> bool:
	var state := { "supplies": _supplies, "elapsed_time": _elapsed_time, "tags": _tags }
	return WorldEventEngine.check_conditions(event, state) \
		and WorldEventEngine.can_trigger(event, _event_trigger_counts)

func _apply_event(event: Dictionary) -> void:
	var key := WorldEventEngine.event_key(event)
	_event_trigger_counts[key] = int(_event_trigger_counts.get(key, 0)) + 1

	var effects : Variant = event.get("effects", {})
	if typeof(effects) == TYPE_DICTIONARY:
		_apply_effects(effects)

	var combat_scene := String(event.get("combat_scene", ""))
	if not combat_scene.is_empty():
		_pending_combat_scene   = combat_scene
		var payload : Variant   = event.get("combat_payload", {})
		_pending_combat_payload = payload if typeof(payload) == TYPE_DICTIONARY else {}

	var dialogue_id := String(event.get("dialogue_id", "")).strip_edges()
	if not dialogue_id.is_empty():
		_open_dialogue(dialogue_id)

func _apply_effects(effects: Dictionary) -> void:
	_supplies     = maxi(0, _supplies     + int(effects.get("supplies_delta", 0)))
	_elapsed_time = maxi(0, _elapsed_time + int(effects.get("time_delta",    0)))

	var add_tags : Variant = effects.get("add_tags", [])
	if typeof(add_tags) == TYPE_ARRAY:
		for v in add_tags:
			var tag := String(v).strip_edges()
			if not tag.is_empty():
				_tags[tag] = true

	var rem_tags : Variant = effects.get("remove_tags", [])
	if typeof(rem_tags) == TYPE_ARRAY:
		for v in rem_tags:
			_tags.erase(String(v).strip_edges())

# ──────────────────────────────────────
#  對話
# ──────────────────────────────────────

func _open_dialogue(dialogue_id: String) -> void:
	if _dialogue_active:
		return
	if not _dialogue_db.has(dialogue_id):
		push_warning("WorldMapScene: 找不到對話流程 '%s'" % dialogue_id)
		return
	_dialogue_active = true
	var overlay := WorldDialogueOverlay.new()
	overlay.dialogue_completed.connect(_on_dialogue_completed)
	add_child(overlay)
	overlay.start_dialogue(_dialogue_db[dialogue_id])

func _on_dialogue_completed(result: Dictionary) -> void:
	_dialogue_active = false
	_apply_dialogue_result(result)
	_save_state()
	_refresh_pins()
	if not _pending_combat_scene.is_empty():
		call_deferred("_launch_pending_combat")

func _apply_dialogue_result(result: Dictionary) -> void:
	if result.is_empty():
		return
	var add_tags : Variant = result.get("add_tags", [])
	if typeof(add_tags) == TYPE_ARRAY:
		for v in add_tags:
			var tag := String(v).strip_edges()
			if not tag.is_empty():
				_tags[tag] = true
	var rem_tags : Variant = result.get("remove_tags", [])
	if typeof(rem_tags) == TYPE_ARRAY:
		for v in rem_tags:
			_tags.erase(String(v).strip_edges())
	var patch : Variant = result.get("combat_payload_patch", {})
	if typeof(patch) == TYPE_DICTIONARY:
		_pending_combat_payload = _merge_dicts(_pending_combat_payload, patch)

func _merge_dicts(base: Dictionary, patch: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	for k in patch.keys():
		var pv : Variant = patch[k]
		if out.has(k) and typeof(out[k]) == TYPE_DICTIONARY and typeof(pv) == TYPE_DICTIONARY:
			out[k] = _merge_dicts(out[k], pv)
		else:
			out[k] = pv
	return out

# ──────────────────────────────────────
#  戰鬥切換
# ──────────────────────────────────────

func _launch_pending_combat() -> void:
	if _pending_combat_scene.is_empty():
		return
	var packed := load(_pending_combat_scene) as PackedScene
	if packed == null:
		push_error("WorldMapScene: 無法載入戰鬥場景 '%s'" % _pending_combat_scene)
		return
	var next := packed.instantiate()
	if next != null and _pending_combat_payload.has("difficulty_index"):
		next.set("difficulty_index", int(_pending_combat_payload["difficulty_index"]))
	if EventBus != null and EventBus.has_method("set_pending_combat_init_payload"):
		EventBus.set_pending_combat_init_payload(_pending_combat_payload)
	var tree := get_tree()
	var cur  := tree.current_scene
	tree.root.add_child(next)
	tree.current_scene = next
	_pending_combat_scene = ""
	_pending_combat_payload.clear()
	if cur != null:
		cur.queue_free()

# ──────────────────────────────────────
#  存檔 / 讀檔
# ──────────────────────────────────────

func _try_load_state() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return false
	if String(cfg.get_value("world", "map_id", "")) != String(_map_data.get("map_id", "")):
		return false

	var nodes_by_id : Dictionary = _map_data.get("nodes_by_id", {})
	var saved_node   := String(cfg.get_value("world", "current_node", ""))
	_current_node_id = saved_node if nodes_by_id.has(saved_node) \
			else String(_map_data.get("start_node", ""))

	_supplies     = maxi(0, int(cfg.get_value("world", "supplies",     8)))
	_elapsed_time = maxi(0, int(cfg.get_value("world", "elapsed_time", 0)))
	_pending_combat_scene = String(cfg.get_value("world", "pending_combat_scene", ""))
	var payload : Variant = cfg.get_value("world", "pending_combat_payload", {})
	_pending_combat_payload = payload if typeof(payload) == TYPE_DICTIONARY else {}

	_tags.clear()
	var saved_tags : PackedStringArray = cfg.get_value("world", "tags", PackedStringArray())
	for tag : String in saved_tags:
		_tags[tag] = true

	var saved_counts : Variant = cfg.get_value("world", "event_trigger_counts", {})
	_event_trigger_counts = saved_counts.duplicate(true) \
			if typeof(saved_counts) == TYPE_DICTIONARY else {}
	return true

func _save_state() -> void:
	if _map_data.is_empty():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("world", "map_id",                  String(_map_data.get("map_id", "")))
	cfg.set_value("world", "current_node",             _current_node_id)
	cfg.set_value("world", "supplies",                 _supplies)
	cfg.set_value("world", "elapsed_time",             _elapsed_time)
	cfg.set_value("world", "pending_combat_scene",     _pending_combat_scene)
	cfg.set_value("world", "pending_combat_payload",   _pending_combat_payload)
	cfg.set_value("world", "tags",                     PackedStringArray(_tags.keys()))
	cfg.set_value("world", "event_trigger_counts",     _event_trigger_counts)
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("WorldMapScene: 存檔失敗 (error=%d)" % err)

# ──────────────────────────────────────
#  資料庫讀取
# ──────────────────────────────────────

func _load_event_db() -> void:
	_event_db.clear()
	var loaded := WorldEventEngine.load_event_db(EVENT_DB_PATH)
	if not bool(loaded.get("ok", false)):
		var errors : PackedStringArray = loaded.get("errors", PackedStringArray())
		push_error("WorldMapScene: 事件 DB 載入失敗：%s" % "; ".join(errors))
		return
	_event_db = loaded.get("events", {})

func _load_dialogue_db() -> void:
	_dialogue_db.clear()
	var file := FileAccess.open(DIALOGUE_DB_PATH, FileAccess.READ)
	if file == null:
		push_error("WorldMapScene: 對話 DB 載入失敗：%s" % DIALOGUE_DB_PATH)
		return
	var parsed : Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("WorldMapScene: 對話 DB 根必須是物件：%s" % DIALOGUE_DB_PATH)
		return
	var root : Dictionary = parsed
	for raw in root.get("dialogues", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var d : Dictionary = raw
		var id := String(d.get("id", "")).strip_edges()
		if not id.is_empty():
			_dialogue_db[id] = d

# ──────────────────────────────────────
#  入口選項（從 EventBus 取得跨場景參數）
# ──────────────────────────────────────

func _consume_entry_options() -> Dictionary:
	if Engine.is_editor_hint() or EventBus == null:
		return {}
	if not EventBus.has_method("consume_pending_world_map_entry_options"):
		return {}
	var opts : Variant = EventBus.consume_pending_world_map_entry_options()
	return opts if typeof(opts) == TYPE_DICTIONARY else {}

func _apply_entry_options(options: Dictionary) -> void:
	if options.is_empty():
		return
	var nodes_by_id : Dictionary = _map_data.get("nodes_by_id", {})
	var force_node := String(options.get("force_node_id", "")).strip_edges()
	if not force_node.is_empty() and nodes_by_id.has(force_node):
		_current_node_id = force_node
	if bool(options.get("clear_pending_combat", false)):
		_pending_combat_scene = ""
		_pending_combat_payload.clear()
	_save_state()

# ──────────────────────────────────────
#  工具函式
# ──────────────────────────────────────

func _get_node_by_id(node_id: String) -> Dictionary:
	if _map_data.is_empty():
		return {}
	var nodes : Dictionary = _map_data.get("nodes_by_id", {})
	return nodes.get(node_id, {}) as Dictionary

func _change_scene(path: String) -> void:
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("WorldMapScene: 場景切換失敗 %s (error=%d)" % [path, err])
