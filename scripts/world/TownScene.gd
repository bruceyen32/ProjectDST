## TownScene.gd
## 城鎮場景：玩家進入 "town" 類型節點時開啟。
## 使用等角網格（與 CampScene 相同的移動系統），玩家角色在城鎮中自由行走。
## 靠近 NPC 後點擊角色觸發服務面板；走到南門出口格點後可返回世界大地圖。

extends Node2D

@onready var EventBus: Node       = get_node("/root/EventBus")
@onready var iso_grid: IsoGrid    = $IsoGrid
@onready var input_handler: GridInputHandler = $GridInputHandler
@onready var units_layer: Node2D  = $UnitsLayer
@onready var camera: Camera2D     = $Camera2D

const UNIT_SCENE               := preload("res://scenes/units/BattleUnit.tscn")
const WorldNpcActorScript      = preload("res://scripts/world/WorldNpcActor.gd")
const WorldNpcCatalogScript    = preload("res://scripts/world/WorldNpcCatalog.gd")
const UnitDataCsvLoader         = preload("res://scripts/units/UnitDataCsvLoader.gd")
const LevelConfigRuntimeScript  = preload("res://scripts/battle/LevelConfigRuntime.gd")
const EquipmentValidatorScript  = preload("res://scripts/units/EquipmentValidator.gd")
const PartyLoadoutOverlayScene  = preload("res://scenes/ui/PartyLoadoutOverlay.tscn")
const CampPathfinderScript      = preload("res://scripts/world/CampPathfinder.gd")
const UNIT_DATA_CSV    := "res://resources/units/unit_data.csv"
const NPC_CATALOG_PATH := "res://resources/world/npcs/prototype_world_npcs.json"
const LEVEL_CONFIG_PATH := "res://resources/levels/town_frontier_level_20x20.tres"
const WORLD_MAP_SCENE  := "res://scenes/world/WorldMapScene.tscn"
const QUEST_ID_TOWN_SATCHEL := "quest_town_lost_satchel"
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

var _town_name: String = "城鎮"
var _unit_data_by_id: Dictionary = {}
var _level_config: LevelConfigData
var _party_units: Array = []
var _player_unit = null
var _moving: bool = false
var _current_tween: Tween = null
var _active_move_tweens: Array = []
var _town_move_interrupted: bool = false
var _pending_move_world_pos: Vector2 = Vector2.ZERO
var _pending_move_cell: Vector2i = Vector2i(-1, -1)
var _last_follow_move_dir: Vector2i = Vector2i(0, 1)
var _battle_mode: bool = false
var _battle_mode_btn: Button = null
var _exit_cells: Dictionary = {}
var _npc_cells: Dictionary = {}
var _npc_units: Dictionary = {}
var _npc_catalog: Dictionary = {}
var _pending_auto_npc_cell: Vector2i = Vector2i(-1, -1)

var _hint_label: Label
var _exit_panel: PanelContainer
var _member_panel: PanelContainer
var _member_name_label: Label
var _member_detail_label: Label
var _member_focus_unit = null
var _member_set_leader_btn: Button
var _npc_panel: PanelContainer
var _npc_title_label: Label
var _npc_desc_label: Label
var _npc_action_primary_btn: Button
var _npc_action_secondary_btn: Button
var _active_loadout_overlay = null
var _guild_offer_pending: bool = false

