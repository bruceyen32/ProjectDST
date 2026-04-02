class_name BaseAreaScene
extends Node2D

@onready var EventBus: Node = get_node_or_null("/root/EventBus")
@onready var iso_grid: IsoGrid = $IsoGrid
@onready var input_handler: GridInputHandler = $GridInputHandler
@onready var units_layer: Node2D = $UnitsLayer
@onready var camera: Camera2D = $Camera2D

const UNIT_SCENE := preload("res://scenes/units/BattleUnit.tscn")
const UnitDataCsvLoader = preload("res://scripts/units/UnitDataCsvLoader.gd")
const LevelConfigRuntimeScript = preload("res://scripts/battle/LevelConfigRuntime.gd")
const CampPathfinderScript = preload("res://scripts/world/CampPathfinder.gd")
const PartyLoadoutOverlayScene = preload("res://scenes/ui/PartyLoadoutOverlay.tscn")

const UNIT_DATA_CSV := "res://resources/units/unit_data.csv"
const NPC_CATALOG_PATH := "res://resources/world/npcs/prototype_world_npcs.json"
const WORLD_MAP_SCENE := "res://scenes/world/WorldMapScene.tscn"
const BATTLE_SCENE_PATH := "res://scenes/battle/AreaNodeEncounterBattleScene.tscn"
const CACHE_RADIUS := 6

var _area_name: String = "區域"
var _unit_data_by_id: Dictionary = {}
var _level_config: LevelConfigData
var _party_units: Array = []
var _player_unit = null
var _entry_cell: Vector2i = Vector2i(-1, -1)
var _moving: bool = false
var _current_tween: Tween = null
var _move_interrupted: bool = false
var _pending_move_world_pos: Vector2 = Vector2.ZERO
var _pending_move_cell: Vector2i = Vector2i(-1, -1)
var _exit_cells: Dictionary = {}
var _npc_cells: Dictionary = {}
var _npc_units: Dictionary = {}
var _encounter_cells: Dictionary = {}
var _resolved_encounters: Dictionary = {}
var _npc_catalog: Dictionary = {}
var _pending_auto_npc_cell: Vector2i = Vector2i(-1, -1)
var _pending_auto_enemy_cell: Vector2i = Vector2i(-1, -1)
var _triggered_aggro_enemy_cell: Vector2i = Vector2i(-1, -1)
var _enemy_cells: Dictionary = {}
var _enemy_units: Dictionary = {}

var _hint_label: Label
var _exit_panel: PanelContainer
var _npc_panel: PanelContainer
var _panel_title_label: Label
var _panel_desc_label: Label
var _panel_primary_btn: Button
var _panel_secondary_btn: Button
var _active_loadout_overlay = null

func _get_area_node_id() -> String:
	return "area"

func _get_area_scene_path() -> String:
	return "res://scenes/world/ForestAreaScene.tscn"

func _get_level_config_path() -> String:
	return "res://resources/levels/forest_area_level_24x24.tres"

func _get_default_area_name() -> String:
	return "區域"

func _get_npc_definitions(center_x: int, base_y: int) -> Array[Dictionary]:
	return [
		{
			"cell": Vector2i(center_x - 3, base_y),
			"data": {
				"id": "scout",
				"title": "斥候",
				"desc": "斥候回報：前方地形複雜，留意視線死角。",
				"primary": "詢問近況",
				"secondary": "離開",
			},
		},
	]

func _get_encounter_definitions(center_x: int, center_y: int) -> Array[Dictionary]:
	return [
		{
			"cell": Vector2i(center_x, center_y - 2),
			"data": {
				"id": "%s_encounter_01" % _get_area_node_id(),
				"title": "異常痕跡",
				"desc": "地上散落著可疑痕跡，可能有敵對目標接近。",
				"primary": "調查（觸發戰鬥）",
				"secondary": "稍後再來",
			},
		},
	]

func _get_enemy_unit_ids_for_encounter(_encounter_id: String) -> Array[String]:
	return ["enemy_warrior", "enemy_archer_fast", "enemy_archer_scout"]

