extends Node2D

@onready var EventBus: Node = get_node("/root/EventBus")
@onready var iso_grid: IsoGrid = $IsoGrid
@onready var input_handler: GridInputHandler = $GridInputHandler
@onready var units_layer: Node2D = $UnitsLayer
@onready var camera: Camera2D = $Camera2D

const UNIT_SCENE := preload("res://scenes/units/BattleUnit.tscn")
const UnitDataCsvLoader = preload("res://scripts/units/UnitDataCsvLoader.gd")
const LevelConfigRuntimeScript = preload("res://scripts/battle/LevelConfigRuntime.gd")
const EquipmentValidatorScript = preload("res://scripts/units/EquipmentValidator.gd")
const PartyLoadoutOverlayScene = preload("res://scenes/ui/PartyLoadoutOverlay.tscn")
const CampPathfinderScript = preload("res://scripts/world/CampPathfinder.gd")
const UNIT_DATA_CSV := "res://resources/units/unit_data.csv"
const LEVEL_CONFIG_PATH := "res://resources/levels/camp_departure_level_16x16.tres"
const WORLD_MAP_SCENE := "res://scenes/world/WorldMapScene.tscn"
const TRAIN_CHAIN_GAP_STEPS := 1
const FOLLOW_SLOT_OFFSETS: Array[Vector2i] = [
	Vector2i(-1, 1),
	Vector2i(1, 1),
	Vector2i(-1, 0),
	Vector2i(1, 0),
	Vector2i(0, 1),
	Vector2i(-2, 1),
	Vector2i(2, 1),
	Vector2i(0, 2),
]

var _unit_data_by_id: Dictionary = {}
var _level_config: LevelConfigData
var _party_units: Array = []
var _player_unit = null
var _moving: bool = false
var _current_tween: Tween = null          # 當前進行中的移動 tween
var _active_move_tweens: Array = []
var _camp_move_interrupted: bool = false  # true = 收到中斷請求
var _pending_move_world_pos: Vector2 = Vector2.ZERO  # 待處理重定向像素位置
var _pending_move_cell: Vector2i = Vector2i(-1, -1)  # 待處理重定向格子
var _last_follow_move_dir: Vector2i = Vector2i(0, 1)
var _battle_mode: bool = false             # true = 回合戰鬥移動模式（測試用）
var _battle_mode_btn: Button = null        # 模式切換按鈕參考
var _exit_cells: Dictionary = {}
var _facility_cells: Dictionary = {}

var _hint_label: Label
var _camp_info_label: Label
var _exit_panel: PanelContainer
var _member_panel: PanelContainer
var _member_name_label: Label
var _member_detail_label: Label
var _member_focus_unit = null
var _member_set_leader_btn: Button
var _facility_panel: PanelContainer
var _facility_title_label: Label
var _facility_desc_label: Label
var _facility_action_primary_btn: Button
var _facility_action_secondary_btn: Button
var _facility_action_close_btn: Button
var _active_loadout_overlay: PartyLoadoutOverlay

func _ready() -> void:
	_unit_data_by_id = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	if _unit_data_by_id.is_empty():
		push_error("CampScene: failed to load unit data from %s" % UNIT_DATA_CSV)
		return

	_level_config = load(LEVEL_CONFIG_PATH) as LevelConfigData
	if _level_config == null:
		push_error("CampScene: failed to load level config: %s" % LEVEL_CONFIG_PATH)
		return

	if EventBus != null and EventBus.has_method("ensure_party_loadout_state"):
		EventBus.ensure_party_loadout_state(_unit_data_by_id)

	LevelConfigRuntimeScript.apply_to_grid(iso_grid, _level_config)
	iso_grid.draw_base_map()
	iso_grid.cursor_enabled = false  # 營地模式不顯示地格白框
	input_handler.grid = iso_grid
	if camera.has_method("refresh_limits"):
		camera.refresh_limits()

	_setup_exit_cells()
	_setup_facility_cells()
	_spawn_party_units()
	_build_ui()
	_draw_exit_highlight()
	_draw_facility_highlight()
	_refresh_exit_prompt()
	_focus_camera_on_player.call_deferred(0.0)

	EventBus.camp_world_clicked.connect(_on_camp_world_clicked)
	EventBus.cell_clicked.connect(_on_cell_clicked_battle)
	EventBus.action_cancelled.connect(_on_action_cancelled)

func _exit_tree() -> void:
	if camera != null and camera.has_method("stop_follow"):
		camera.stop_follow()

func _setup_exit_cells() -> void:
	_exit_cells.clear()
	for x in [7, 8]:
		_exit_cells[Vector2i(x, 0)] = true
	for y in [7, 8]:
		_exit_cells[Vector2i(15, y)] = true

func _setup_facility_cells() -> void:
	_facility_cells.clear()
	_facility_cells[Vector2i(7, 7)] = {
		"id": "campfire",
		"title": "營火休整",
		"desc": "隊伍在營火旁短暫休整，回復全員 HP/AP。",
		"primary": "全隊休整",
		"secondary": "維持現狀",
	}
	_facility_cells[Vector2i(6, 6)] = {
		"id": "supply_tent",
		"title": "補給帳",
		"desc": "驗證隊伍裝備資料結構：背包一致性、裝備槽類型、屬性門檻。",
		"primary": "驗證全隊裝備",
		"secondary": "套用測試裝備",
	}
	_facility_cells[Vector2i(9, 6)] = {
		"id": "tactical_board",
		"title": "戰術板",
		"desc": "檢視下一段任務與隊伍配置提示。",
		"primary": "查看任務提示",
		"secondary": "離開",
	}

