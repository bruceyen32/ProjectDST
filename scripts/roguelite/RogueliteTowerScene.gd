extends Control

@onready var RogueliteRun: Node = get_node("/root/RogueliteRun")

const Art = preload("res://scripts/roguelite/RogueliteRouteArt.gd")
const NodeCardScene = preload("res://scenes/roguelite/RogueliteNodeCard.tscn")
const PartyStatusOverlayScene = preload("res://scenes/roguelite/RoguelitePartyStatusOverlay.tscn")

@onready var _title_label: Label = %TitleLabel
@onready var _status_label: Label = %StatusLabel
@onready var _map_panel: Control = %MapPanel
@onready var _map_scroll: ScrollContainer = %MapScroll
@onready var _map_canvas: Control = %MapCanvas
@onready var _edge_layer: Control = %EdgeLayer
@onready var _node_layer: Control = %NodeLayer
@onready var _door_layer: Control = %DoorLayer
@onready var _door_stage: Control = %DoorStage
@onready var _door_hint: Label = %DoorHint
@onready var _party_foreground: Control = %PartyForeground
@onready var _discussion_label: Label = $Margin/RootVBox/ContentRow/MapPanel/DoorLayer/DiscussionLabel
@onready var _view_mode_label: Label = %ViewModeLabel
@onready var _view_toggle_button: Button = %ViewToggleButton
@onready var _detail_title_label: Label = %DetailTitleLabel
@onready var _detail_desc_label: Label = %DetailDescLabel
@onready var _enter_button: Button = %EnterButton
@onready var _back_button: Button = %BackButton
@onready var _party_status_button: Button = %PartyStatusButton

var _node_positions: Dictionary = {}
var _node_rows_by_id: Dictionary = {}
var _node_cards_by_id: Dictionary = {}
var _door_buttons_by_id: Dictionary = {}
var _active_party_status_overlay: RoguelitePartyStatusOverlay = null
var _showing_overview := false
var _view_tween: Tween = null
var _view_progress := 0.0
var _paper: TextureRect
var _void: TextureRect
var _detail_style: StyleBoxFlat
var _queued_scroll := 0

const NODE_STEP_Y := 120.0
const NODE_MARGIN_X := 84.0
const NODE_MARGIN_Y := 100.0
const NODE_CARD_SIZE := Vector2(76.0, 92.0)
const NODE_CENTER_OFFSET := Vector2(38.0, 38.0)
const EDGE_POINT_COUNT := 14
const VIEW_TWEEN_SECONDS := 0.62
const DOOR_MIN_SIZE := Vector2(112.0, 180.0)
const DOOR_MAX_SIZE := Vector2(172.0, 250.0)