func _ready() -> void:
	_area_name = _get_default_area_name()
	if EventBus != null and EventBus.has_method("consume_pending_location_entry_name"):
		var entry_name: String = String(EventBus.consume_pending_location_entry_name())
		if entry_name.strip_edges() != "":
			_area_name = entry_name

	_unit_data_by_id = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	if _unit_data_by_id.is_empty():
		push_error("BaseAreaScene: failed to load unit data from %s" % UNIT_DATA_CSV)
		return

	_level_config = load(_get_level_config_path()) as LevelConfigData
	if _level_config == null:
		push_error("BaseAreaScene: failed to load level config: %s" % _get_level_config_path())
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
	_setup_encounter_cells()
	_spawn_party_units()
	_spawn_npc_units()
	_consume_area_entry_options()
	_setup_enemy_cells()
	_spawn_enemy_units()
	_build_ui()
	_draw_exit_highlight()
	_draw_npc_highlight()
	_draw_encounter_highlight()
	_draw_enemy_highlight()
	_refresh_prompt()
	_check_initial_aggro()
	_focus_camera_on_player.call_deferred(0.0)

	EventBus.camp_world_clicked.connect(_on_area_world_clicked)
	EventBus.mouse_world_hovered.connect(_on_area_mouse_world_hovered)
	EventBus.action_cancelled.connect(_on_action_cancelled)
	if EventBus != null and EventBus.has_method("set_cursor_mode"):
		EventBus.set_cursor_mode("move")

func _exit_tree() -> void:
	if EventBus != null and EventBus.has_method("set_cursor_mode"):
		EventBus.set_cursor_mode("default")

func _setup_exit_cells() -> void:
	_exit_cells.clear()
	var center_x: int = int(iso_grid.map_width * 0.5)
	var last_y: int = maxi(0, iso_grid.map_height - 1)
	for x in range(center_x - 1, center_x + 3):
		if x >= 0 and x < iso_grid.map_width:
			_exit_cells[Vector2i(x, last_y)] = true

func _setup_npc_cells() -> void:
	_npc_cells.clear()
	var defs: Array[Dictionary] = []
	if not _npc_catalog.is_empty():
		var catalog_script = load("res://scripts/world/WorldNpcCatalog.gd")
		if catalog_script != null:
			defs = catalog_script.get_area_npcs(_npc_catalog, _get_area_node_id(), EventBus, _unit_data_by_id)
	if defs.is_empty():
		var center_x: int = int(iso_grid.map_width * 0.5)
		var base_y: int = clampi(iso_grid.map_height - 10, 4, iso_grid.map_height - 1)
		defs = _get_npc_definitions(center_x, base_y)
	for entry in defs:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = entry
		var cell: Variant = row.get("cell", Vector2i(-1, -1))
		var data: Variant = row.get("data", {})
		if typeof(cell) == TYPE_VECTOR2I and typeof(data) == TYPE_DICTIONARY:
			_npc_cells[cell] = data

func _load_npc_catalog() -> void:
	var catalog_script = load("res://scripts/world/WorldNpcCatalog.gd")
	if catalog_script == null:
		push_warning("BaseAreaScene: failed to load npc catalog script")
		return
	var loaded: Dictionary = catalog_script.load_catalog(NPC_CATALOG_PATH)
	if not bool(loaded.get("ok", false)):
		var errors: PackedStringArray = loaded.get("errors", PackedStringArray())
		for err in errors:
			push_warning(err)
		return
	_npc_catalog = loaded

func _spawn_npc_units() -> void:
	_clear_npc_units()
	var actor_script = load("res://scripts/world/WorldNpcActor.gd")
	if actor_script == null:
		push_warning("BaseAreaScene: failed to load npc actor script")
		return
	for cell in _npc_cells.keys():
		var data: Dictionary = _npc_cells[cell]
		var npc = actor_script.new()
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

func _setup_encounter_cells() -> void:
	_encounter_cells.clear()
	var center_x: int = int(iso_grid.map_width * 0.5)
	var center_y: int = int(iso_grid.map_height * 0.5)
	for entry in _get_encounter_definitions(center_x, center_y):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = entry
		var cell: Variant = row.get("cell", Vector2i(-1, -1))
		var data: Variant = row.get("data", {})
		if typeof(cell) == TYPE_VECTOR2I and typeof(data) == TYPE_DICTIONARY:
			_encounter_cells[cell] = data

func _spawn_party_units() -> void:
	if _level_config == null or _level_config.player_spawns.is_empty():
		push_error("BaseAreaScene: no player spawn in level config")
		return

	_party_units.clear()
	for spawn in _level_config.player_spawns:
		if spawn == null:
			continue
		var unit_id := String(spawn.unit_id)
		if not _unit_data_by_id.has(unit_id):
			continue
		var unit = UNIT_SCENE.instantiate()
		unit.data = _unit_data_by_id[unit_id]
		unit.grid_pos = spawn.cell
		unit.elevation_level = iso_grid.get_cell_height(spawn.cell)
		unit.position = iso_grid.cell_to_world(spawn.cell)
		unit.set_meta("area_unit_id", unit_id)
		units_layer.add_child(unit)
		iso_grid.set_unit_on_cell(spawn.cell, unit)
		_party_units.append(unit)

	for unit in _party_units:
		if String(unit.get_meta("area_unit_id", "")) == "player_eir":
			_player_unit = unit
			break
	if _player_unit == null and not _party_units.is_empty():
		_player_unit = _party_units[0]
	if _player_unit != null and is_instance_valid(_player_unit):
		_entry_cell = _player_unit.grid_pos
	if _player_unit != null and _player_unit.has_method("set_selected"):
		_player_unit.set_selected(true)