func _spawn_party_units() -> void:
	if _level_config == null or _level_config.player_spawns.is_empty():
		push_error("CampScene: no player spawn in level config")
		return

	_party_units.clear()
	for spawn in _level_config.player_spawns:
		if spawn == null:
			continue
		var unit_id := String(spawn.unit_id)
		if not _unit_data_by_id.has(unit_id):
			push_warning("CampScene: unit id not found, skip spawn: %s" % unit_id)
			continue
		var unit = UNIT_SCENE.instantiate()
		unit.data = _unit_data_by_id[unit_id]
		unit.grid_pos = spawn.cell
		unit.elevation_level = iso_grid.get_cell_height(spawn.cell)
		unit.position = iso_grid.cell_to_world(spawn.cell)
		unit.set_meta("camp_unit_id", unit_id)
		units_layer.add_child(unit)
		iso_grid.set_unit_on_cell(spawn.cell, unit)
		_party_units.append(unit)

	for unit in _party_units:
		if String(unit.get_meta("camp_unit_id", "")) == "player_eir":
			_player_unit = unit
			break

	if _player_unit == null and not _party_units.is_empty():
		_player_unit = _party_units[0]

	if _player_unit != null and _player_unit.has_method("set_selected"):
		_player_unit.set_selected(true)

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_left", 18)
	root.add_theme_constant_override("margin_top", 14)
	root.add_theme_constant_override("margin_right", 18)
	root.add_theme_constant_override("margin_bottom", 14)
	layer.add_child(root)

	var layout := VBoxContainer.new()
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 8)
	root.add_child(layout)

	var title := Label.new()
	title.text = "營地"
	title.add_theme_font_size_override("font_size", 24)
	layout.add_child(title)

	_hint_label = Label.new()
	_hint_label.text = "點擊地面可自由移動。走到北門或東門出口可離開營地。"
	_hint_label.modulate = Color(0.86, 0.9, 0.97, 1.0)
	layout.add_child(_hint_label)

	_camp_info_label = Label.new()
	_camp_info_label.text = "營地設施：營火休整、補給帳、戰術板。點選隊員可查看狀態或切換主控。"
	_camp_info_label.modulate = Color(0.76, 0.83, 0.92, 1.0)
	layout.add_child(_camp_info_label)

	var quick_row := HBoxContainer.new()
	quick_row.add_theme_constant_override("separation", 8)
	layout.add_child(quick_row)

	var loadout_btn := Button.new()
	loadout_btn.text = "裝備"
	loadout_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loadout_btn.pressed.connect(_open_loadout_overlay)
	quick_row.add_child(loadout_btn)

	_battle_mode_btn = Button.new()
	_battle_mode_btn.text = "[測試] 切換回合移動"
	_battle_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_battle_mode_btn.pressed.connect(_toggle_battle_mode)
	quick_row.add_child(_battle_mode_btn)

	layout.add_spacer(false)

	_exit_panel = PanelContainer.new()
	_exit_panel.visible = false
	layout.add_child(_exit_panel)

	var exit_content := VBoxContainer.new()
	exit_content.add_theme_constant_override("separation", 6)
	_exit_panel.add_child(exit_content)

	var exit_title := Label.new()
	exit_title.text = "你已到達紮營出口"
	exit_title.add_theme_font_size_override("font_size", 18)
	exit_content.add_child(exit_title)

	var exit_desc := Label.new()
	exit_desc.text = "要收夕紮營，返回大地圖嗎？"
	exit_desc.modulate = Color(0.84, 0.88, 0.95, 1.0)
	exit_content.add_child(exit_desc)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	exit_content.add_child(row)

	var leave_btn := Button.new()
	leave_btn.text = "收夕紮營"
	leave_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leave_btn.pressed.connect(_leave_camp)
	row.add_child(leave_btn)

	var stay_btn := Button.new()
	stay_btn.text = "留在營地"
	stay_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stay_btn.pressed.connect(func() -> void:
		_exit_panel.visible = false
	)
	row.add_child(stay_btn)

	_member_panel = PanelContainer.new()
	_member_panel.visible = false
	layout.add_child(_member_panel)

	var member_content := VBoxContainer.new()
	member_content.add_theme_constant_override("separation", 6)
	_member_panel.add_child(member_content)

	_member_name_label = Label.new()
	_member_name_label.add_theme_font_size_override("font_size", 18)
	member_content.add_child(_member_name_label)

	_member_detail_label = Label.new()
	_member_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	member_content.add_child(_member_detail_label)

	var close_member_btn := Button.new()
	close_member_btn.text = "關閉"
	close_member_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_member_btn.pressed.connect(func() -> void:
		_member_panel.visible = false
	)
	member_content.add_child(close_member_btn)

	_member_set_leader_btn = Button.new()
	_member_set_leader_btn.text = "設為主控角色"
	_member_set_leader_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_member_set_leader_btn.pressed.connect(_set_member_as_controlled)
	member_content.add_child(_member_set_leader_btn)

	_facility_panel = PanelContainer.new()
	_facility_panel.visible = false
	layout.add_child(_facility_panel)

	var facility_content := VBoxContainer.new()
	facility_content.add_theme_constant_override("separation", 6)
	_facility_panel.add_child(facility_content)

	_facility_title_label = Label.new()
	_facility_title_label.add_theme_font_size_override("font_size", 18)
	facility_content.add_child(_facility_title_label)

	_facility_desc_label = Label.new()
	_facility_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	facility_content.add_child(_facility_desc_label)

	_facility_action_primary_btn = Button.new()
	_facility_action_primary_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_facility_action_primary_btn.pressed.connect(_on_facility_primary_action)
	facility_content.add_child(_facility_action_primary_btn)

	_facility_action_secondary_btn = Button.new()
	_facility_action_secondary_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_facility_action_secondary_btn.pressed.connect(_on_facility_secondary_action)
	facility_content.add_child(_facility_action_secondary_btn)

	_facility_action_close_btn = Button.new()
	_facility_action_close_btn.text = "關閉"
	_facility_action_close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_facility_action_close_btn.pressed.connect(func() -> void:
		_facility_panel.visible = false
	)
	facility_content.add_child(_facility_action_close_btn)