func _ready() -> void:
	if EventBus != null and EventBus.has_method("consume_pending_location_entry_name"):
		var entry_name := EventBus.consume_pending_location_entry_name() as String
		if not entry_name.is_empty():
			_town_name = entry_name
	if EventBus != null and EventBus.has_method("ensure_quest_exists"):
		EventBus.ensure_quest_exists(QUEST_ID_TOWN_SATCHEL, "available", "offer")

	_unit_data_by_id = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	if _unit_data_by_id.is_empty():
		push_error("TownScene: failed to load unit data from %s" % UNIT_DATA_CSV)
		return

	_level_config = load(LEVEL_CONFIG_PATH) as LevelConfigData
	if _level_config == null:
		push_error("TownScene: failed to load level config: %s" % LEVEL_CONFIG_PATH)
		return

	if EventBus != null and EventBus.has_method("ensure_party_loadout_state"):
		EventBus.ensure_party_loadout_state(_unit_data_by_id)

	LevelConfigRuntimeScript.apply_to_grid(iso_grid, _level_config)
	iso_grid.draw_base_map()
	iso_grid.cursor_enabled = false
	input_handler.grid = iso_grid
	if camera.has_method("refresh_limits"):
		camera.refresh_limits()

	_setup_exit_cells()
	_load_npc_catalog()
	_setup_npc_cells()
	_spawn_party_units()
	_spawn_npc_units()
	_build_ui()
	_draw_exit_highlight()
	_draw_npc_highlight()
	_refresh_prompt()
	_focus_camera_on_player.call_deferred(0.0)

	EventBus.camp_world_clicked.connect(_on_town_world_clicked)
	EventBus.cell_clicked.connect(_on_cell_clicked_battle)
	EventBus.mouse_world_hovered.connect(_on_town_mouse_world_hovered)
	EventBus.action_cancelled.connect(_on_action_cancelled)
	if EventBus != null and EventBus.has_method("set_cursor_mode"):
		EventBus.set_cursor_mode("move")

func _exit_tree() -> void:
	if camera != null and camera.has_method("stop_follow"):
		camera.stop_follow()
	if EventBus != null and EventBus.has_method("set_cursor_mode"):
		EventBus.set_cursor_mode("default")

func _focus_camera_on_player(smooth_time: float = 0.0) -> void:
	if camera == null or _player_unit == null or not is_instance_valid(_player_unit):
		return
	if camera.has_method("focus_on_unit"):
		camera.focus_on_unit(_player_unit, smooth_time)
	elif camera is Camera2D:
		camera.position = _player_unit.global_position

func _is_follow_cell_walkable(cell: Vector2i) -> bool:
	if not iso_grid.is_valid_cell(cell):
		return false
	if iso_grid.obstacle_cells.has(cell):
		return false
	if iso_grid._is_cell_walk_blocked_by_terrain(cell, false):
		return false
	if _npc_cells.has(cell):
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
	for npc_cell in _npc_cells.keys():
		reserved[npc_cell] = true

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
	for npc_cell in _npc_cells.keys():
		reserved[npc_cell] = true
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
	for npc_cell in _npc_cells.keys():
		reserved[npc_cell] = true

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

# ──────────────────────────────────────────────────────────
#  格子與 NPC 設定
# ──────────────────────────────────────────────────────────

func _setup_exit_cells() -> void:
	_exit_cells.clear()
	# 南門出口：底行中央四格
	for x in [8, 9, 10, 11]:
		_exit_cells[Vector2i(x, 19)] = true

func _setup_npc_cells() -> void:
	_npc_cells.clear()
	var defs: Array[Dictionary] = []
	if not _npc_catalog.is_empty():
		defs = WorldNpcCatalogScript.get_town_npcs(_npc_catalog, EventBus, _unit_data_by_id)
	if defs.is_empty():
		_setup_npc_cells_fallback()
		return
	for entry in defs:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = entry
		var cell: Variant = row.get("cell", Vector2i(-1, -1))
		var data: Variant = row.get("data", {})
		if typeof(cell) == TYPE_VECTOR2I and typeof(data) == TYPE_DICTIONARY:
			_npc_cells[cell] = data

func _setup_npc_cells_fallback() -> void:
	_npc_cells[Vector2i(3, 5)] = {
		"id":      "innkeeper",
		"title":   "旅館老闆",
		"desc":    "旅館老闆面帶微笑：「今晚要在這裡休息嗎？讓全隊恢復體力與行動力。」",
		"primary": "入住休整",
		"secondary": "離開",
		"visual_team": 0,
	}
	_npc_cells[Vector2i(16, 5)] = {
		"id":      "merchant",
		"title":   "市場商人",
		"desc":    "商人展示貨架：「歡迎光臨！需要什麼補給品嗎？」（尚未實作購買功能）",
		"primary": "購買物資",
		"secondary": "離開",
		"visual_team": 0,
	}
	_npc_cells[Vector2i(3, 14)] = {
		"id":      "blacksmith",
		"title":   "鐵匠",
		"desc":    "鐵匠放下榔頭：「把裝備帶來，我替你們查驗一下狀況。」",
		"primary": "驗證裝備",
		"secondary": "離開",
		"visual_team": 0,
	}
	_npc_cells[Vector2i(16, 14)] = {
		"id":      "guild",
		"title":   "冒險者公會職員",
		"desc":    "公會職員翻閱手冊：「有任何任務需求，都可以在這裡登記。」（尚未實作）",
		"primary": "查看任務",
		"secondary": "離開",
		"visual_team": 0,
	}
	_npc_cells[Vector2i(10, 10)] = {
		"id":      "well",
		"title":   "廣場居民",
		"desc":    "廣場中央水井是居民的交流處。幾位路人在此閒聊休憩。",
		"primary": "休息片刻",
		"secondary": "繼續前進",
		"visual_team": 0,
	}