func _consume_area_entry_options() -> void:
	if EventBus == null or not EventBus.has_method("consume_pending_world_map_entry_options"):
		return
	var opts: Variant = EventBus.consume_pending_world_map_entry_options()
	if typeof(opts) != TYPE_DICTIONARY:
		return
	var options: Dictionary = opts

	var resolved_id := String(options.get("area_resolved_encounter_id", ""))
	if resolved_id != "":
		_resolved_encounters[resolved_id] = true

	var return_cell := _parse_cell(options.get("area_return_cell", null))
	if return_cell != Vector2i(-1, -1):
		_warp_player_to(return_cell)

func _warp_player_to(cell: Vector2i) -> void:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	if not iso_grid.is_valid_cell(cell):
		return
	iso_grid.set_unit_on_cell(_player_unit.grid_pos, null)
	_player_unit.grid_pos = cell
	_player_unit.elevation_level = iso_grid.get_cell_height(cell)
	_player_unit.position = iso_grid.cell_to_world(cell)
	iso_grid.set_unit_on_cell(cell, _player_unit)

func _focus_camera_on_player(smooth_time: float = 0.0) -> void:
	if camera == null or _player_unit == null or not is_instance_valid(_player_unit):
		return
	if camera.has_method("focus_on_unit"):
		camera.focus_on_unit(_player_unit, smooth_time)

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
	title.text = "🧭 %s" % _area_name
	title.add_theme_font_size_override("font_size", 24)
	layout.add_child(title)

	_hint_label = Label.new()
	_hint_label.text = "點擊地面可自由移動。探索事件點可觸發遭遇；南側出口可返回大地圖。"
	_hint_label.modulate = Color(0.86, 0.9, 0.97, 1.0)
	layout.add_child(_hint_label)

	var quick_row := HBoxContainer.new()
	quick_row.add_theme_constant_override("separation", 8)
	layout.add_child(quick_row)

	var loadout_btn := Button.new()
	loadout_btn.text = "裝備"
	loadout_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loadout_btn.pressed.connect(_open_loadout_overlay)
	quick_row.add_child(loadout_btn)

	var center_btn := Button.new()
	center_btn.text = "回到入口"
	center_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_btn.pressed.connect(func() -> void:
		if _entry_cell != Vector2i(-1, -1):
			_warp_player_to(_entry_cell)
			_focus_camera_on_player(0.15)
			_refresh_prompt()
	)
	quick_row.add_child(center_btn)

	layout.add_spacer(false)

	_exit_panel = PanelContainer.new()
	_exit_panel.visible = false
	layout.add_child(_exit_panel)

	var exit_vbox := VBoxContainer.new()
	exit_vbox.add_theme_constant_override("separation", 6)
	_exit_panel.add_child(exit_vbox)

	var exit_title := Label.new()
	exit_title.text = "你已到達區域出口"
	exit_title.add_theme_font_size_override("font_size", 18)
	exit_vbox.add_child(exit_title)

	var exit_desc := Label.new()
	exit_desc.text = "返回世界大地圖？"
	exit_desc.modulate = Color(0.84, 0.88, 0.95, 1.0)
	exit_vbox.add_child(exit_desc)

	var exit_row := HBoxContainer.new()
	exit_row.add_theme_constant_override("separation", 8)
	exit_vbox.add_child(exit_row)

	var leave_btn := Button.new()
	leave_btn.text = "返回大地圖"
	leave_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leave_btn.pressed.connect(_leave_area)
	exit_row.add_child(leave_btn)

	var stay_btn := Button.new()
	stay_btn.text = "繼續探索"
	stay_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stay_btn.pressed.connect(func() -> void:
		_exit_panel.visible = false
	)
	exit_row.add_child(stay_btn)

	_npc_panel = PanelContainer.new()
	_npc_panel.visible = false
	layout.add_child(_npc_panel)

	var panel_vbox := VBoxContainer.new()
	panel_vbox.add_theme_constant_override("separation", 6)
	_npc_panel.add_child(panel_vbox)

	_panel_title_label = Label.new()
	_panel_title_label.add_theme_font_size_override("font_size", 18)
	panel_vbox.add_child(_panel_title_label)

	_panel_desc_label = Label.new()
	_panel_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel_vbox.add_child(_panel_desc_label)

	_panel_primary_btn = Button.new()
	_panel_primary_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel_primary_btn.pressed.connect(_on_panel_primary)
	panel_vbox.add_child(_panel_primary_btn)

	_panel_secondary_btn = Button.new()
	_panel_secondary_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel_secondary_btn.pressed.connect(_on_panel_secondary)
	panel_vbox.add_child(_panel_secondary_btn)