func _on_action_cancelled() -> void:
	if _exit_panel != null:
		_exit_panel.visible = false
	if _member_panel != null:
		_member_panel.visible = false
	if _facility_panel != null:
		_facility_panel.visible = false

func _focus_camera_on_player(smooth_time: float = 0.0) -> void:
	if camera == null or _player_unit == null or not is_instance_valid(_player_unit):
		return
	if camera.has_method("focus_on_unit"):
		camera.focus_on_unit(_player_unit, smooth_time)
	elif camera is Camera2D:
		camera.position = _player_unit.global_position
	if camera.has_method("start_follow_unit"):
		camera.start_follow_unit(_player_unit, false)

func _is_follow_cell_walkable(cell: Vector2i) -> bool:
	if not iso_grid.is_valid_cell(cell):
		return false
	if iso_grid.obstacle_cells.has(cell):
		return false
	if iso_grid._is_cell_walk_blocked_by_terrain(cell, false):
		return false
	return true

func _normalize_cell_delta(delta: Vector2i) -> Vector2i:
	return Vector2i(
		0 if delta.x == 0 else (1 if delta.x > 0 else -1),
		0 if delta.y == 0 else (1 if delta.y > 0 else -1)
	)

func _get_follow_direction(anchor_cell: Vector2i, leader_goal_cell: Vector2i) -> Vector2i:
	var move_dir := _normalize_cell_delta(leader_goal_cell - anchor_cell)
	if move_dir != Vector2i.ZERO:
		_last_follow_move_dir = move_dir
		return move_dir
	if _last_follow_move_dir != Vector2i.ZERO:
		return _last_follow_move_dir
	return Vector2i(0, 1)

func _get_follow_offset_priority(move_dir: Vector2i, follower_index: int) -> Array[Vector2i]:
	var back := Vector2i(-move_dir.x, -move_dir.y)
	var left := Vector2i(-move_dir.y, move_dir.x)
	var right := Vector2i(move_dir.y, -move_dir.x)
	if left == Vector2i.ZERO and right == Vector2i.ZERO:
		left = Vector2i(-1, 0)
		right = Vector2i(1, 0)
	var side_a := left if follower_index % 2 == 0 else right
	var side_b := right if follower_index % 2 == 0 else left
	return [
		back,
		back + side_a,
		back + side_b,
		back * 2,
		back * 2 + side_a,
		back * 2 + side_b,
		back + side_a * 2,
		back + side_b * 2,
	]

func _cell_chebyshev_distance(a: Vector2i, b: Vector2i) -> int:
	return maxi(abs(a.x - b.x), abs(a.y - b.y))

func _pick_follow_target_for_unit(unit, reserved: Dictionary) -> Vector2i:
	return _pick_follow_target_for_anchor(unit, reserved, _player_unit.grid_pos)

func _pick_follow_target_for_anchor(unit, reserved: Dictionary, anchor_cell: Vector2i, preferred_offsets: Array = []) -> Vector2i:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return unit.grid_pos

	var offsets: Array = preferred_offsets if not preferred_offsets.is_empty() else FOLLOW_SLOT_OFFSETS
	for offset in offsets:
		var candidate: Vector2i = anchor_cell + offset
		if not _is_follow_cell_walkable(candidate):
			continue
		if reserved.has(candidate):
			continue
		return candidate

	var best_cell: Vector2i = unit.grid_pos
	var best_score: float = INF
	for radius in range(1, 5):
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if maxi(abs(dx), abs(dy)) != radius:
					continue
				var candidate: Vector2i = anchor_cell + Vector2i(dx, dy)
				if not _is_follow_cell_walkable(candidate):
					continue
				if reserved.has(candidate):
					continue
				var score := float(unit.grid_pos.distance_squared_to(candidate)) * 1.2 + float(anchor_cell.distance_squared_to(candidate))
				if score < best_score:
					best_score = score
					best_cell = candidate
	if best_score < INF:
		return best_cell
	return unit.grid_pos

func _update_party_followers() -> void:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return

	var followers: Array = []
	for unit in _party_units:
		if unit == null or not is_instance_valid(unit):
			continue
		if unit == _player_unit:
			continue
		followers.append(unit)
	if followers.is_empty():
		return

	var reserved: Dictionary = {}
	reserved[_player_unit.grid_pos] = true
	for cell in _facility_cells.keys():
		reserved[cell] = true

	for follower in followers:
		iso_grid.set_unit_on_cell(follower.grid_pos, null)

	var moves: Array = []
	for follower in followers:
		var target_cell := _pick_follow_target_for_anchor(follower, reserved, _player_unit.grid_pos)
		reserved[target_cell] = true
		var target_height := iso_grid.get_cell_height(target_cell)
		follower.grid_pos = target_cell
		follower.elevation_level = target_height
		follower.z_as_relative = false
		follower.z_index = GridDepth.unit(target_cell, target_height)
		iso_grid.set_unit_on_cell(target_cell, follower)
		moves.append({
			"unit": follower,
			"world": iso_grid.cell_to_world(target_cell),
		})

	var tween := create_tween()
	for move in moves:
		var follower = move["unit"]
		var world: Vector2 = move["world"]
		tween.parallel().tween_property(follower, "position", world, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)