func _ready() -> void:
	_install_art()
	_title_label.text = GameText.text("roguelite.tower.title", "Tower Route")
	_enter_button.text = GameText.text("roguelite.tower.enter", "Enter Node")
	_back_button.text = GameText.text("roguelite.tower.back_town", "Return to Town")
	_party_status_button.text = GameText.text("roguelite.tower.party_status", "Party Status")
	_enter_button.pressed.connect(_on_enter_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_party_status_button.pressed.connect(_on_party_status_pressed)
	_view_toggle_button.pressed.connect(_on_view_toggle_pressed)
	# 每次打開地圖都先清除選擇，改成點擊節點後才顯示詳情。
	RogueliteRun.select_tower_node("")
	resized.connect(_on_scene_resized)
	call_deferred("_refresh")

func _on_scene_resized() -> void:
	call_deferred("_refresh")

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventMouseButton:
		return
	if is_instance_valid(_active_party_status_overlay):
		return
	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or not _is_pointer_over_map():
		return
	var up := mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP
	var down := mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN
	if not up and not down:
		return
	if _view_progress > 0.0 and _view_progress < 1.0:
		if up and not _showing_overview:
			_set_overview_visible(true)
		elif down and _showing_overview:
			_set_overview_visible(false)
		elif up:
			_queued_scroll += 48
		get_viewport().set_input_as_handled()
	elif up and not _showing_overview:
		_set_overview_visible(true)
		get_viewport().set_input_as_handled()
	elif down and _showing_overview and _is_route_scroll_at_bottom():
		_set_overview_visible(false)
		get_viewport().set_input_as_handled()

func _is_pointer_over_map() -> bool:
	if _map_panel == null:
		return false
	return Rect2(Vector2.ZERO, _map_panel.size).has_point(_map_panel.get_local_mouse_position())

func _is_route_scroll_at_bottom() -> bool:
	if _map_scroll == null:
		return false
	var scroll_bar := _map_scroll.get_v_scroll_bar()
	if scroll_bar == null:
		return true
	var bottom_value := maxf(scroll_bar.min_value, scroll_bar.max_value - scroll_bar.page)
	return scroll_bar.value >= bottom_value - 1.0

func _refresh() -> void:
	_status_label.text = GameText.text("roguelite.tower.status_hint", "Choose one branch and commit to it.")
	_back_button.disabled = true
	_back_button.tooltip_text = GameText.text("roguelite.tower.back_town_locked", "Cannot return to town after tower push starts.")
	for child in _edge_layer.get_children():
		child.queue_free()
	for child in _node_layer.get_children():
		child.queue_free()
	_node_positions.clear()
	_node_rows_by_id.clear()
	_node_cards_by_id.clear()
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
		_node_cards_by_id[node_id] = card
	_build_route_lines()
	_update_detail_panel({})
	call_deferred("_rebuild_doors")
	call_deferred("_apply_view_state", false)
	call_deferred("_focus_map_on_progress")

func _on_node_selected(node_id: String) -> void:
	RogueliteRun.select_tower_node(node_id)
	_update_detail_panel(RogueliteRun.get_selected_tower_node())
	_refresh_selection_visuals(node_id)

func _on_door_selected(node_id: String) -> void:
	_on_node_selected(node_id)

func _refresh_selection_visuals(selected_id: String) -> void:
	for node_id_variant in _node_cards_by_id.keys():
		var node_id := String(node_id_variant)
		var card: Button = _node_cards_by_id[node_id] as Button
		if card == null or not is_instance_valid(card):
			continue
		var row: Dictionary = (_node_rows_by_id.get(node_id, {}) as Dictionary).duplicate()
		row["selected"] = node_id == selected_id
		card.bind(row)
	for node_id_variant in _door_buttons_by_id.keys():
		var node_id := String(node_id_variant)
		var door: Button = _door_buttons_by_id[node_id] as Button
		if door != null and is_instance_valid(door):
			_style_door_button(door, _node_rows_by_id.get(node_id, {}) as Dictionary, node_id == selected_id)

func _rebuild_doors() -> void:
	if _door_stage == null or not is_instance_valid(_door_stage):
		return
	for child in _door_stage.get_children():
		child.queue_free()
	_door_buttons_by_id.clear()
	var available: Array[Dictionary] = []
	for row_variant in _node_rows_by_id.values():
		var row := row_variant as Dictionary
		if String(row.get("status", "locked")) == "available":
			available.append(row)
	available.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("x", 0)) < int(b.get("x", 0))
	)
	if available.is_empty():
		_door_hint.text = "此處暫時沒有能開啟的門"
		return
	_door_hint.text = "滾輪向上：沿著塔身展開完整路線"
	var count := available.size()
	var stage_size := _door_stage.size
	var usable_width := maxf(320.0, stage_size.x - 96.0)
	var gap := clampf(usable_width * 0.045, 16.0, 42.0)
	var door_width := clampf((usable_width - gap * float(count - 1)) / float(count), DOOR_MIN_SIZE.x, DOOR_MAX_SIZE.x)
	var door_height := clampf(stage_size.y * 0.36, DOOR_MIN_SIZE.y, DOOR_MAX_SIZE.y)
	var total_width := door_width * float(count) + gap * float(count - 1)
	var start_x := (stage_size.x - total_width) * 0.5
	var base_y := maxf(72.0, stage_size.y * 0.45 - door_height * 0.5)
	var selected_id := String(RogueliteRun.get_selected_tower_node().get("id", ""))
	for index in range(count):
		var row := available[index]
		var node_id := String(row.get("id", ""))
		var door := Button.new()
		door.name = "Door_%s" % node_id
		door.position = Vector2(start_x + float(index) * (door_width + gap), base_y)
		door.size = Vector2(door_width, door_height)
		door.text = ""
		door.tooltip_text = String(row.get("title", ""))
		door.set_meta("rest_rect", Rect2(door.position, door.size))
		door.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		door.add_theme_font_size_override("font_size", 17)
		door.set_meta("node_id", node_id)
		door.pressed.connect(_on_door_selected.bind(node_id))
		_door_stage.add_child(door)
		_door_buttons_by_id[node_id] = door
		var wood := Art.image(Art.figure(0), door)
		wood.name = "Wood"
		wood.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var symbol := Art.image(Art.icon(String(row.get("type", "battle"))), door)
		symbol.name = "Symbol"
		symbol.size = Vector2(64, 64)
		symbol.position = door.size * 0.5 - symbol.size * 0.5
		Art.tint(symbol, Color(0.92, 0.78, 0.52))
		_style_door_button(door, row, node_id == selected_id)
	_rebuild_party_foreground()