func _on_action_cancelled() -> void:
	if _exit_panel != null:
		_exit_panel.visible = false
	if _npc_panel != null:
		_npc_panel.visible = false

func _on_area_world_clicked(world_pos: Vector2, cell: Vector2i) -> void:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	if not iso_grid.is_valid_cell(cell):
		return
	var npc_cell := _find_npc_cell_by_world_pos(world_pos)
	if npc_cell != Vector2i(-1, -1):
		_handle_npc_clicked(npc_cell)
		return
	var enemy_cell := _find_enemy_cell_by_world_pos(world_pos)
	if enemy_cell != Vector2i(-1, -1):
		_handle_enemy_clicked(enemy_cell)
		return
	_pending_auto_npc_cell = Vector2i(-1, -1)
	_pending_auto_enemy_cell = Vector2i(-1, -1)
	if world_pos.distance_to(_player_unit.position) < 2.0:
		return

	if _moving:
		_pending_move_world_pos = world_pos
		_pending_move_cell = cell
		_move_interrupted = true
		return

	_start_move_to(world_pos, cell)

func _on_area_mouse_world_hovered(world_pos: Vector2, cell: Vector2i) -> void:
	if EventBus == null or not EventBus.has_method("set_cursor_mode"):
		return
	if not iso_grid.is_valid_cell(cell):
		EventBus.set_cursor_mode("move")
		return
	if _find_npc_cell_by_world_pos(world_pos) != Vector2i(-1, -1):
		EventBus.set_cursor_mode("dialogue")
		return
	if _find_enemy_cell_by_world_pos(world_pos) != Vector2i(-1, -1):
		EventBus.set_cursor_mode("battle")
		return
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
			best_dist = d
			best = npc_cell
	return best

func _handle_npc_clicked(npc_cell: Vector2i) -> void:
	if not _npc_cells.has(npc_cell):
		return
	var npc: Dictionary = _npc_cells[npc_cell]
	if _is_cell_adjacent_or_same(_player_unit.grid_pos, npc_cell):
		_pending_auto_npc_cell = Vector2i(-1, -1)
		_hint_label.text = "你靠近了：%s" % String(npc.get("title", "NPC"))
		_open_panel("npc", npc, npc_cell)
		return
	_pending_auto_npc_cell = npc_cell
	if _moving:
		_pending_move_world_pos = iso_grid.cell_to_world(npc_cell)
		_pending_move_cell = npc_cell
		_move_interrupted = true
		return
	var approach := _find_npc_approach_cell(npc_cell)
	if approach == Vector2i(-1, -1):
		_hint_label.text = "無法靠近此 NPC。"
		return
	_start_move_to(iso_grid.cell_to_world(approach), approach)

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
				best_dist = dist
				best = c
	return best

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
	_move_interrupted = false
	_exit_panel.visible = false
	_npc_panel.visible = false
	iso_grid.clear_highlights()

	const PIXELS_PER_SEC := 220.0
	iso_grid.set_unit_on_cell(_player_unit.grid_pos, null)
	var last_idx := waypoints.size() - 1

	for i in range(waypoints.size()):
		if _player_unit == null or not is_instance_valid(_player_unit):
			break
		var wp := waypoints[i]
		var target_world: Vector2 = final_pixel if i == last_idx else iso_grid.cell_to_world(wp)
		var target_height: int = iso_grid.get_cell_height(wp)
		var dist: float = _player_unit.position.distance_to(target_world)
		var duration := maxf(0.05, dist / PIXELS_PER_SEC)

		var from_depth: int = _player_unit.z_index
		var to_depth: int = GridDepth.unit(wp, target_height)
		_player_unit.z_as_relative = false
		_player_unit.z_index = maxi(from_depth, to_depth)

		_current_tween = _player_unit.create_tween()
		_current_tween.tween_property(_player_unit, "position", target_world, duration).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_LINEAR)
		while is_instance_valid(_current_tween) and _current_tween.is_running():
			if _move_interrupted:
				_current_tween.kill()
				_current_tween = null
				break
			await get_tree().process_frame
		if _move_interrupted:
			break
		_player_unit.z_index = to_depth
		_player_unit.grid_pos = wp
		_player_unit.elevation_level = target_height

		var _aggro := _find_aggro_enemy_cell()
		if _aggro != Vector2i(-1, -1):
			_triggered_aggro_enemy_cell = _aggro
			break

	if _player_unit != null and is_instance_valid(_player_unit):
		iso_grid.set_unit_on_cell(_player_unit.grid_pos, _player_unit)
	_moving = false
	_current_tween = null

	if _triggered_aggro_enemy_cell != Vector2i(-1, -1):
		var forced_cell := _triggered_aggro_enemy_cell
		_triggered_aggro_enemy_cell = Vector2i(-1, -1)
		_pending_auto_enemy_cell = Vector2i(-1, -1)
		_pending_auto_npc_cell = Vector2i(-1, -1)
		_pending_move_cell = Vector2i(-1, -1)
		_move_interrupted = false
		_draw_exit_highlight()
		_draw_npc_highlight()
		_draw_encounter_highlight()
		_draw_enemy_highlight()
		_open_forced_enemy_panel(forced_cell)
		return

	if _move_interrupted and _pending_move_cell != Vector2i(-1, -1):
		_move_interrupted = false
		var redir_pos := _pending_move_world_pos
		var redir_cell := _pending_move_cell
		_pending_move_cell = Vector2i(-1, -1)
		if _npc_cells.has(redir_cell):
			_handle_npc_clicked(redir_cell)
		elif _enemy_cells.has(redir_cell):
			_handle_enemy_clicked(redir_cell)
		else:
			_start_move_to(redir_pos, redir_cell)
		return

	if _try_auto_open_pending_enemy_dialogue():
		_draw_exit_highlight()
		_draw_npc_highlight()
		_draw_encounter_highlight()
		_draw_enemy_highlight()
		return

	if _try_auto_open_pending_npc_dialogue():
		_draw_exit_highlight()
		_draw_npc_highlight()
		_draw_encounter_highlight()
		_draw_enemy_highlight()
		return

	_move_interrupted = false
	_draw_exit_highlight()
	_draw_npc_highlight()
	_draw_encounter_highlight()
	_draw_enemy_highlight()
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
	_open_panel("npc", npc, source_cell)
	return true