func _kill_active_move_tweens() -> void:
	for tw in _active_move_tweens:
		if tw != null and is_instance_valid(tw) and tw.is_running():
			tw.kill()
	_active_move_tweens.clear()

func _get_follow_static_reservations() -> Dictionary:
	var reserved: Dictionary = {}
	for cell in _facility_cells.keys():
		reserved[cell] = true
	return reserved

func _find_visual_cell_for_unit(unit, search_radius: int = 3) -> Vector2i:
	if unit == null or not is_instance_valid(unit):
		return Vector2i(-1, -1)
	var best_cell: Vector2i = unit.grid_pos
	var best_dist: float = INF
	for radius in range(0, search_radius + 1):
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if radius > 0 and maxi(abs(dx), abs(dy)) != radius:
					continue
				var candidate: Vector2i = unit.grid_pos + Vector2i(dx, dy)
				if not _is_follow_cell_walkable(candidate):
					continue
				var d: float = unit.position.distance_squared_to(iso_grid.cell_to_world(candidate))
				if d < best_dist:
					best_dist = d
					best_cell = candidate
	return best_cell

func _sync_unit_grid_to_visual(unit) -> Vector2i:
	var visual_cell := _find_visual_cell_for_unit(unit)
	if visual_cell == Vector2i(-1, -1):
		return visual_cell
	unit.grid_pos = visual_cell
	unit.elevation_level = iso_grid.get_cell_height(visual_cell)
	unit.z_as_relative = false
	unit.z_index = GridDepth.unit(visual_cell, unit.elevation_level)
	return visual_cell

func _has_running_follower_tweens(follower_tweens: Dictionary) -> bool:
	for tw in follower_tweens.values():
		if tw != null and is_instance_valid(tw) and tw.is_running():
			return true
	return false

func _update_dynamic_follower_motion(follower_tweens: Dictionary, follower_targets: Dictionary, leader_goal_cell: Vector2i) -> void:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return

	var reserved := _get_follow_static_reservations()
	var anchor_cell := _sync_unit_grid_to_visual(_player_unit)
	if anchor_cell == Vector2i(-1, -1):
		return
	var move_dir := _get_follow_direction(anchor_cell, leader_goal_cell)
	reserved[anchor_cell] = true
	var follower_index := 0

	for unit in _party_units:
		if unit == null or not is_instance_valid(unit) or unit == _player_unit:
			continue

		var current_cell := _sync_unit_grid_to_visual(unit)
		if current_cell == Vector2i(-1, -1):
			continue

		var preferred_offsets := _get_follow_offset_priority(move_dir, follower_index)
		var desired_cell := current_cell
		if _cell_chebyshev_distance(current_cell, anchor_cell) > 1:
			desired_cell = _pick_follow_target_for_anchor(unit, reserved, anchor_cell, preferred_offsets)

		var active_tween: Tween = follower_tweens.get(unit, null)
		var current_target: Vector2i = follower_targets.get(unit, Vector2i(-999, -999))

		var keep_current_target := false
		if current_target != Vector2i(-999, -999) and current_target != desired_cell and _is_follow_cell_walkable(current_target) and not reserved.has(current_target):
			var current_offset := current_target - anchor_cell
			var current_dot := current_offset.x * move_dir.x + current_offset.y * move_dir.y
			if current_dot <= 0 and _cell_chebyshev_distance(current_target, anchor_cell) <= 2:
				keep_current_target = true

		if keep_current_target:
			desired_cell = current_target

		reserved[desired_cell] = true

		if desired_cell == current_cell:
			follower_targets[unit] = desired_cell
			if active_tween != null and is_instance_valid(active_tween) and active_tween.is_running():
				active_tween.kill()
			follower_tweens[unit] = null
			follower_index += 1
			continue

		if active_tween != null and is_instance_valid(active_tween) and active_tween.is_running() and current_target == desired_cell:
			continue

		if active_tween != null and is_instance_valid(active_tween) and active_tween.is_running():
			active_tween.kill()

		var waypoints := CampPathfinderScript.find_smooth_waypoints(iso_grid, current_cell, desired_cell, unit)
		if waypoints.is_empty():
			waypoints = [desired_cell]

		var tween: Tween = unit.create_tween()
		_active_move_tweens.append(tween)
		for wp in waypoints:
			var target_world: Vector2 = iso_grid.cell_to_world(wp)
			var dist: float = unit.position.distance_to(target_world)
			var duration: float = maxf(0.05, dist / 220.0)
			tween.tween_property(unit, "position", target_world, duration).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_LINEAR)
		follower_tweens[unit] = tween
		follower_targets[unit] = desired_cell
		follower_index += 1