func _load_npc_catalog() -> void:
	var loaded := WorldNpcCatalogScript.load_catalog(NPC_CATALOG_PATH)
	if not bool(loaded.get("ok", false)):
		var errors: PackedStringArray = loaded.get("errors", PackedStringArray())
		for err in errors:
			push_warning(err)
		return
	_npc_catalog = loaded

func _spawn_npc_units() -> void:
	_clear_npc_units()
	for cell in _npc_cells.keys():
		var data: Dictionary = _npc_cells[cell]
		var npc := WorldNpcActorScript.new()
		npc.grid_pos = cell
		npc.elevation_level = iso_grid.get_cell_height(cell)
		npc.position = iso_grid.cell_to_world(cell)
		npc.z_as_relative = false
		npc.z_index = GridDepth.unit(cell, npc.elevation_level)
		npc.configure(data)
		units_layer.add_child(npc)
		iso_grid.set_unit_on_cell(cell, npc)
		_npc_units[cell] = npc

func _clear_npc_units() -> void:
	for cell in _npc_units.keys():
		iso_grid.set_unit_on_cell(cell, null)
		var unit = _npc_units[cell]
		if unit != null and is_instance_valid(unit):
			unit.queue_free()
	_npc_units.clear()

func _spawn_party_units() -> void:
	if _level_config == null or _level_config.player_spawns.is_empty():
		push_error("TownScene: no player spawn in level config")
		return

	_party_units.clear()
	for spawn in _level_config.player_spawns:
		if spawn == null:
			continue
		var unit_id := String(spawn.unit_id)
		if not _unit_data_by_id.has(unit_id):
			push_warning("TownScene: unit id not found, skip spawn: %s" % unit_id)
			continue
		var unit = UNIT_SCENE.instantiate()
		unit.data = _unit_data_by_id[unit_id]
		unit.grid_pos = spawn.cell
		unit.elevation_level = iso_grid.get_cell_height(spawn.cell)
		unit.position = iso_grid.cell_to_world(spawn.cell)
		unit.set_meta("town_unit_id", unit_id)
		units_layer.add_child(unit)
		iso_grid.set_unit_on_cell(spawn.cell, unit)
		_party_units.append(unit)

	for unit in _party_units:
		if String(unit.get_meta("town_unit_id", "")) == "player_eir":
			_player_unit = unit
			break

	if _player_unit == null and not _party_units.is_empty():
		_player_unit = _party_units[0]

	if _player_unit != null and _player_unit.has_method("set_selected"):
		_player_unit.set_selected(true)