func _rebuild_party_foreground() -> void:
	for child in _party_foreground.get_children():
		child.queue_free()
	var ids: Array = RogueliteRun.get_party_unit_ids()
	var data: Dictionary = RogueliteRun.get_party_unit_data()
	var stage_size := _party_foreground.size
	var count := mini(4, ids.size())
	for index in range(count):
		var unit = data.get(ids[index])
		var class_id := String(unit.class_id) if unit != null else "warrior"
		var atlas_index := int({"warrior": 1, "mage": 2, "rogue": 3, "cleric": 4, "shaman": 5}.get(class_id, 1))
		var figure := Art.image(Art.back_illustration(atlas_index - 1), _party_foreground)
		figure.name = "PartyBack_%d" % (index + 1)
		# Eye-level foreground illustrations, with lower legs outside the frame.
		var height := stage_size.y * 0.72
		figure.size = Vector2(height * figure.texture.get_width() / figure.texture.get_height(), height)
		figure.position = Vector2(stage_size.x * (0.5 + (index - (count - 1) * 0.5) * 0.17) - figure.size.x * 0.5, stage_size.y * 0.49)
	_discussion_label.position.y = stage_size.y * 0.86
	_discussion_label.z_index = 1
	for label in [_discussion_label, _door_hint]:
		label.add_theme_color_override("font_outline_color", Color(0.025, 0.03, 0.04, 0.95))
		label.add_theme_constant_override("outline_size", 6)

func _style_door_button(door: Button, _row: Dictionary, selected: bool) -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		door.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	door.focus_mode = Control.FOCUS_NONE
	var wood := door.get_node("Wood") as TextureRect
	wood.modulate = Color(1.35, 1.20, 0.90) if selected else Color.WHITE

func _door_color(node_type: String) -> Color:
	match node_type:
		"elite": return Color(0.58, 0.25, 0.38, 1.0)
		"supply": return Color(0.46, 0.56, 0.3, 1.0)
		"event": return Color(0.25, 0.49, 0.56, 1.0)
		"boss": return Color(0.67, 0.49, 0.2, 1.0)
		_: return Color(0.52, 0.31, 0.25, 1.0)

func _on_view_toggle_pressed() -> void:
	_set_overview_visible(not _showing_overview)