func _refresh_prompt() -> void:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	var pos: Vector2i = _player_unit.grid_pos
	if _exit_cells.has(pos):
		_hint_label.text = "你站在出口。可返回世界大地圖。"
		_exit_panel.visible = true
		_npc_panel.visible = false
		return
	if _encounter_cells.has(pos):
		var encounter: Dictionary = _encounter_cells[pos]
		var encounter_id := String(encounter.get("id", ""))
		if _resolved_encounters.has(encounter_id):
			_hint_label.text = "此處已調查過，暫時沒有新的異常。"
			_npc_panel.visible = false
		else:
			_hint_label.text = "發現遭遇事件：%s" % String(encounter.get("title", "未知事件"))
			_open_panel("encounter", encounter)
		return
	for cell in _enemy_cells.keys():
		if _is_cell_adjacent_or_same(pos, cell):
			var enemy: Dictionary = _enemy_cells[cell]
			_hint_label.text = "附近有敏對目標 %s，點擊可查看情況。" % String(enemy.get("title", "敵人"))
			_exit_panel.visible = false
			return
	for cell in _npc_cells.keys():
		if _is_cell_adjacent_or_same(pos, cell):
			var npc: Dictionary = _npc_cells[cell]
			_hint_label.text = "附近有 %s，點擊 NPC 可互動。" % String(npc.get("title", "NPC"))
			_exit_panel.visible = false
			return
	_hint_label.text = "點擊地面可自由移動。探索事件點可觸發遭遇；南側出口可返回大地圖。"
	_exit_panel.visible = false
	_npc_panel.visible = false

func _open_panel(kind: String, data: Dictionary, source_cell: Vector2i = Vector2i(-1, -1)) -> void:
	_panel_title_label.text = String(data.get("title", "互動"))
	_panel_desc_label.text = String(data.get("desc", ""))
	_panel_primary_btn.text = String(data.get("primary", "確認"))
	_panel_secondary_btn.text = String(data.get("secondary", "離開"))
	_panel_secondary_btn.visible = (kind != "enemy_forced")
	_npc_panel.set_meta("interaction_kind", kind)
	_npc_panel.set_meta("interaction_id", String(data.get("id", "")))
	_npc_panel.set_meta("interaction_cell", [source_cell.x, source_cell.y])
	_npc_panel.visible = true
	_exit_panel.visible = false