func _snap_party_units_to_visual_cells(snap_positions: bool = true) -> void:
	if _party_units.is_empty():
		return

	for unit in _party_units:
		if unit == null or not is_instance_valid(unit):
			continue
		iso_grid.set_unit_on_cell(unit.grid_pos, null)

	var reserved: Dictionary = {}
	for cell in _facility_cells.keys():
		reserved[cell] = true

	for unit in _party_units:
		if unit == null or not is_instance_valid(unit):
			continue
		var best_cell: Vector2i = unit.grid_pos
		var best_dist: float = INF
		for radius in range(0, 4):
			for dx in range(-radius, radius + 1):
				for dy in range(-radius, radius + 1):
					if radius > 0 and maxi(abs(dx), abs(dy)) != radius:
						continue
					var candidate: Vector2i = unit.grid_pos + Vector2i(dx, dy)
					if not _is_follow_cell_walkable(candidate):
						continue
					if reserved.has(candidate):
						continue
					var d: float = unit.position.distance_squared_to(iso_grid.cell_to_world(candidate))
					if d < best_dist:
						best_dist = d
						best_cell = candidate
		if unit == _player_unit and _is_follow_cell_walkable(unit.grid_pos) and not reserved.has(unit.grid_pos):
			best_cell = unit.grid_pos
		unit.grid_pos = best_cell
		unit.elevation_level = iso_grid.get_cell_height(best_cell)
		if snap_positions:
			unit.position = iso_grid.cell_to_world(best_cell)
		unit.z_as_relative = false
		unit.z_index = GridDepth.unit(best_cell, unit.elevation_level)
		iso_grid.set_unit_on_cell(best_cell, unit)
		reserved[best_cell] = true

# ─── 戰鬥模式切換（測試用）────────────────────────────────────

func _toggle_battle_mode() -> void:
	if _moving:
		return
	_battle_mode = not _battle_mode
	if _battle_mode:
		# 切入回合模式：全隊吸附到最近的格子中心
		_snap_all_units_to_nearest_cell()
		iso_grid.cursor_enabled = true
		_battle_mode_btn.text = "[測試] 切回營地移動"
		_hint_label.text = "回合戰鬥移動模式：點擊格子移動角色。"
	else:
		# 切回營地模式
		iso_grid.cursor_enabled = false
		iso_grid._clear_cursor_highlight()
		_battle_mode_btn.text = "[測試] 切換回合移動"
		_hint_label.text = "點擊地面可自由移動。走到北門或東門出口可離開營地。"

func _snap_all_units_to_nearest_cell() -> void:
	# 先全部清除佔位，避免互相卡住
	for unit in _party_units:
		if unit == null or not is_instance_valid(unit):
			continue
		iso_grid.set_unit_on_cell(unit.grid_pos, null)

	# 逐一找最近的未被佔用格子並吸附
	var occupied: Dictionary = {}
	for unit in _party_units:
		if unit == null or not is_instance_valid(unit):
			continue
		var best_cell: Vector2i = unit.grid_pos
		var best_dist: float = INF
		for dx in range(-3, 4):
			for dy in range(-3, 4):
				var candidate: Vector2i = unit.grid_pos + Vector2i(dx, dy)
				if not iso_grid.is_valid_cell(candidate):
					continue
				if iso_grid.obstacle_cells.has(candidate):
					continue
				if iso_grid._is_cell_walk_blocked_by_terrain(candidate, false):
					continue
				if occupied.has(candidate):
					continue
				var d: float = unit.position.distance_to(iso_grid.cell_to_world(candidate))
				if d < best_dist:
					best_dist = d
					best_cell = candidate
		occupied[best_cell] = true
		var target_pos := iso_grid.cell_to_world(best_cell)
		var target_height := iso_grid.get_cell_height(best_cell)
		unit.grid_pos = best_cell
		unit.elevation_level = target_height
		unit.z_as_relative = false
		unit.z_index = GridDepth.unit(best_cell, target_height)
		iso_grid.set_unit_on_cell(best_cell, unit)
		var tween: Tween = create_tween()
		tween.tween_property(unit, "position", target_pos, 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)

## 回合戰鬥移動模式的點擊處理（格子為單位，逐格走路）
func _on_cell_clicked_battle(cell: Vector2i) -> void:
	if not _battle_mode:
		return
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	if _moving:
		return
	if not iso_grid.is_valid_cell(cell):
		return
	if cell == _player_unit.grid_pos:
		return
	var occupant = iso_grid.get_unit_on_cell(cell)
	if occupant != null and occupant != _player_unit:
		_show_member_info(occupant)
		return
	# 使用原始 IsoGrid 格子路徑（逐格移動體感）
	var path := iso_grid.find_path(_player_unit.grid_pos, cell, _player_unit, true)
	if path.is_empty():
		return
	var world_positions: Array = []
	var heights: Array = []
	for step in path:
		world_positions.append(iso_grid.cell_to_world(step))
		heights.append(iso_grid.get_cell_height(step))
	_moving = true
	iso_grid.set_unit_on_cell(_player_unit.grid_pos, null)
	await _player_unit.move_along_path(path, world_positions, heights)
	if _player_unit != null and is_instance_valid(_player_unit):
		iso_grid.set_unit_on_cell(_player_unit.grid_pos, _player_unit)
	_update_party_followers()
	_focus_camera_on_player(0.12)
	_moving = false
	_draw_exit_highlight()
	_draw_facility_highlight()
	_refresh_exit_prompt()

func _on_camp_world_clicked(world_pos: Vector2, cell: Vector2i) -> void:
	if _battle_mode:
		return  # 回合模式由 _on_cell_clicked_battle 處理
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	if not iso_grid.is_valid_cell(cell):
		return
	if world_pos.distance_to(_player_unit.position) < 2.0:
		return
	var occupant = iso_grid.get_unit_on_cell(cell)
	if occupant != null and occupant != _player_unit:
		_show_member_info(occupant)
		return
	_member_panel.visible = false
	_facility_panel.visible = false

	if _moving:
		# 移動中：記錄新目標，設定中斷旗標，等當前 tween 結束後立即重啟
		_pending_move_world_pos = world_pos
		_pending_move_cell = cell
		_camp_move_interrupted = true
		return

	_start_move_to(world_pos, cell)