func _set_overview_visible(show_overview: bool, animated := true) -> void:
	if _showing_overview == show_overview and animated:
		return
	_showing_overview = show_overview
	if _showing_overview and _view_progress <= 0.0:
		_focus_map_on_progress()
	if not show_overview:
		_queued_scroll = 0
	_apply_view_state(animated)

func _apply_view_state(animated := true) -> void:
	if _view_tween != null and _view_tween.is_valid():
		_view_tween.kill()
	_view_mode_label.text = "路線總覽 · 墨跡記錄" if _showing_overview else "門間 · 未知的彼端"
	_view_toggle_button.text = "回到門間 ↓" if _showing_overview else "展開路線 ↑"
	var target := 1.0 if _showing_overview else 0.0
	if not animated:
		_render_transition(target)
		return
	_view_tween = create_tween()
	_view_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_view_tween.tween_method(_render_transition, _view_progress, target, maxf(0.12, VIEW_TWEEN_SECONDS * absf(target - _view_progress)))
	_view_tween.tween_callback(func() -> void:
		if _showing_overview and _queued_scroll > 0:
			_map_scroll.scroll_vertical -= _queued_scroll
		_queued_scroll = 0
	)

func _render_transition(progress: float) -> void:
	_view_progress = progress
	_paper.modulate.a = progress
	_void.modulate.a = 1.0 - progress
	_map_scroll.modulate.a = smoothstep(0.15, 1.0, progress)
	_map_scroll.mouse_filter = Control.MOUSE_FILTER_STOP if progress >= 1.0 else Control.MOUSE_FILTER_IGNORE
	_door_layer.visible = progress < 1.0
	_door_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_door_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fade := 1.0 - smoothstep(0.05, 0.72, progress)
	_party_foreground.modulate.a = fade
	_party_foreground.pivot_offset = _party_foreground.size * Vector2(0.5, 1.0)
	_party_foreground.scale = Vector2.ONE * lerpf(1.0, 0.72, progress)
	_discussion_label.modulate.a = fade
	_door_hint.modulate.a = fade
	_door_layer.get_node("DoorViewTitle").modulate.a = fade
	for node_id in _door_buttons_by_id:
		var door: Button = _door_buttons_by_id[node_id]
		var rest: Rect2 = door.get_meta("rest_rect")
		var target: Vector2 = _map_canvas.global_position + Vector2(_node_positions[node_id]) - _door_stage.global_position
		door.size = rest.size.lerp(NODE_CARD_SIZE, progress)
		door.position = (rest.position + rest.size * 0.5).lerp(target + Vector2(0, 8), progress) - door.size * 0.5
		door.mouse_filter = Control.MOUSE_FILTER_STOP if progress <= 0.0 else Control.MOUSE_FILTER_IGNORE
		door.get_node("Wood").modulate.a = 1.0 - smoothstep(0.15, 0.9, progress)
		var symbol := door.get_node("Symbol") as TextureRect
		symbol.position = door.size * 0.5 - Vector2(32, 32) - Vector2(0, 8 * progress)
		symbol.modulate.a = 1.0 - smoothstep(0.82, 1.0, progress)
		(symbol.material as ShaderMaterial).set_shader_parameter("ink", Color(0.92, 0.78, 0.52).lerp(Color(0.20, 0.13, 0.08), progress))
	for node_id in _node_cards_by_id:
		var card: Button = _node_cards_by_id[node_id]
		card.modulate.a = smoothstep(0.82, 1.0, progress) if _door_buttons_by_id.has(node_id) else 1.0
		card.mouse_filter = Control.MOUSE_FILTER_STOP if progress >= 1.0 else Control.MOUSE_FILTER_IGNORE
	var ink := Color(0.88, 0.84, 0.73).lerp(Color(0.23, 0.17, 0.12), progress)
	for label in [_title_label, _status_label, _detail_title_label, _detail_desc_label, _view_mode_label]:
		label.add_theme_color_override("font_color", ink)
	_detail_style.bg_color = Color(0.07, 0.08, 0.09, 0.88).lerp(Color(0.73, 0.60, 0.43, 0.35), progress)