# ──────────────────────────────────────────────────────────
#  UI 建構
# ──────────────────────────────────────────────────────────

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
	title.text = "🏘 %s" % _town_name
	title.add_theme_font_size_override("font_size", 24)
	layout.add_child(title)

	_hint_label = Label.new()
	_hint_label.text = "點擊地面可自由移動。走到南門出口可離開城鎮返回大地圖。"
	_hint_label.modulate = Color(0.86, 0.9, 0.97, 1.0)
	layout.add_child(_hint_label)

	var info_label := Label.new()
	info_label.text = "旅館（NW）、市場（NE）、鐵匠（SW）、公會（SE）──靠近後點擊 NPC 互動。"
	info_label.modulate = Color(0.76, 0.83, 0.92, 1.0)
	layout.add_child(info_label)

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

	# ── 出口面板 ──────────────────────────────────────────
	_exit_panel = PanelContainer.new()
	_exit_panel.visible = false
	layout.add_child(_exit_panel)

	var exit_content := VBoxContainer.new()
	exit_content.add_theme_constant_override("separation", 6)
	_exit_panel.add_child(exit_content)

	var exit_title := Label.new()
	exit_title.text = "你已到達城鎮南門"
	exit_title.add_theme_font_size_override("font_size", 18)
	exit_content.add_child(exit_title)

	var exit_desc := Label.new()
	exit_desc.text = "要離開城鎮，返回大地圖嗎？"
	exit_desc.modulate = Color(0.84, 0.88, 0.95, 1.0)
	exit_content.add_child(exit_desc)

	var exit_row := HBoxContainer.new()
	exit_row.add_theme_constant_override("separation", 8)
	exit_content.add_child(exit_row)

	var leave_btn := Button.new()
	leave_btn.text = "離開城鎮"
	leave_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leave_btn.pressed.connect(_leave_town)
	exit_row.add_child(leave_btn)

	var stay_btn := Button.new()
	stay_btn.text = "留在城鎮"
	stay_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stay_btn.pressed.connect(func() -> void:
		_exit_panel.visible = false
	)
	exit_row.add_child(stay_btn)

	# ── 隊員面板 ──────────────────────────────────────────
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

	# ── NPC 互動面板 ──────────────────────────────────────
	_npc_panel = PanelContainer.new()
	_npc_panel.visible = false
	layout.add_child(_npc_panel)

	var npc_content := VBoxContainer.new()
	npc_content.add_theme_constant_override("separation", 6)
	_npc_panel.add_child(npc_content)

	_npc_title_label = Label.new()
	_npc_title_label.add_theme_font_size_override("font_size", 18)
	npc_content.add_child(_npc_title_label)

	_npc_desc_label = Label.new()
	_npc_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	npc_content.add_child(_npc_desc_label)

	_npc_action_primary_btn = Button.new()
	_npc_action_primary_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_npc_action_primary_btn.pressed.connect(_on_npc_primary_action)
	npc_content.add_child(_npc_action_primary_btn)

	_npc_action_secondary_btn = Button.new()
	_npc_action_secondary_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_npc_action_secondary_btn.pressed.connect(_on_npc_secondary_action)
	npc_content.add_child(_npc_action_secondary_btn)

	var close_npc_btn := Button.new()
	close_npc_btn.text = "關閉"
	close_npc_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_npc_btn.pressed.connect(func() -> void:
		_npc_panel.visible = false
	)
	npc_content.add_child(close_npc_btn)

func _on_action_cancelled() -> void:
	if _exit_panel != null:
		_exit_panel.visible = false
	if _member_panel != null:
		_member_panel.visible = false
	if _npc_panel != null:
		_npc_panel.visible = false

# ──────────────────────────────────────────────────────────
#  戰鬥模式切換（測試用）
# ──────────────────────────────────────────────────────────

func _toggle_battle_mode() -> void:
	if _moving:
		return
	_battle_mode = not _battle_mode
	if _battle_mode:
		_snap_all_units_to_nearest_cell()
		iso_grid.cursor_enabled = true
		_battle_mode_btn.text = "[測試] 切回城鎮移動"
		_hint_label.text = "回合戰鬥移動模式：點擊格子移動角色。"
	else:
		iso_grid.cursor_enabled = false
		iso_grid._clear_cursor_highlight()
		_battle_mode_btn.text = "[測試] 切換回合移動"
		_hint_label.text = "點擊地面可自由移動。走到南門出口可離開城鎮。"
		if EventBus != null and EventBus.has_method("set_cursor_mode"):
			EventBus.set_cursor_mode("move")

func _snap_all_units_to_nearest_cell() -> void:
	for unit in _party_units:
		if unit == null or not is_instance_valid(unit):
			continue
		iso_grid.set_unit_on_cell(unit.grid_pos, null)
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

# ──────────────────────────────────────────────────────────
#  輸入事件處理
# ──────────────────────────────────────────────────────────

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
	_moving = false
	_draw_exit_highlight()
	_draw_npc_highlight()
	_refresh_prompt()