func _start_move_to(world_pos: Vector2, cell: Vector2i) -> void:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	# 同格內點選：無需尋路，直接移動到點擊像素
	if cell == _player_unit.grid_pos:
		await _move_player_smooth([cell], world_pos)
		return
	# 取得簡化後的轉折點（點對點直線，遇障才轉折）
	var waypoints := CampPathfinderScript.find_smooth_waypoints(iso_grid, _player_unit.grid_pos, cell, _player_unit)
	if waypoints.is_empty():
		return
	await _move_player_smooth(waypoints, world_pos)

## 平滑移動：角色在轉折點之間做像素直線插值，不逐格停頓。
## final_pixel: 實際點擊的格子local像素位置（最後一段以此為終點，不頂對格子中心）
func _move_player_smooth(waypoints: Array[Vector2i], final_pixel: Vector2) -> void:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	_moving = true
	_camp_move_interrupted = false
	_current_tween = null
	_kill_active_move_tweens()
	_exit_panel.visible = false
	_member_panel.visible = false
	_facility_panel.visible = false
	iso_grid.clear_highlights()

	const PIXELS_PER_SEC := 220.0
	var leader_target_cell: Vector2i = waypoints[waypoints.size() - 1]
	var last_idx: int = waypoints.size() - 1
	_current_tween = _player_unit.create_tween()
	_active_move_tweens.append(_current_tween)
	for i in range(waypoints.size()):
		var wp: Vector2i = waypoints[i]
		var target_world: Vector2 = final_pixel if i == last_idx else iso_grid.cell_to_world(wp)
		var dist: float = _player_unit.position.distance_to(target_world)
		var duration: float = maxf(0.05, dist / PIXELS_PER_SEC)
		_current_tween.tween_property(_player_unit, "position", target_world, duration).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_LINEAR)

	for unit in _party_units:
		if unit == null or not is_instance_valid(unit):
			continue
		iso_grid.set_unit_on_cell(unit.grid_pos, null)

	var follower_tweens: Dictionary = {}
	var follower_targets: Dictionary = {}

	while _current_tween != null and is_instance_valid(_current_tween) and _current_tween.is_running():
		if _camp_move_interrupted:
			_kill_active_move_tweens()
			break
		_update_dynamic_follower_motion(follower_tweens, follower_targets, leader_target_cell)
		await get_tree().process_frame

	if _camp_move_interrupted:
		_snap_party_units_to_visual_cells()
	else:
		_player_unit.grid_pos = leader_target_cell
		_player_unit.elevation_level = iso_grid.get_cell_height(leader_target_cell)
		_player_unit.position = final_pixel
		_player_unit.z_as_relative = false
		_player_unit.z_index = GridDepth.unit(leader_target_cell, _player_unit.elevation_level)
		var settle_frames := 0
		while settle_frames < 18:
			_update_dynamic_follower_motion(follower_tweens, follower_targets, leader_target_cell)
			if not _has_running_follower_tweens(follower_tweens):
				break
			settle_frames += 1
			await get_tree().process_frame
		_snap_party_units_to_visual_cells(false)

	_kill_active_move_tweens()
	_moving = false
	_current_tween = null

	# 有待處理的重定向目標：立即開始新段移動
	if _camp_move_interrupted and _pending_move_cell != Vector2i(-1, -1):
		_camp_move_interrupted = false
		# 以視覺像素位置校正 grid_pos，避免路徑從舊格起算導致穿牆
		_correct_grid_pos_to_visual()
		var redir_pos := _pending_move_world_pos
		var redir_cell := _pending_move_cell
		_pending_move_cell = Vector2i(-1, -1)
		_start_move_to(redir_pos, redir_cell)
		return

	_camp_move_interrupted = false
	_focus_camera_on_player(0.12)
	_draw_exit_highlight()
	_draw_facility_highlight()
	_refresh_exit_prompt()

## 以角色當前視覺像素位置為準，將 grid_pos 校正到最近可通行格並更新佔位。
## 目的：中斷移動後，grid_pos 可能落後於角色實際位置，若不校正，
## 下一段路徑會從舊格起算，導致首段 tween 直線穿過障礙物。
func _correct_grid_pos_to_visual() -> void:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	var best_cell: Vector2i = _player_unit.grid_pos
	var best_dist: float = INF
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			var candidate: Vector2i = _player_unit.grid_pos + Vector2i(dx, dy)
			if not iso_grid.is_valid_cell(candidate):
				continue
			if iso_grid.obstacle_cells.has(candidate):
				continue
			if iso_grid._is_cell_walk_blocked_by_terrain(candidate, false):
				continue
			var d: float = _player_unit.position.distance_to(iso_grid.cell_to_world(candidate))
			if d < best_dist:
				best_dist = d
				best_cell = candidate
	if best_cell != _player_unit.grid_pos:
		iso_grid.set_unit_on_cell(_player_unit.grid_pos, null)
		_player_unit.grid_pos = best_cell
		iso_grid.set_unit_on_cell(best_cell, _player_unit)

func _refresh_exit_prompt() -> void:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	if _is_exit_cell(_player_unit.grid_pos):
		_hint_label.text = "你站在紮營出口。可選擇收夕紮營返回大地圖。"
		_exit_panel.visible = true
		_facility_panel.visible = false
		return

	if _facility_cells.has(_player_unit.grid_pos):
		var facility: Dictionary = _facility_cells[_player_unit.grid_pos]
		_hint_label.text = "你抵達設施：%s" % String(facility.get("title", "未知設施"))
		_open_facility_panel(facility)
		_exit_panel.visible = false
	else:
		_hint_label.text = "點擊地面可自由移動。走到北門或東門出口可離開營地。"
		_exit_panel.visible = false
		_facility_panel.visible = false