func _install_art() -> void:
	_paper = Art.image(Art.PAPER, self)
	move_child(_paper, 1)
	_paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_paper.stretch_mode = TextureRect.STRETCH_SCALE
	_map_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_map_panel.clip_contents = true
	_door_layer.get_node("DoorBackdrop").hide()
	_door_layer.get_node("WallGlow").hide()
	_void = Art.image(Art.VOID, _door_layer)
	_door_layer.move_child(_void, 0)
	_void.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_void.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_detail_style = StyleBoxFlat.new()
	_detail_style.bg_color = Color(0.07, 0.08, 0.09, 0.88)
	_detail_style.border_color = Color(0.45, 0.36, 0.24, 0.5)
	_detail_style.set_border_width_all(1)
	$Margin/RootVBox/ContentRow/DetailPanel.add_theme_stylebox_override("panel", _detail_style)
	for button in [_view_toggle_button, _enter_button, _party_status_button, _back_button]:
		button.custom_minimum_size.y = 44
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color(0.23, 0.20, 0.16, 0.9) if state == "normal" else Color(0.36, 0.29, 0.20, 0.9)
			style.border_color = Color(0.58, 0.47, 0.30, 0.6)
			style.set_border_width_all(1)
			button.add_theme_stylebox_override(state, style)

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
		line.width = 2.0
		line.antialiased = true
		var stroke := Curve.new()
		stroke.add_point(Vector2(0, 0.7))
		stroke.add_point(Vector2(0.4, 1.0))
		stroke.add_point(Vector2(1, 0.65))
		line.width_curve = stroke
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		line.default_color = _edge_color(from_id, to_id)
		var from_pos: Vector2 = _node_positions[from_id]
		var to_pos: Vector2 = _node_positions[to_id]
		var direction := (to_pos - from_pos).normalized()
		from_pos += direction * 32.0
		to_pos -= direction * 32.0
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
		return Color(0.29, 0.34, 0.21, 0.85)
	if to_status == "available":
		return Color(0.55, 0.25, 0.13, 0.95)
	if from_status == "completed":
		return Color(0.34, 0.25, 0.17, 0.6)
	return Color(0.32, 0.24, 0.17, 0.55)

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
	var current_id := ""
	if RogueliteRun.has_method("get_current_tower_node_id"):
		current_id = String(RogueliteRun.get_current_tower_node_id())
	if current_id != "" and _node_positions.has(current_id):
		return _node_positions[current_id]

	# 尚未踏入第一關時沒有實體的「塔底節點」，以第一批可用節點的平均高度代替。
	var available: Array[Vector2] = []
	for node_id in _node_rows_by_id.keys():
		var row: Dictionary = _node_rows_by_id[node_id] as Dictionary
		if String(row.get("status", "locked")) == "available" and _node_positions.has(node_id):
			available.append(_node_positions[node_id])
	if current_id == "" and not available.is_empty():
		return _average_point(available)

	var selected_id := String(RogueliteRun.get_selected_tower_node().get("id", ""))
	if selected_id != "" and _node_positions.has(selected_id):
		return _node_positions[selected_id]

	var latest_completed: Array[Vector2] = []
	var latest_completed_floor := -1
	for node_id in _node_rows_by_id.keys():
		var row: Dictionary = _node_rows_by_id[node_id] as Dictionary
		var status := String(row.get("status", "locked"))
		if not _node_positions.has(node_id):
			continue
		if status == "completed":
			var floor := int(row.get("floor", 0))
			if floor > latest_completed_floor:
				latest_completed_floor = floor
				latest_completed = [_node_positions[node_id]]
			elif floor == latest_completed_floor:
				latest_completed.append(_node_positions[node_id])
	if not available.is_empty():
		return _average_point(available)
	if not latest_completed.is_empty():
		return _average_point(latest_completed)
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