## 子類別可覆寫此方法，回傳 true 代表已處理（略過預設提示文字）。
func _on_npc_interaction(_interaction_id: String) -> bool:
	return false

func _on_panel_primary() -> void:
	if _npc_panel == null:
		return
	var kind := String(_npc_panel.get_meta("interaction_kind", ""))
	var interaction_id := String(_npc_panel.get_meta("interaction_id", ""))
	if kind == "npc":
		if not _on_npc_interaction(interaction_id):
			_hint_label.text = "你與當地人士交換了情報。"
		return
	if kind == "encounter":
		_start_encounter(interaction_id)
		return
	if kind == "enemy" or kind == "enemy_forced":
		_start_enemy_encounter(interaction_id)

func _on_panel_secondary() -> void:
	if _npc_panel != null:
		_npc_panel.visible = false

func _start_encounter(encounter_id: String) -> void:
	if encounter_id == "":
		return
	if _player_unit == null or not is_instance_valid(_player_unit):
		return

	var cache := _build_tile_cache(_player_unit.grid_pos, CACHE_RADIUS)
	var payload := {
		"area_tile_cache": cache,
		"cache_size": Vector2i(CACHE_RADIUS * 2 + 1, CACHE_RADIUS * 2 + 1),
		"battle_return_scene": _get_area_scene_path(),
		"battle_return_button": "返回區域地圖",
		"enemy_unit_ids": _get_enemy_unit_ids_for_encounter(encounter_id),
		"encounter_id": encounter_id,
	}

	if EventBus != null and EventBus.has_method("set_pending_combat_init_payload"):
		EventBus.set_pending_combat_init_payload(payload)
	if EventBus != null and EventBus.has_method("set_pending_world_map_entry_options"):
		EventBus.set_pending_world_map_entry_options({
			"area_return_cell": [_player_unit.grid_pos.x, _player_unit.grid_pos.y],
			"area_resolved_encounter_id": encounter_id,
		})

	var err := get_tree().change_scene_to_file(BATTLE_SCENE_PATH)
	if err != OK:
		push_error("BaseAreaScene: failed to change scene to %s (error %d)" % [BATTLE_SCENE_PATH, err])