func _is_exit_cell(cell: Vector2i) -> bool:
	return _exit_cells.has(cell)

func _draw_exit_highlight() -> void:
	var exit_cells: Array = []
	for cell in _exit_cells.keys():
		exit_cells.append(cell)
	if not exit_cells.is_empty():
		iso_grid.highlight_cells(exit_cells, Color(0.28, 0.92, 0.74, 0.35))

func _draw_facility_highlight() -> void:
	var cells: Array = []
	for cell in _facility_cells.keys():
		cells.append(cell)
	if not cells.is_empty():
		iso_grid.highlight_cells(cells, Color(0.95, 0.82, 0.28, 0.32))

func _show_member_info(unit) -> void:
	if unit == null or not is_instance_valid(unit) or unit.data == null:
		return
	_member_focus_unit = unit
	_member_name_label.text = unit.data.get_display_name()
	_member_detail_label.text = "職業：%s\nHP：%d/%d\nAP：%d/%d\n說明：隊員目前在營地待命，可於後續擴充整備與對話互動。" % [
		String(unit.data.class_id),
		int(unit.current_hp),
		int(unit.data.get_effective_max_hp()),
		int(unit.current_ap),
		int(unit.data.max_ap),
	]
	_member_set_leader_btn.disabled = unit == _player_unit
	if unit == _player_unit:
		_member_set_leader_btn.text = "目前主控角色"
	else:
		_member_set_leader_btn.text = "設為主控角色"
	_member_panel.visible = true

func _set_member_as_controlled() -> void:
	if _member_focus_unit == null or not is_instance_valid(_member_focus_unit):
		return
	if _player_unit != null and is_instance_valid(_player_unit) and _player_unit.has_method("set_selected"):
		_player_unit.set_selected(false)
	_player_unit = _member_focus_unit
	if _player_unit.has_method("set_selected"):
		_player_unit.set_selected(true)
	_hint_label.text = "已切換主控角色：%s" % _player_unit.data.get_display_name()
	_focus_camera_on_player(0.15)
	_update_party_followers()
	_show_member_info(_player_unit)

func _open_facility_panel(facility: Dictionary) -> void:
	_facility_title_label.text = String(facility.get("title", "設施"))
	_facility_desc_label.text = String(facility.get("desc", ""))
	_facility_action_primary_btn.text = String(facility.get("primary", "確認"))
	_facility_action_secondary_btn.text = String(facility.get("secondary", "取消"))
	_facility_panel.set_meta("facility_id", String(facility.get("id", "")))
	_facility_panel.visible = true

func _on_facility_primary_action() -> void:
	if _facility_panel == null:
		return
	var facility_id := String(_facility_panel.get_meta("facility_id", ""))
	match facility_id:
		"campfire":
			_rest_party()
		"supply_tent":
			_run_equipment_validation_report()
		"tactical_board":
			_hint_label.text = "戰術板：下一步目標是離開營地前往大地圖節點探索。"
		_:
			_hint_label.text = "此設施尚未定義。"

func _on_facility_secondary_action() -> void:
	var facility_id := String(_facility_panel.get_meta("facility_id", ""))
	if facility_id == "supply_tent":
		_seed_test_equipment_setup()
		return
	_facility_panel.visible = false

func _rest_party() -> void:
	for unit in _party_units:
		if unit == null or not is_instance_valid(unit) or unit.data == null:
			continue
		var old_hp: int = unit.current_hp
		var old_ap: int = unit.current_ap
		unit.current_hp = unit.data.get_effective_max_hp()
		unit.current_ap = unit.data.max_ap
		EventBus.unit_hp_changed.emit(unit, old_hp, unit.current_hp)
		EventBus.unit_ap_changed.emit(unit, old_ap, unit.current_ap)
		if unit.has_method("_update_health_bar"):
			unit._update_health_bar()
		if unit.has_method("_update_ap_label"):
			unit._update_ap_label()
		if unit.has_method("show_status_text"):
			unit.show_status_text("已休整", Color(0.48, 0.92, 0.62, 1.0))
	_hint_label.text = "營火休整完成：全隊 HP/AP 已恢復。"

func _run_equipment_validation_report() -> void:
	var lines: PackedStringArray = []
	var pass_count := 0
	var fail_count := 0

	for unit in _party_units:
		if unit == null or not is_instance_valid(unit) or unit.data == null:
			continue
		var report: Dictionary = EquipmentValidatorScript.validate_unit(unit.data)
		var unit_name := String(report.get("unit_name", "Unknown"))
		var issues: PackedStringArray = report.get("issues", PackedStringArray())
		var warnings: PackedStringArray = report.get("warnings", PackedStringArray())

		if issues.is_empty():
			pass_count += 1
			lines.append("[PASS] %s" % unit_name)
		else:
			fail_count += 1
			lines.append("[FAIL] %s" % unit_name)
			for issue in issues:
				lines.append("  - %s" % issue)

		for warning in warnings:
			lines.append("  * warning: %s" % warning)

	if lines.is_empty():
		lines.append("沒有可驗證的隊員資料。")

	var summary := "裝備驗證完成：PASS %d / FAIL %d" % [pass_count, fail_count]
	_hint_label.text = summary
	_facility_desc_label.text = "%s\n\n%s" % [
		summary,
		"\n".join(lines),
	]