func _on_town_world_clicked(world_pos: Vector2, cell: Vector2i) -> void:
	if _battle_mode:
		return
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	if not iso_grid.is_valid_cell(cell):
		return
	var npc_cell := _find_npc_cell_by_world_pos(world_pos)
	if npc_cell != Vector2i(-1, -1):
		_handle_npc_clicked(npc_cell)
		return
	_pending_auto_npc_cell = Vector2i(-1, -1)
	if world_pos.distance_to(_player_unit.position) < 2.0:
		return
	var occupant = iso_grid.get_unit_on_cell(cell)
	if occupant != null and occupant != _player_unit:
		if _npc_cells.has(cell):
			_handle_npc_clicked(cell)
			return
		_show_member_info(occupant)
		return
	_member_panel.visible = false
	_npc_panel.visible = false

	if _moving:
		_pending_move_world_pos = world_pos
		_pending_move_cell = cell
		_town_move_interrupted = true
		return

	_start_move_to(world_pos, cell)

func _on_town_mouse_world_hovered(world_pos: Vector2, cell: Vector2i) -> void:
	if EventBus == null or not EventBus.has_method("set_cursor_mode"):
		return
	if _battle_mode:
		EventBus.set_cursor_mode("move")
		return
	if not iso_grid.is_valid_cell(cell):
		EventBus.set_cursor_mode("move")
		return
	var npc_cell := _find_npc_cell_by_world_pos(world_pos)
	if npc_cell != Vector2i(-1, -1):
		EventBus.set_cursor_mode("dialogue")
	else:
		EventBus.set_cursor_mode("move")