func _build_tile_cache(center_cell: Vector2i, radius: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var size := radius * 2 + 1
	for y in range(size):
		for x in range(size):
			var area_cell := center_cell + Vector2i(x - radius, y - radius)
			var item := {
				"cell": [x, y],
				"height": 0,
				"surface_id": "none",
				"terrain_variant": "plains",
				"tile_type": "normal",
				"ramp_uphill_dir": [1, 0],
			}
			if iso_grid.is_valid_cell(area_cell):
				item["height"] = iso_grid.get_cell_height(area_cell)
				item["surface_id"] = iso_grid.get_cell_surface_id(area_cell)
				item["terrain_variant"] = iso_grid.get_cell_terrain_variant(area_cell)
				if iso_grid.is_obstacle_cell(area_cell):
					item["tile_type"] = "obstacle"
				elif iso_grid.is_ramp_cell(area_cell):
					item["tile_type"] = "ramp"
					var dir := iso_grid.get_ramp_uphill_dir(area_cell)
					item["ramp_uphill_dir"] = [dir.x, dir.y]
			out.append(item)
	return out

func _draw_exit_highlight() -> void:
	var cells: Array = []
	for cell in _exit_cells.keys():
		cells.append(cell)
	if not cells.is_empty():
		iso_grid.highlight_cells(cells, Color(0.28, 0.92, 0.74, 0.35))

func _draw_npc_highlight() -> void:
	var cells: Array = []
	for cell in _npc_cells.keys():
		cells.append(cell)
	if not cells.is_empty():
		iso_grid.highlight_cells(cells, Color(0.95, 0.82, 0.28, 0.32))

func _draw_encounter_highlight() -> void:
	var cells: Array = []
	for cell in _encounter_cells.keys():
		var encounter: Dictionary = _encounter_cells[cell]
		var encounter_id := String(encounter.get("id", ""))
		if not _resolved_encounters.has(encounter_id):
			cells.append(cell)
	if not cells.is_empty():
		iso_grid.highlight_cells(cells, Color(0.88, 0.24, 0.24, 0.35))

func _open_loadout_overlay() -> void:
	if _active_loadout_overlay != null and is_instance_valid(_active_loadout_overlay):
		return
	_active_loadout_overlay = PartyLoadoutOverlayScene.instantiate()
	_active_loadout_overlay.closed.connect(func() -> void:
		_active_loadout_overlay = null
	)
	get_tree().root.add_child(_active_loadout_overlay)
	_active_loadout_overlay.open_with_party(_unit_data_by_id)

func _remove_npc_by_interaction_id(interaction_id: String) -> void:
	if interaction_id.is_empty():
		return
	var target_cell := Vector2i(-1, -1)
	for cell in _npc_cells.keys():
		var data: Dictionary = _npc_cells[cell]
		if String(data.get("id", "")) == interaction_id:
			target_cell = cell
			break
	if target_cell == Vector2i(-1, -1):
		return
	_npc_cells.erase(target_cell)
	if _npc_units.has(target_cell):
		iso_grid.set_unit_on_cell(target_cell, null)
		var unit = _npc_units[target_cell]
		if unit != null and is_instance_valid(unit):
			unit.queue_free()
		_npc_units.erase(target_cell)

func _leave_area() -> void:
	if EventBus != null and EventBus.has_method("set_pending_world_map_entry_options"):
		EventBus.set_pending_world_map_entry_options({
			"force_node_id": _get_area_node_id(),
			"clear_pending_combat": false,
		})
	var err := get_tree().change_scene_to_file(WORLD_MAP_SCENE)
	if err != OK:
		push_error("BaseAreaScene: failed to change scene to %s (error %d)" % [WORLD_MAP_SCENE, err])

func _parse_cell(raw: Variant) -> Vector2i:
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if typeof(raw) == TYPE_ARRAY:
		var arr: Array = raw
		if arr.size() >= 2:
			return Vector2i(int(arr[0]), int(arr[1]))
	if typeof(raw) == TYPE_DICTIONARY:
		var d: Dictionary = raw
		return Vector2i(int(d.get("x", -1)), int(d.get("y", -1)))
	return Vector2i(-1, -1)

## ─── Enemy actor system ──────────────────────────────────────────────────────

func _setup_enemy_cells() -> void:
	_enemy_cells.clear()
	if _npc_catalog.is_empty():
		return
	var catalog_script = load("res://scripts/world/WorldNpcCatalog.gd")
	if catalog_script == null:
		return
	var defs: Array[Dictionary] = catalog_script.get_area_enemies(_npc_catalog, _get_area_node_id(), EventBus, _unit_data_by_id)
	for entry in defs:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = entry
		var cell: Variant = row.get("cell", Vector2i(-1, -1))
		var data: Variant = row.get("data", {})
		if typeof(cell) != TYPE_VECTOR2I or typeof(data) != TYPE_DICTIONARY:
			continue
		var enc_id := String((data as Dictionary).get("encounter_id", (data as Dictionary).get("id", "")))
		if _resolved_encounters.has(enc_id):
			continue
		_enemy_cells[cell] = data

func _spawn_enemy_units() -> void:
	_clear_enemy_units()
	var actor_script = load("res://scripts/world/WorldNpcActor.gd")
	if actor_script == null:
		push_warning("BaseAreaScene: failed to load actor script for enemies")
		return
	for cell in _enemy_cells.keys():
		var data: Dictionary = _enemy_cells[cell]
		var actor = actor_script.new()
		actor.grid_pos = cell
		actor.elevation_level = iso_grid.get_cell_height(cell)
		actor.position = iso_grid.cell_to_world(cell)
		actor.z_as_relative = false
		actor.z_index = GridDepth.unit(cell, actor.elevation_level)
		actor.configure(data)
		units_layer.add_child(actor)
		iso_grid.set_unit_on_cell(cell, actor)
		_enemy_units[cell] = actor

func _clear_enemy_units() -> void:
	for cell in _enemy_units.keys():
		iso_grid.set_unit_on_cell(cell, null)
		var unit = _enemy_units[cell]
		if unit != null and is_instance_valid(unit):
			unit.queue_free()
	_enemy_units.clear()

func _find_enemy_cell_by_world_pos(world_pos: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_dist := INF
	for enemy_cell in _enemy_units.keys():
		var actor = _enemy_units[enemy_cell]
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
			best_dist = d
			best = enemy_cell
	return best

func _handle_enemy_clicked(enemy_cell: Vector2i) -> void:
	if not _enemy_cells.has(enemy_cell):
		return
	var enemy: Dictionary = _enemy_cells[enemy_cell]
	if _is_cell_adjacent_or_same(_player_unit.grid_pos, enemy_cell):
		_pending_auto_enemy_cell = Vector2i(-1, -1)
		_hint_label.text = "發現敏對目標：%s" % String(enemy.get("title", "敵人"))
		_open_panel("enemy", enemy, enemy_cell)
		return
	_pending_auto_enemy_cell = enemy_cell
	if _moving:
		_pending_move_world_pos = iso_grid.cell_to_world(enemy_cell)
		_pending_move_cell = enemy_cell
		_move_interrupted = true
		return
	var approach := _find_npc_approach_cell(enemy_cell)
	if approach == Vector2i(-1, -1):
		_hint_label.text = "無法靠近此目標。"
		return
	_start_move_to(iso_grid.cell_to_world(approach), approach)

func _try_auto_open_pending_enemy_dialogue() -> bool:
	if _pending_auto_enemy_cell == Vector2i(-1, -1):
		return false
	if not _enemy_cells.has(_pending_auto_enemy_cell):
		_pending_auto_enemy_cell = Vector2i(-1, -1)
		return false
	if not _is_cell_adjacent_or_same(_player_unit.grid_pos, _pending_auto_enemy_cell):
		return false
	var source_cell := _pending_auto_enemy_cell
	var enemy: Dictionary = _enemy_cells[source_cell]
	_pending_auto_enemy_cell = Vector2i(-1, -1)
	_hint_label.text = "發現敏對目標：%s" % String(enemy.get("title", "敵人"))
	_open_panel("enemy", enemy, source_cell)
	return true

func _find_aggro_enemy_cell() -> Vector2i:
	if _player_unit == null or not is_instance_valid(_player_unit):
		return Vector2i(-1, -1)
	var player_pos: Vector2i = _player_unit.grid_pos
	for cell in _enemy_cells.keys():
		var data: Dictionary = _enemy_cells[cell]
		var aggro := int(data.get("aggro_radius", 0))
		if aggro <= 0:
			continue
		var enc_id := String(data.get("encounter_id", data.get("id", "")))
		if _resolved_encounters.has(enc_id):
			continue
		var dist := maxi(abs(player_pos.x - cell.x), abs(player_pos.y - cell.y))
		if dist <= aggro:
			return cell
	return Vector2i(-1, -1)

func _check_initial_aggro() -> void:
	var aggro_cell := _find_aggro_enemy_cell()
	if aggro_cell != Vector2i(-1, -1):
		_open_forced_enemy_panel(aggro_cell)

func _open_forced_enemy_panel(enemy_cell: Vector2i) -> void:
	if not _enemy_cells.has(enemy_cell):
		return
	var enemy: Dictionary = _enemy_cells[enemy_cell]
	_hint_label.text = "敏對目標靠近！%s" % String(enemy.get("title", "敵人"))
	_open_panel("enemy_forced", enemy, enemy_cell)

func _start_enemy_encounter(encounter_id: String) -> void:
	if encounter_id == "":
		return
	if _player_unit == null or not is_instance_valid(_player_unit):
		return
	var enemy_unit_ids: Array[String] = []
	for cell in _enemy_cells.keys():
		var data: Dictionary = _enemy_cells[cell]
		if String(data.get("encounter_id", data.get("id", ""))) == encounter_id:
			var raw_ids = data.get("enemy_unit_ids", [])
			if typeof(raw_ids) == TYPE_ARRAY:
				for eid in raw_ids:
					enemy_unit_ids.append(String(eid))
			break
	if enemy_unit_ids.is_empty():
		enemy_unit_ids = _get_enemy_unit_ids_for_encounter(encounter_id)
	var cache := _build_tile_cache(_player_unit.grid_pos, CACHE_RADIUS)
	var payload := {
		"area_tile_cache": cache,
		"cache_size": Vector2i(CACHE_RADIUS * 2 + 1, CACHE_RADIUS * 2 + 1),
		"battle_return_scene": _get_area_scene_path(),
		"battle_return_button": "返回區域地圖",
		"enemy_unit_ids": enemy_unit_ids,
		"encounter_id": encounter_id,
	}
	if EventBus != null and EventBus.has_method("set_pending_combat_init_payload"):
		EventBus.set_pending_combat_init_payload(payload)
	if EventBus != null and EventBus.has_method("set_pending_world_map_entry_options"):
		EventBus.set_pending_world_map_entry_options({
			"area_return_cell": [_player_unit.grid_pos.x, _player_unit.grid_pos.y],
			"area_resolved_encounter_id": encounter_id,
		})
	var err := get_tree().change_scene_to_file(BATTLE_SCENE_PATH)
	if err != OK:
		push_error("BaseAreaScene: failed to change scene to %s (error %d)" % [BATTLE_SCENE_PATH, err])

func _draw_enemy_highlight() -> void:
	var cells: Array = []
	for cell in _enemy_cells.keys():
		cells.append(cell)
	if not cells.is_empty():
		iso_grid.highlight_cells(cells, Color(0.95, 0.15, 0.15, 0.45))