func _seed_test_equipment_setup() -> void:
	for unit in _party_units:
		if unit == null or not is_instance_valid(unit) or unit.data == null:
			continue
		if unit.data.inventory == null:
			unit.data.inventory = Inventory.new()
		var inv: Inventory = unit.data.inventory

		# Base items for validation demo.
		for item_id in [
			"iron_helm",
			"sage_hood",
			"rogue_mask",
			"leather_armor",
			"chainmail",
			"mages_robe",
			"war_gauntlets",
			"rogue_gloves",
			"pilgrim_gloves",
			"iron_greaves",
			"swift_boots",
			"field_boots",
			"kite_shield",
			"spellbook",
			"parrying_dagger",
			"iron_sword",
			"storm_bow",
			"fire_staff",
			"prayer_beads",
			"focus_charm",
			"bronze_ring",
			"silver_ring",
			"pathfinder_cloak",
			"warded_cloak",
		]:
			inv.add_item(item_id)

		# Assign by role using the new 10-slot layout.
		var unit_id := String(unit.get_meta("camp_unit_id", ""))
		match unit_id:
			"player_eir":
				inv.force_equip("iron_helm", EquipmentData.EquipType.HEAD)
				inv.force_equip("chainmail", EquipmentData.EquipType.BODY)
				inv.force_equip("war_gauntlets", EquipmentData.EquipType.HANDS)
				inv.force_equip("iron_greaves", EquipmentData.EquipType.FEET)
				inv.force_equip("kite_shield", EquipmentData.EquipType.LEFT_HAND)
				inv.force_equip("iron_sword", EquipmentData.EquipType.RIGHT_HAND)
				inv.force_equip("bronze_ring", EquipmentData.EquipType.RING_1)
				inv.force_equip("silver_ring", EquipmentData.EquipType.RING_2)
				inv.force_equip("warded_cloak", EquipmentData.EquipType.CLOAK)
			"player_lena":
				inv.force_equip("sage_hood", EquipmentData.EquipType.HEAD)
				inv.force_equip("mages_robe", EquipmentData.EquipType.BODY)
				inv.force_equip("pilgrim_gloves", EquipmentData.EquipType.HANDS)
				inv.force_equip("field_boots", EquipmentData.EquipType.FEET)
				inv.force_equip("spellbook", EquipmentData.EquipType.LEFT_HAND)
				inv.force_equip("fire_staff", EquipmentData.EquipType.RIGHT_HAND)
				inv.force_equip("focus_charm", EquipmentData.EquipType.NECKLACE)
				inv.force_equip("bronze_ring", EquipmentData.EquipType.RING_1)
				inv.force_equip("silver_ring", EquipmentData.EquipType.RING_2)
				inv.force_equip("warded_cloak", EquipmentData.EquipType.CLOAK)
			"player_sister_lyra":
				inv.force_equip("sage_hood", EquipmentData.EquipType.HEAD)
				inv.force_equip("mages_robe", EquipmentData.EquipType.BODY)
				inv.force_equip("pilgrim_gloves", EquipmentData.EquipType.HANDS)
				inv.force_equip("field_boots", EquipmentData.EquipType.FEET)
				inv.force_equip("spellbook", EquipmentData.EquipType.LEFT_HAND)
				inv.force_equip("fire_staff", EquipmentData.EquipType.RIGHT_HAND)
				inv.force_equip("prayer_beads", EquipmentData.EquipType.NECKLACE)
				inv.force_equip("bronze_ring", EquipmentData.EquipType.RING_1)
				inv.force_equip("silver_ring", EquipmentData.EquipType.RING_2)
				inv.force_equip("warded_cloak", EquipmentData.EquipType.CLOAK)
			"player_kade":
				inv.force_equip("rogue_mask", EquipmentData.EquipType.HEAD)
				inv.force_equip("leather_armor", EquipmentData.EquipType.BODY)
				inv.force_equip("rogue_gloves", EquipmentData.EquipType.HANDS)
				inv.force_equip("swift_boots", EquipmentData.EquipType.FEET)
				inv.force_equip("parrying_dagger", EquipmentData.EquipType.LEFT_HAND)
				inv.force_equip("storm_bow", EquipmentData.EquipType.RIGHT_HAND)
				inv.force_equip("focus_charm", EquipmentData.EquipType.NECKLACE)
				inv.force_equip("bronze_ring", EquipmentData.EquipType.RING_1)
				inv.force_equip("silver_ring", EquipmentData.EquipType.RING_2)
				inv.force_equip("pathfinder_cloak", EquipmentData.EquipType.CLOAK)

	_hint_label.text = "已套用測試裝備配置，請按『驗證全隊裝備』查看結果。"
	_facility_desc_label.text = "已寫入示範裝備配置（包含刻意不合法案例），可立即執行驗證。"

func _leave_camp() -> void:
	# 不強制返回固定節點，直接回到大地圖（世界地圖狀態已在紮營前儲存）
	if EventBus != null and EventBus.has_method("set_pending_world_map_entry_options"):
		EventBus.set_pending_world_map_entry_options({"clear_pending_combat": false})
	var err := get_tree().change_scene_to_file(WORLD_MAP_SCENE)
	if err != OK:
		push_error("CampScene: failed to change scene to %s (error %d)" % [WORLD_MAP_SCENE, err])

func _open_loadout_overlay() -> void:
	if _active_loadout_overlay != null and is_instance_valid(_active_loadout_overlay):
		return
	_active_loadout_overlay = PartyLoadoutOverlayScene.instantiate()
	_active_loadout_overlay.closed.connect(func() -> void:
		_active_loadout_overlay = null
	)
	get_tree().root.add_child(_active_loadout_overlay)
	_active_loadout_overlay.open_with_party(_unit_data_by_id)