func _find_npc_cell_by_world_pos(world_pos: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_dist := INF
	for npc_cell in _npc_units.keys():
		var actor = _npc_units[npc_cell]
		if actor == null or not is_instance_valid(actor):
			continue
		var hit := false
		if actor.has_method("hit_test_world_point"):
			hit = bool(actor.hit_test_world_point(world_pos, 2.0))
		else:
			hit = actor.position.distance_to(world_pos) <= 14.0
		if not hit:
			continue
		var d: float = actor.position.distance_squared_to(world_pos)
		if d < best_dist:
			best = npc_cell
			best_dist = d
	return best

func _is_cell_adjacent_or_same(a: Vector2i, b: Vector2i) -> bool:
	return maxi(abs(a.x - b.x), abs(a.y - b.y)) <= 1

func _find_npc_approach_cell(npc_cell: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_dist := INF
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var c := npc_cell + Vector2i(dx, dy)
			if not iso_grid.is_valid_cell(c):
				continue
			if not iso_grid.is_walkable(c):
				continue
			var dist := float(c.distance_squared_to(_player_unit.grid_pos))
			if dist < best_dist:
				best = c
				best_dist = dist
	return best

func _handle_npc_clicked(npc_cell: Vector2i) -> void:
	if not _npc_cells.has(npc_cell):
		return
	var npc: Dictionary = _npc_cells[npc_cell]
	if _is_cell_adjacent_or_same(_player_unit.grid_pos, npc_cell):
		_pending_auto_npc_cell = Vector2i(-1, -1)
		_hint_label.text = "你靠近了：%s" % String(npc.get("title", "NPC"))
		_open_npc_panel(npc, npc_cell)
		return
	_pending_auto_npc_cell = npc_cell
	if _moving:
		_pending_move_world_pos = iso_grid.cell_to_world(npc_cell)
		_pending_move_cell = npc_cell
		_town_move_interrupted = true
		return
	var approach := _find_npc_approach_cell(npc_cell)
	if approach == Vector2i(-1, -1):
		_hint_label.text = "無法靠近此 NPC。"
		return
	_start_move_to(iso_grid.cell_to_world(approach), approach)

func _start_move_to(world_pos: Vector2, cell: Vector2i) -> void:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	if cell == _player_unit.grid_pos:
		await _move_player_smooth([cell], world_pos)
		return
	var waypoints := CampPathfinderScript.find_smooth_waypoints(iso_grid, _player_unit.grid_pos, cell, _player_unit)
	if waypoints.is_empty():
		return
	await _move_player_smooth(waypoints, world_pos)

func _move_player_smooth(waypoints: Array[Vector2i], final_pixel: Vector2) -> void:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	_moving = true
	_town_move_interrupted = false
	_current_tween = null
	_kill_active_move_tweens()
	_exit_panel.visible = false
	_member_panel.visible = false
	_npc_panel.visible = false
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
		if _town_move_interrupted:
			_kill_active_move_tweens()
			break
		_update_dynamic_follower_motion(follower_tweens, follower_targets, leader_target_cell)
		await get_tree().process_frame

	if _town_move_interrupted:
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

	if _town_move_interrupted and _pending_move_cell != Vector2i(-1, -1):
		_town_move_interrupted = false
		_correct_grid_pos_to_visual()
		var redir_pos := _pending_move_world_pos
		var redir_cell := _pending_move_cell
		_pending_move_cell = Vector2i(-1, -1)
		if _npc_cells.has(redir_cell):
			_handle_npc_clicked(redir_cell)
		else:
			_start_move_to(redir_pos, redir_cell)
		return

	if _try_auto_open_pending_npc_dialogue():
		_draw_exit_highlight()
		_draw_npc_highlight()
		return

	_town_move_interrupted = false
	_draw_exit_highlight()
	_draw_npc_highlight()
	_refresh_prompt()

func _try_auto_open_pending_npc_dialogue() -> bool:
	if _pending_auto_npc_cell == Vector2i(-1, -1):
		return false
	if not _npc_cells.has(_pending_auto_npc_cell):
		_pending_auto_npc_cell = Vector2i(-1, -1)
		return false
	if not _is_cell_adjacent_or_same(_player_unit.grid_pos, _pending_auto_npc_cell):
		return false
	var source_cell := _pending_auto_npc_cell
	var npc: Dictionary = _npc_cells[source_cell]
	_pending_auto_npc_cell = Vector2i(-1, -1)
	_hint_label.text = "你靠近了：%s" % String(npc.get("title", "NPC"))
	_open_npc_panel(npc, source_cell)
	return true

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

func _refresh_prompt() -> void:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	if _is_exit_cell(_player_unit.grid_pos):
		_hint_label.text = "你站在城鎮南門出口。可選擇離開城鎮返回大地圖。"
		_exit_panel.visible = true
		_npc_panel.visible = false
		return
	for cell in _npc_cells.keys():
		if _is_cell_adjacent_or_same(_player_unit.grid_pos, cell):
			var npc: Dictionary = _npc_cells[cell]
			_hint_label.text = "附近有 %s，點擊 NPC 可互動。" % String(npc.get("title", "NPC"))
			_exit_panel.visible = false
			return
	_hint_label.text = "點擊地面可自由移動。走到南門出口可離開城鎮。"
	_exit_panel.visible = false
	_npc_panel.visible = false

func _is_exit_cell(cell: Vector2i) -> bool:
	return _exit_cells.has(cell)

func _draw_exit_highlight() -> void:
	var exit_cells: Array = []
	for cell in _exit_cells.keys():
		exit_cells.append(cell)
	if not exit_cells.is_empty():
		iso_grid.highlight_cells(exit_cells, Color(0.28, 0.92, 0.74, 0.35))

func _draw_npc_highlight() -> void:
	var cells: Array = []
	for cell in _npc_cells.keys():
		cells.append(cell)
	if not cells.is_empty():
		iso_grid.highlight_cells(cells, Color(0.95, 0.82, 0.28, 0.32))

# ──────────────────────────────────────────────────────────
#  NPC 互動
# ──────────────────────────────────────────────────────────

func _open_npc_panel(npc: Dictionary, source_cell: Vector2i = Vector2i(-1, -1)) -> void:
	_npc_title_label.text = String(npc.get("title", "NPC"))
	_npc_desc_label.text = String(npc.get("desc", ""))
	_npc_action_primary_btn.text = String(npc.get("primary", "確認"))
	_npc_action_secondary_btn.text = String(npc.get("secondary", "離開"))
	_npc_panel.set_meta("npc_id", String(npc.get("id", "")))
	_npc_panel.set_meta("npc_cell", [source_cell.x, source_cell.y])
	if String(npc.get("id", "")) == "guild":
		_refresh_guild_panel()
	_npc_panel.visible = true

func _on_npc_primary_action() -> void:
	if _npc_panel == null:
		return
	var npc_id := String(_npc_panel.get_meta("npc_id", ""))
	match npc_id:
		"innkeeper":
			_rest_party()
		"blacksmith":
			_run_equipment_check()
		"merchant":
			_hint_label.text = "市場尚未開業，請稍後再試。"
		"guild":
			_on_guild_primary_action()
		"well":
			_hint_label.text = "隊伍在廣場短暫休憩，稍微恢復了精神。"
		_:
			_hint_label.text = "此 NPC 尚未定義互動。"

func _on_npc_secondary_action() -> void:
	if _npc_panel == null:
		return
	var npc_id := String(_npc_panel.get_meta("npc_id", ""))
	if npc_id == "guild" and _guild_offer_pending:
		_guild_offer_pending = false
		_refresh_guild_panel()
		_hint_label.text = "你暫時沒有接下這份委託。"
		return
	_npc_panel.visible = false

func _on_guild_primary_action() -> void:
	if EventBus == null:
		return
	var state := "unknown"
	var stage := ""
	if EventBus.has_method("get_quest_state"):
		var row: Dictionary = EventBus.get_quest_state(QUEST_ID_TOWN_SATCHEL)
		if not row.is_empty():
			state = String(row.get("state", "unknown"))
			stage = String(row.get("stage", ""))

	if state == "available":
		if not _guild_offer_pending:
			_guild_offer_pending = true
			_refresh_guild_panel()
			return
		if EventBus.has_method("set_quest_state"):
			EventBus.set_quest_state(QUEST_ID_TOWN_SATCHEL, "active")
		if EventBus.has_method("set_quest_stage"):
			EventBus.set_quest_stage(QUEST_ID_TOWN_SATCHEL, "go_watchtower")
		_guild_offer_pending = false
		_refresh_guild_panel()
		_hint_label.text = "已接受任務：請前往殘破瞭望塔打聽失落皮袋的下落。"
		return

	if state == "active" and stage == "return_to_town":
		if EventBus.has_method("set_quest_state"):
			EventBus.set_quest_state(QUEST_ID_TOWN_SATCHEL, "completed")
		if EventBus.has_method("set_quest_stage"):
			EventBus.set_quest_stage(QUEST_ID_TOWN_SATCHEL, "reported")
		_hint_label.text = "任務完成：公會已登記回報，並提供後續線索。"
		_refresh_guild_panel()
		return

	if state == "active":
		_hint_label.text = "目前任務進行中，先完成目標再回來回報。"
		_refresh_guild_panel()
		return

	if state == "completed":
		_hint_label.text = "公會：你已完成這份委託，後續主線將在下一章節接續。"
		_refresh_guild_panel()
		return

	_hint_label.text = "公會尚未整理好可提供的委託。"

func _refresh_guild_panel() -> void:
	if _npc_panel == null:
		return
	var npc_id := String(_npc_panel.get_meta("npc_id", ""))
	if npc_id != "guild":
		return

	var state := "unknown"
	var stage := ""
	if EventBus != null and EventBus.has_method("get_quest_state"):
		var row: Dictionary = EventBus.get_quest_state(QUEST_ID_TOWN_SATCHEL)
		if not row.is_empty():
			state = String(row.get("state", "unknown"))
			stage = String(row.get("stage", ""))

	_npc_title_label.text = "冒險者公會"
	if state == "available":
		if _guild_offer_pending:
			_npc_desc_label.text = "公會職員：\"商隊遺失了一個文件皮袋。最後消息在殘破瞭望塔附近，願意接下嗎？\""
			_npc_action_primary_btn.text = "接受委託"
			_npc_action_secondary_btn.text = "婉拒"
		else:
			_npc_desc_label.text = "公會職員翻閱手冊：\"目前有一份邊境委託，可先聽任務簡報。\""
			_npc_action_primary_btn.text = "查看委託"
			_npc_action_secondary_btn.text = "離開"
		return

	if state == "active":
		_npc_action_secondary_btn.text = "離開"
		if stage == "go_watchtower":
			_npc_desc_label.text = "任務目標：前往殘破瞭望塔蒐集線索。"
			_npc_action_primary_btn.text = "知道了"
		elif stage == "go_ruins":
			_npc_desc_label.text = "任務目標更新：線索指向沉陷遺跡，請前往回收皮袋。"
			_npc_action_primary_btn.text = "知道了"
		elif stage == "return_to_town":
			_npc_desc_label.text = "你已回收皮袋。回報後將解鎖後續劇情線索。"
			_npc_action_primary_btn.text = "回報任務"
		else:
			_npc_desc_label.text = "任務進行中，請依指示繼續探索。"
			_npc_action_primary_btn.text = "知道了"
		return

	if state == "completed":
		_npc_desc_label.text = "公會職員：\"你找回的皮袋內有關於舊遺跡封印的紀錄，我們會儘快整理下一步委託。\""
		_npc_action_primary_btn.text = "結束對話"
		_npc_action_secondary_btn.text = "離開"
		return

	_npc_desc_label.text = "公會目前沒有可接取的任務。"
	_npc_action_primary_btn.text = "確認"
	_npc_action_secondary_btn.text = "離開"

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
	_hint_label.text = "旅館休整完成：全隊 HP/AP 已恢復。"

func _run_equipment_check() -> void:
	var lines: PackedStringArray = []
	var pass_count := 0
	var fail_count := 0
	for unit in _party_units:
		if unit == null or not is_instance_valid(unit) or unit.data == null:
			continue
		var report: Dictionary = EquipmentValidatorScript.validate_unit(unit.data)
		var unit_name := String(report.get("unit_name", "Unknown"))
		var issues: PackedStringArray = report.get("issues", PackedStringArray())
		if issues.is_empty():
			pass_count += 1
			lines.append("[PASS] %s" % unit_name)
		else:
			fail_count += 1
			lines.append("[FAIL] %s" % unit_name)
			for issue in issues:
				lines.append("  - %s" % issue)
	if lines.is_empty():
		lines.append("沒有可驗證的隊員資料。")
	var summary := "裝備驗證：PASS %d / FAIL %d" % [pass_count, fail_count]
	_hint_label.text = summary
	if _npc_desc_label != null:
		_npc_desc_label.text = "%s\n\n%s" % [summary, "\n".join(lines)]

# ──────────────────────────────────────────────────────────
#  隊員面板
# ──────────────────────────────────────────────────────────

func _show_member_info(unit) -> void:
	if unit == null or not is_instance_valid(unit) or unit.data == null:
		return
	_member_focus_unit = unit
	_member_name_label.text = unit.data.get_display_name()
	_member_detail_label.text = "職業：%s\nHP：%d/%d\nAP：%d/%d\n說明：隊員目前在城鎮中，可自由走動或切換主控。" % [
		String(unit.data.class_id),
		int(unit.current_hp),
		int(unit.data.get_effective_max_hp()),
		int(unit.current_ap),
		int(unit.data.max_ap),
	]
	_member_set_leader_btn.disabled = unit == _player_unit
	_member_set_leader_btn.text = "目前主控角色" if unit == _player_unit else "設為主控角色"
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
	_update_party_followers()
	_show_member_info(_player_unit)

# ──────────────────────────────────────────────────────────
#  裝備配裝 Overlay
# ──────────────────────────────────────────────────────────

func _open_loadout_overlay() -> void:
	if _active_loadout_overlay != null and is_instance_valid(_active_loadout_overlay):
		return
	_active_loadout_overlay = PartyLoadoutOverlayScene.instantiate()
	_active_loadout_overlay.closed.connect(func() -> void:
		_active_loadout_overlay = null
	)
	get_tree().root.add_child(_active_loadout_overlay)
	_active_loadout_overlay.open_with_party(_unit_data_by_id)

# ──────────────────────────────────────────────────────────
#  離開城鎮
# ──────────────────────────────────────────────────────────

func _leave_town() -> void:
	if EventBus != null and EventBus.has_method("set_pending_world_map_entry_options"):
		EventBus.set_pending_world_map_entry_options({"clear_pending_combat": false})
	var err := get_tree().change_scene_to_file(WORLD_MAP_SCENE)
	if err != OK:
		push_error("TownScene: failed to change scene to %s (error %d)" % [WORLD_MAP_SCENE, err])
