## BaseBattleLevelScene.gd -- Shared level scene bootstrap with optional live config editor.

class_name BaseBattleLevelScene
extends Node2D

@onready var EventBus: Node = get_node("/root/EventBus")
@onready var battle_manager: Node = $BattleManager
@onready var iso_grid = $BattleManager/IsoGrid
@onready var hex_grid = $BattleManager/HexGrid
@onready var units_layer: Node2D = $BattleManager/UnitsLayer
@onready var battle_ui = $BattleManager/BattleUI
@onready var input_handler = $GridInputHandler
@onready var camera: Camera2D = $Camera2D

const UNIT_SCENE = preload("res://scenes/units/BattleUnit.tscn")
const UNIT_DATA_CSV = "res://resources/units/unit_data.csv"
const RNG_SETTINGS_CFG = "res://resources/config/random_generator_settings.cfg"
const UnitDataCsvLoader = preload("res://scripts/units/UnitDataCsvLoader.gd")
const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
const LevelConfigRuntimeScript = preload("res://scripts/battle/LevelConfigRuntime.gd")
const GridDepthScript = preload("res://scripts/battle/GridDepth.gd")
const RandomMapGeneratorScript = preload("res://scripts/battle/RandomMapGenerator.gd")
const RuntimePayloadApplierScript = preload("res://scripts/battle/runtime/BattleRuntimePayloadApplier.gd")
const RandomGenLogicScript = preload("res://scripts/battle/editor/LevelEditorRandomGeneratorLogic.gd")
const RandomGenSectionScript = preload("res://scripts/battle/editor/LevelEditorRandomGeneratorSection.gd")
const BattleDialogueDirectorScript = preload("res://scripts/dialogue/BattleDialogueDirector.gd")

@export var level_config: LevelConfigData
@export var enable_level_edit_mode: bool = false
@export_enum("tile", "player_spawn", "enemy_spawn", "surface") var editor_mode: int = 0
@export_enum("normal", "obstacle", "ramp") var brush_tile_type: int = 0
@export var brush_surface_id: String = "none"
@export_enum("plains", "brush", "sand", "swamp", "deep_water", "chasm", "wall", "mountain") var brush_terrain_variant: String = "plains"
@export var brush_height: int = 0
@export var brush_ramp_uphill_dir: Vector2i = Vector2i(1, 0)
@export var brush_unit_id: String = ""
@export_enum("tree", "rock", "building") var brush_object_type: int = 0
@export var brush_prefab_path: String = ""

var _unit_data_by_id: Dictionary = {}
var _runtime_combat_init_payload: Dictionary = {}

var _editor_mode_option: OptionButton
var _editor_unit_option: OptionButton
var _editor_surface_option: OptionButton
var _editor_height_input: SpinBox
var _editor_tile_type_option: OptionButton
var _editor_terrain_variant_option: OptionButton
var _editor_ramp_dir_option: OptionButton
var _editor_unit_row: Control
var _editor_surface_row: Control
var _editor_object_row: Control
var _editor_object_type_option: OptionButton
var _editor_prefab_row: Control
var _editor_prefab_option: OptionButton
var _editor_prefab_dir_input: LineEdit
var _scanned_prefab_files: Array = []
var _placed_prefab_records: Array = []  # Array of {path: String, center_cell: Vector2i}
var _editor_height_row: Control
var _editor_tile_type_row: Control
var _editor_terrain_variant_row: Control
var _editor_ramp_row: Control
var _editor_help_label: Label
var _editor_panel: Control
var _editor_ui_layer: CanvasLayer
var _editor_playtest_btn: Button
var _editor_test_exit_quick_btn: Button
var _editor_is_playtesting: bool = false

# Random-map-generator UI widgets (hex-only).
var _rng_hex_radius_input: SpinBox
var _rng_max_elev_input: SpinBox
var _rng_base_height_input: SpinBox
var _rng_hill_density_input: SpinBox
var _rng_hill_dispersion_input: SpinBox
var _rng_blob_strength_input: SpinBox
var _rng_surface_coverage_input: SpinBox
var _rng_surface_checks: Dictionary = {}
var _rng_difficulty_option: OptionButton
var _rng_difficulty_defs: Array[Dictionary] = []
var _rng_default_difficulty_idx: int = 1

# Editor panel drag / collapse state.
var _scroll_container: ScrollContainer
var _panel_collapsed: bool = false
var _collapse_btn: Button
var _panel_dragging: bool = false
var _panel_drag_offset: Vector2 = Vector2.ZERO

var _spawn_marker_layer: Node2D
var _invalid_ramp_layer: Node2D
var _show_connectivity_btn: CheckButton

func _grid():
	return hex_grid if hex_grid else iso_grid

const PLAYER_SPAWN_MARKER_COLOR := Color(0.2, 0.65, 1.0, 0.9)
const ENEMY_SPAWN_MARKER_COLOR := Color(1.0, 0.35, 0.22, 0.9)
const CONNECTIVITY_COLOR := Color(0.3, 1.0, 0.45, 0.3)

func _ready() -> void:
	# Check for pending level config from LevelSelectEditorScene
	if get_tree().root.has_meta("pending_level_config"):
		var pending_config = get_tree().root.get_meta("pending_level_config")
		if pending_config != null:
			level_config = pending_config
			enable_level_edit_mode = true
		get_tree().root.remove_meta("pending_level_config")
	
	if level_config == null:
		level_config = _get_default_level_config()
	if level_config == null:
		push_error("No level_config provided on %s" % name)
		return

	_unit_data_by_id = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	if _unit_data_by_id.is_empty():
		push_error("No unit data loaded from CSV: %s" % UNIT_DATA_CSV)
		return
	_consume_runtime_combat_init_payload()
	_inject_runtime_unit_data(_runtime_combat_init_payload.get("runtime_unit_data", {}))
	_apply_runtime_party_unit_states(_runtime_combat_init_payload.get("player_unit_states", {}))
	_load_rng_settings()
	if String(_runtime_combat_init_payload.get("story_encounter_id", "")) == "ch01.first_battle" and hex_grid != null:
		hex_grid.forest_intrusion_enabled = false

	_apply_level_and_redraw()
	input_handler.grid = _grid()
	_center_camera_to_map()

	if enable_level_edit_mode:
		if input_handler != null:
			input_handler.set_process_unhandled_input(false)
		if battle_ui != null:
			battle_ui.visible = false
		_ensure_spawn_marker_layer()
		_setup_level_editor_ui()
		_refresh_spawn_preview_units()
		# Auto-generate a random hex map on first entry.
		call_deferred("_deferred_generate")
		return
	elif input_handler != null:
		input_handler.set_process_unhandled_input(true)

	_spawn_units_from_config()
	battle_ui.battle_manager = battle_manager
	battle_ui.debug_enemy_reset_provider = Callable(self, "debug_reset_enemies")
	battle_ui.debug_enemy_position_provider = Callable(self, "debug_get_original_enemy_positions")
	_start_battle_with_dialogue()

func _start_battle_with_dialogue() -> void:
	var story_battle := String(_runtime_combat_init_payload.get("story_encounter_id", "")) == "ch01.first_battle"
	if story_battle:
		var story_director = preload("res://scripts/dialogue/FirstBattleStoryDirector.gd").new()
		add_child(story_director)
		await story_director.play(self)
		story_director.queue_free()
	_apply_runtime_combat_init_payload()
	var director = BattleDialogueDirectorScript.new()
	add_child(director)
	battle_manager.set_meta("battle_dialogue_director", director)
	var dialogue_context: Dictionary = _runtime_combat_init_payload.duplicate(true)
	var party_ids: Array = []
	var enemy_ids: Array = []
	for unit in units_layer.get_children():
		if not unit.has_meta("unit_id") or unit.data == null: continue
		var unit_id := String(unit.get_meta("unit_id", "")).to_lower()
		if int(unit.data.team) == 0: party_ids.append(unit_id)
		else: enemy_ids.append(unit_id)
	dialogue_context["node_type"] = String(dialogue_context.get("node_type", "battle")).to_lower()
	dialogue_context["party_unit_ids"] = party_ids
	dialogue_context["enemy_unit_ids"] = enemy_ids
	if EventBus != null and EventBus.has_method("get_quest_state_snapshot"):
		dialogue_context["quest_states"] = EventBus.get_quest_state_snapshot()
	var run_service := get_node_or_null("/root/RogueliteRun")
	if run_service != null and run_service.has_method("get_relationship_state_snapshot"):
		dialogue_context["relationship_state"] = run_service.get_relationship_state_snapshot()
	director.setup(self, battle_manager, dialogue_context)
	if not story_battle:
		await director.play_pre_battle_if_any()
	battle_manager.start_battle()

func _consume_runtime_combat_init_payload() -> void:
	RuntimePayloadApplierScript.consume_runtime_combat_init_payload(self)

func _apply_runtime_party_unit_states(raw_states: Variant) -> void:
	RuntimePayloadApplierScript.apply_runtime_party_unit_states(self, raw_states)

func _inject_runtime_unit_data(raw_units: Variant) -> void:
	RuntimePayloadApplierScript.inject_runtime_unit_data(self, raw_units)

func _deserialize_runtime_unit_data(raw: Dictionary):
	return RuntimePayloadApplierScript.deserialize_runtime_unit_data(self, raw)

func _apply_runtime_combat_init_payload() -> void:
	RuntimePayloadApplierScript.apply_runtime_combat_init_payload(self)

func _apply_runtime_surfaces(raw_surfaces: Variant) -> void:
	RuntimePayloadApplierScript.apply_runtime_surfaces(self, raw_surfaces)

func _apply_runtime_unit_modifiers(raw_modifiers: Variant) -> void:
	RuntimePayloadApplierScript.apply_runtime_unit_modifiers(self, raw_modifiers)

func _apply_runtime_unit_modifier(modifier: Dictionary) -> void:
	RuntimePayloadApplierScript.apply_runtime_unit_modifier(self, modifier)

func _apply_unit_runtime_delta(unit, hp_delta: int, ap_delta: int, wet_rounds: int, status_text: String) -> void:
	RuntimePayloadApplierScript.apply_unit_runtime_delta(self, unit, hp_delta, ap_delta, wet_rounds, status_text)

func _apply_runtime_player_ap_bonus(ap_bonus: int) -> void:
	RuntimePayloadApplierScript.apply_runtime_player_ap_bonus(self, ap_bonus)

func _parse_payload_cell(raw_cell: Variant) -> Vector2i:
	return RuntimePayloadApplierScript.parse_payload_cell(raw_cell)

func _load_rng_settings() -> void:
	RandomGenLogicScript.load_rng_settings(self)

func _get_selected_enemy_count() -> int:
	return RandomGenLogicScript.get_selected_enemy_count(self)

func _get_default_level_config() -> LevelConfigData:
	return null

func _input(event: InputEvent) -> void:
	if not enable_level_edit_mode:
		return
	if _editor_is_playtesting:
		if event is InputEventKey:
			var key_event := event as InputEventKey
			if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
				_exit_editor_playtest()
				get_viewport().set_input_as_handled()
		return
	# Panel drag: capture motion and button-release before map editing.
	if _panel_dragging:
		if event is InputEventMouseMotion:
			_editor_panel.position = get_viewport().get_mouse_position() - _panel_drag_offset
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton and not (event as InputEventMouseButton).pressed:
			_panel_dragging = false
			get_viewport().set_input_as_handled()
			return
	if level_config == null:
		return
	if not (event is InputEventMouseButton):
		return

	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed:
		return
	if _is_pointer_on_editor_ui():
		return

	var cell = _mouse_to_cell()
	if not _grid().is_valid_cell(cell):
		return

	if mouse_event.button_index == MOUSE_BUTTON_LEFT:
		_apply_editor_action(cell)
		get_viewport().set_input_as_handled()
	elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
		_erase_editor_action(cell)
		get_viewport().set_input_as_handled()

func _is_pointer_on_editor_ui() -> bool:
	if _editor_panel == null:
		return false
	var hovered = get_viewport().gui_get_hovered_control()
	return hovered != null and _editor_panel.is_ancestor_of(hovered)

func _mouse_to_cell() -> Vector2i:
	var local_pos = _grid().to_local(get_global_mouse_position())
	return _grid().world_to_cell(local_pos)

func _apply_editor_action(cell: Vector2i) -> void:
	if editor_mode == 0:
		_paint_tile(cell)
		_apply_level_and_redraw()
		return

	if editor_mode == 3:
		_paint_surface(cell, brush_surface_id)
		_apply_level_and_redraw()
		return

	if editor_mode == 4:
		_paint_object(cell)
		_apply_level_and_redraw()
		return

	if editor_mode == 5:
		_paint_prefab(cell)
		_apply_level_and_redraw()
		return

	if brush_unit_id.is_empty():
		push_warning("Select a unit_id before placing spawn")
		return

	if editor_mode == 1:
		_set_spawn_point(level_config.player_spawns, brush_unit_id, cell, false)
	elif editor_mode == 2:
		_set_spawn_point(level_config.enemy_spawns, brush_unit_id, cell, true)
	_refresh_spawn_preview_units()

func _erase_editor_action(cell: Vector2i) -> void:
	if editor_mode == 0:
		# Erasing in tile mode resets cell to the level's base height.
		var base_h = level_config.base_height if level_config != null else 0
		_set_tile_override(cell, LevelTileData.TileType.NORMAL, base_h, "none", "plains", Vector2i(1, 0))
		_apply_level_and_redraw()
		return

	if editor_mode == 3:
		_paint_surface(cell, "none")
		_apply_level_and_redraw()
		return

	if editor_mode == 4:
		_erase_object(cell)
		_apply_level_and_redraw()
		return

	if editor_mode == 5:
		# Right-click in prefab mode does nothing intentionally.
		return

	if editor_mode == 1:
		_remove_spawn_at_cell(level_config.player_spawns, cell)
	elif editor_mode == 2:
		_remove_spawn_at_cell(level_config.enemy_spawns, cell)
	_refresh_spawn_preview_units()

func _paint_tile(cell: Vector2i) -> void:
	if brush_tile_type == LevelTileData.TileType.RAMP:
		_paint_ramp_tile(cell)
		return

	_set_tile_override(
		cell,
		brush_tile_type,
		clampi(brush_height, -1, 6),
		brush_surface_id.strip_edges(),
		brush_terrain_variant,
		_normalize_ramp_dir(brush_ramp_uphill_dir)
	)

func _paint_ramp_tile(cell: Vector2i) -> void:
	var tile = _find_tile_override(cell)
	var current_height = _get_effective_cell_height(cell)
	var dir = _normalize_ramp_dir(brush_ramp_uphill_dir)
	if tile != null and tile.tile_type == LevelTileData.TileType.RAMP:
		dir = _rotate_ramp_dir(tile.ramp_uphill_dir)
		brush_ramp_uphill_dir = dir
		_sync_ramp_dir_selection()

	_set_tile_override(cell, LevelTileData.TileType.RAMP, current_height, brush_surface_id.strip_edges(), brush_terrain_variant, dir)

func _paint_object(cell: Vector2i) -> void:
	if level_config == null:
		return
	for obj in level_config.objects:
		if obj.cell == cell:
			obj.object_type = brush_object_type
			return
	var obj = LevelObjectData.new()
	obj.cell = cell
	obj.object_type = brush_object_type
	level_config.objects.append(obj)

func _erase_object(cell: Vector2i) -> void:
	if level_config == null:
		return
	for i in range(level_config.objects.size() - 1, -1, -1):
		if level_config.objects[i].cell == cell:
			level_config.objects.remove_at(i)
			return

func _scan_prefab_dir(dir_path: String) -> void:
	_scanned_prefab_files.clear()
	if _editor_prefab_option == null:
		return
	_editor_prefab_option.clear()
	var clean_path := dir_path.strip_edges()
	if not clean_path.ends_with("/"):
		clean_path += "/"
	var d := DirAccess.open(clean_path)
	if d == null:
		push_warning("[Prefab] Cannot open dir: %s" % clean_path)
		return
	d.list_dir_begin()
	var fname := d.get_next()
	while fname != "":
		if fname.ends_with(".tres") and not fname.begins_with("."):
			_scanned_prefab_files.append(clean_path + fname)
			_editor_prefab_option.add_item(fname.trim_suffix(".tres"))
		fname = d.get_next()
	if not _scanned_prefab_files.is_empty():
		brush_prefab_path = _scanned_prefab_files[0]
		_editor_prefab_option.select(0)

func _paint_prefab(center_cell: Vector2i) -> void:
	if level_config == null or brush_prefab_path.is_empty():
		push_warning("[Prefab] No prefab selected.")
		return
	var prefab: LevelConfigData = load(brush_prefab_path)
	if prefab == null:
		push_error("[Prefab] Failed to load: %s" % brush_prefab_path)
		return
	# Compute prefab center in prefab-local coordinates.
	var prefab_center := Vector2i(prefab.map_size.x / 2, prefab.map_size.y / 2)
	var offset := center_cell - prefab_center
	# Build a fast lookup of existing tile overrides.
	var tile_by_cell: Dictionary = {}
	for t in level_config.tiles:
		tile_by_cell[t.cell] = t
	# Stamp each tile from the prefab onto the current config.
	for pt in prefab.tiles:
		var target_cell := pt.cell + offset
		if not _grid().is_valid_cell(target_cell):
			continue
		var existing: LevelTileData = tile_by_cell.get(target_cell, null)
		if existing == null:
			existing = LevelTileData.new()
			existing.cell = target_cell
			level_config.tiles.append(existing)
			tile_by_cell[target_cell] = existing
		existing.tile_type     = pt.tile_type
		existing.height        = pt.height
		existing.surface_id    = pt.surface_id
		existing.terrain_variant = pt.terrain_variant
		existing.ramp_uphill_dir = pt.ramp_uphill_dir
	# Record this placement so "keep prefabs" can re-stamp it after generation.
	_placed_prefab_records.append({"path": brush_prefab_path, "center_cell": center_cell})

func _paint_prefab_from_record(record: Dictionary) -> void:
	if level_config == null:
		return
	var path: String = String(record.get("path", ""))
	var center_cell: Vector2i = record.get("center_cell", Vector2i.ZERO)
	if path.is_empty():
		return
	var prefab: LevelConfigData = load(path)
	if prefab == null:
		push_warning("[Prefab] Re-stamp failed, could not load: %s" % path)
		return
	var prefab_center := Vector2i(prefab.map_size.x / 2, prefab.map_size.y / 2)
	var offset := center_cell - prefab_center
	var tile_by_cell: Dictionary = {}
	for t in level_config.tiles:
		tile_by_cell[t.cell] = t
	for pt in prefab.tiles:
		var target_cell := pt.cell + offset
		if not _grid().is_valid_cell(target_cell):
			continue
		var existing: LevelTileData = tile_by_cell.get(target_cell, null)
		if existing == null:
			existing = LevelTileData.new()
			existing.cell = target_cell
			level_config.tiles.append(existing)
			tile_by_cell[target_cell] = existing
		existing.tile_type       = pt.tile_type
		existing.height          = pt.height
		existing.surface_id      = pt.surface_id
		existing.terrain_variant = pt.terrain_variant
		existing.ramp_uphill_dir = pt.ramp_uphill_dir

func _paint_surface(cell: Vector2i, surface_id: String) -> void:
	var normalized_surface = surface_id.strip_edges()
	if normalized_surface.is_empty():
		normalized_surface = "none"

	var tile = _find_tile_override(cell)
	if tile != null:
		tile.surface_id = normalized_surface
		return

	if normalized_surface == "none":
		return

	_set_tile_override(
		cell,
		_get_effective_tile_type(cell),
		_get_effective_cell_height(cell),
		normalized_surface,
		_get_effective_terrain_variant(cell),
		_get_effective_ramp_dir(cell)
	)

func _get_effective_cell_height(cell: Vector2i) -> int:
	var tile = _find_tile_override(cell)
	if tile != null:
		return clampi(tile.height, -1, 6)
	if _grid().is_valid_cell(cell):
		return clampi(_grid().get_cell_height(cell), -1, 6)
	return clampi(brush_height, -1, 6)

func _get_effective_tile_type(cell: Vector2i) -> int:
	var tile = _find_tile_override(cell)
	if tile != null:
		return tile.tile_type
	if _grid().is_valid_cell(cell):
		if _grid().is_ramp_cell(cell):
			return LevelTileData.TileType.RAMP
		if _grid().is_obstacle_cell(cell):
			return LevelTileData.TileType.OBSTACLE
	return LevelTileData.TileType.NORMAL

func _get_effective_terrain_variant(cell: Vector2i) -> String:
	var tile = _find_tile_override(cell)
	if tile != null:
		return tile.terrain_variant
	if _grid().is_valid_cell(cell):
		return _grid().get_cell_terrain_variant(cell)
	return "plains"

func _get_effective_ramp_dir(cell: Vector2i) -> Vector2i:
	var tile = _find_tile_override(cell)
	if tile != null and tile.tile_type == LevelTileData.TileType.RAMP:
		return _normalize_ramp_dir(tile.ramp_uphill_dir)
	if _grid().is_valid_cell(cell) and _grid().is_ramp_cell(cell):
		return _normalize_ramp_dir(_grid().get_ramp_uphill_dir(cell))
	return _normalize_ramp_dir(brush_ramp_uphill_dir)

func _rotate_ramp_dir(dir: Vector2i) -> Vector2i:
	var normalized = _normalize_ramp_dir(dir)
	match normalized:
		Vector2i(1, 0):
			return Vector2i(0, 1)
		Vector2i(0, 1):
			return Vector2i(-1, 0)
		Vector2i(-1, 0):
			return Vector2i(0, -1)
		_:
			return Vector2i(1, 0)

func _set_tile_override(cell: Vector2i, tile_type: int, height: int, surface_id: String, terrain_variant: String, ramp_dir: Vector2i) -> void:
	var tile = _find_tile_override(cell)
	if tile == null:
		tile = LevelTileData.new()
		tile.cell = cell
		level_config.tiles.append(tile)
	var normalized_terrain_variant = terrain_variant.strip_edges() if not terrain_variant.strip_edges().is_empty() else "plains"
	var resolved_height = clampi(height, -1, 6)
	tile.tile_type = tile_type
	tile.height = resolved_height
	tile.surface_id = "none" if surface_id.is_empty() else surface_id
	tile.terrain_variant = normalized_terrain_variant
	tile.ramp_uphill_dir = ramp_dir

func _find_tile_override(cell: Vector2i):
	for tile in level_config.tiles:
		if tile != null and tile.cell == cell:
			return tile
	return null

func _remove_tile_override(cell: Vector2i) -> void:
	for i in range(level_config.tiles.size() - 1, -1, -1):
		var tile = level_config.tiles[i]
		if tile != null and tile.cell == cell:
			level_config.tiles.remove_at(i)

func _normalize_ramp_dir(dir: Vector2i) -> Vector2i:
	if abs(dir.x) + abs(dir.y) == 1:
		return dir
	return Vector2i(1, 0)

func _set_spawn_point(spawn_list: Array, unit_id: String, cell: Vector2i, allow_duplicate_unit_id: bool) -> void:
	# Keep cells unique; if a spawn already occupies this cell, replace that entry.
	_remove_spawn_at_cell(spawn_list, cell)

	if not allow_duplicate_unit_id:
		for spawn in spawn_list:
			if spawn != null and spawn.unit_id == unit_id:
				spawn.cell = cell
				return

	var new_spawn = LevelSpawnData.new()
	new_spawn.unit_id = unit_id
	new_spawn.cell = cell
	spawn_list.append(new_spawn)

func _remove_spawn_at_cell(spawn_list: Array, cell: Vector2i) -> void:
	for i in range(spawn_list.size() - 1, -1, -1):
		var spawn = spawn_list[i]
		if spawn != null and spawn.cell == cell:
			spawn_list.remove_at(i)

func _apply_level_and_redraw() -> void:
	var is_hex = level_config.map_radius > 0
	if is_hex:
		if hex_grid == null:
			var tc := Node2D.new()
			tc.name = "TileContainer"
			var hl := Node2D.new()
			hl.name = "HighlightLayer"
			hex_grid = preload("res://scripts/battle/HexGrid.gd").new()
			hex_grid.name = "HexGrid"
			hex_grid.add_child(tc)
			hex_grid.add_child(hl)
			$BattleManager.add_child(hex_grid)
		hex_grid.visible = true
		battle_manager.hex_grid = hex_grid
		GridDepthScript.current_hex_size = hex_grid.hex_size
		GridDepthScript.current_hex_projection_steps = hex_grid.projection_rotation_steps
		iso_grid.visible = false
		LevelConfigRuntimeScript.apply_to_hex_grid(hex_grid, level_config)
		var forest_reserved_cells: Array[Vector2i] = []
		for spawn in level_config.player_spawns:
			if spawn != null:
				forest_reserved_cells.append(spawn.cell)
		for spawn in level_config.enemy_spawns:
			if spawn != null:
				forest_reserved_cells.append(spawn.cell)
		hex_grid.configure_forest_intrusions(forest_reserved_cells)
		_grid().draw_base_map()
		_connect_hex_projection_signal()
		if camera.has_method("set_grid_ref"):
			camera.set_grid_ref(hex_grid)
	else:
		iso_grid.visible = true
		if hex_grid != null:
			hex_grid.visible = false
		LevelConfigRuntimeScript.apply_to_grid(iso_grid, level_config)
		_grid().draw_base_map()
		if camera.has_method("set_grid_ref"):
			camera.set_grid_ref(iso_grid)
	_draw_invalid_ramp_overlays()
	_update_connectivity_overlay()

func _spawn_units_from_config() -> void:
	for spawn in level_config.player_spawns:
		if spawn != null:
			_spawn_unit_by_id(spawn.unit_id, spawn.cell)
	if String(_runtime_combat_init_payload.get("story_encounter_id", "")) == "ch01.first_battle": return
	_spawn_story_enemies()

func _spawn_story_enemies() -> void:
	for spawn in level_config.enemy_spawns:
		if spawn != null:
			_spawn_unit_by_id(spawn.unit_id, spawn.cell)

func _deferred_generate() -> void:
	if enable_level_edit_mode:
		RandomGenLogicScript.generate_and_apply_random_map(self)

func _refresh_spawn_preview_units() -> void:
	_ensure_spawn_marker_layer()
	_clear_spawn_markers()
	_draw_spawn_markers(level_config.player_spawns, true)
	_draw_spawn_markers(level_config.enemy_spawns, false)

	for child in units_layer.get_children():
		child.queue_free()
	for spawn in level_config.player_spawns:
		if spawn != null:
			_spawn_unit_by_id(spawn.unit_id, spawn.cell)
	for spawn in level_config.enemy_spawns:
		if spawn != null:
			_spawn_unit_by_id(spawn.unit_id, spawn.cell)

func _center_camera_to_map() -> void:
	var g = _grid()
	var is_hex = level_config.map_radius > 0
	if is_hex:
		var r = g.map_radius
		var p0 = g.cell_to_world(Vector2i(-r, -r))
		var p1 = g.cell_to_world(Vector2i(r, r))
		camera.position = (p0 + p1) * 0.5
	else:
		var p0 = g.cell_to_world(Vector2i(0, 0))
		var p1 = g.cell_to_world(Vector2i(g.map_width - 1, g.map_height - 1))
		camera.position = (p0 + p1) * 0.5
	if camera.has_method("refresh_limits"):
		camera.refresh_limits()
	if camera.has_method("fit_battlefield_to_view"):
		camera.call_deferred("fit_battlefield_to_view")

func _connect_hex_projection_signal() -> void:
	if hex_grid == null or not hex_grid.has_signal("projection_rotated"):
		return
	var callback := Callable(self, "_on_hex_projection_rotated")
	if not hex_grid.is_connected("projection_rotated", callback):
		hex_grid.connect("projection_rotated", callback)

func _on_hex_projection_rotated(steps: int) -> void:
	if hex_grid == null:
		return
	# Battle units are normally present in HexGrid.unit_on_cell.  Editor preview
	# units are not, so keep the whole UnitsLayer synchronized as well.
	for unit in units_layer.get_children():
		if not "grid_pos" in unit:
			continue
		var cell: Vector2i = unit.grid_pos
		if not hex_grid.is_valid_cell(cell):
			continue
		unit.position = hex_grid.cell_to_world(cell)
		if unit.has_method("refresh_hex_projection"):
			unit.refresh_hex_projection(steps)
	_reproject_editor_markers(_spawn_marker_layer, true)
	_reproject_editor_markers(_invalid_ramp_layer, false)

func _reproject_editor_markers(layer: Node2D, is_spawn_marker: bool) -> void:
	if layer == null or not is_instance_valid(layer):
		return
	for marker in layer.get_children():
		if not marker.has_meta("projection_cell"):
			continue
		var cell: Vector2i = marker.get_meta("projection_cell")
		marker.position = hex_grid.cell_to_world(cell)
		marker.z_index = _spawn_marker_depth(cell) if is_spawn_marker else _invalid_ramp_marker_depth(cell)

func _spawn_marker_depth(cell: Vector2i) -> int:
	if hex_grid != null and level_config != null and level_config.map_radius > 0:
		return GridDepthScript.hex_tile(cell, hex_grid.get_cell_height(cell), hex_grid.hex_size) + 24
	return GridDepthScript.spawn_marker(cell)

func _invalid_ramp_marker_depth(cell: Vector2i) -> int:
	var height: int = int(_grid().get_cell_height(cell))
	if hex_grid != null and level_config != null and level_config.map_radius > 0:
		return GridDepthScript.hex_highlight(cell, height, hex_grid.hex_size) + 5
	return GridDepthScript.invalid_ramp_overlay(cell, height)

func _ensure_spawn_marker_layer() -> void:
	if _spawn_marker_layer != null and is_instance_valid(_spawn_marker_layer):
		return
	_spawn_marker_layer = Node2D.new()
	_spawn_marker_layer.name = "SpawnMarkerLayer"
	_grid().add_child(_spawn_marker_layer)
	_spawn_marker_layer.z_as_relative = false
	_spawn_marker_layer.z_index = 4000

func _ensure_invalid_ramp_layer() -> void:
	if _invalid_ramp_layer != null and is_instance_valid(_invalid_ramp_layer):
		return
	_invalid_ramp_layer = Node2D.new()
	_invalid_ramp_layer.name = "InvalidRampLayer"
	_grid().add_child(_invalid_ramp_layer)
	_invalid_ramp_layer.z_as_relative = false
	_invalid_ramp_layer.z_index = 600

func _update_connectivity_overlay() -> void:
	_grid().clear_highlights()
	if not enable_level_edit_mode:
		return
	if _show_connectivity_btn == null or not _show_connectivity_btn.button_pressed:
		return
	if level_config == null or level_config.player_spawns.is_empty():
		return
	var is_hex: bool = level_config.map_radius > 0
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, -1), Vector2i(-1, 1),
	] if is_hex else [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	]
	var visited: Dictionary = {}
	var queue: Array = []
	for spawn in level_config.player_spawns:
		if spawn == null:
			continue
		var c: Vector2i = spawn.cell
		if _grid().is_valid_cell(c) and not visited.has(c):
			visited[c] = true
			queue.append(c)
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		for dir in dirs:
			var nb: Vector2i = cur + dir
			if not _grid().is_valid_cell(nb):
				continue
			if visited.has(nb):
				continue
			if not _terrain_can_traverse(cur, nb):
				continue
			visited[nb] = true
			queue.append(nb)
	_grid().highlight_cells(visited.keys(), CONNECTIVITY_COLOR)

## Terrain-only traversal (no unit blocking), strict 4-directional + ramp rules.
func _terrain_can_traverse(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if _grid().is_obstacle_cell(to_cell):
		return false
	var to_variant = _grid().get_cell_terrain_variant(to_cell)
	if to_variant == "deep_water" or to_variant == "chasm":
		return false
	if _grid().is_ramp_cell(from_cell):
		var d: Vector2i = _grid().get_ramp_uphill_dir(from_cell)
		if to_cell != from_cell + d and to_cell != from_cell - d:
			return false
	if _grid().is_ramp_cell(to_cell):
		var d: Vector2i = _grid().get_ramp_uphill_dir(to_cell)
		if from_cell != to_cell + d and from_cell != to_cell - d:
			return false
	var from_h: int = _grid().get_cell_height(from_cell)
	var to_h: int = _grid().get_cell_height(to_cell)
	if from_h == to_h:
		return true
	if abs(from_h - to_h) == 1:
		return _grid().is_ramp_cell(from_cell) or _grid().is_ramp_cell(to_cell)
	return false

func _clear_invalid_ramp_overlays() -> void:
	if _invalid_ramp_layer == null:
		return
	for child in _invalid_ramp_layer.get_children():
		child.queue_free()

func _draw_invalid_ramp_overlays() -> void:
	_ensure_invalid_ramp_layer()
	_clear_invalid_ramp_overlays()
	if not enable_level_edit_mode:
		return
	for tile in level_config.tiles:
		if tile == null:
			continue
		if tile.tile_type != LevelTileData.TileType.RAMP:
			continue
		if not _grid().is_valid_cell(tile.cell):
			continue
		if _grid().is_ramp_cell(tile.cell):
			continue
		_draw_invalid_ramp_marker(tile)

func _draw_invalid_ramp_marker(tile) -> void:
	if _invalid_ramp_layer == null:
		return
	var marker = Node2D.new()
	marker.position = _grid().cell_to_world(tile.cell)
	marker.z_as_relative = false
	marker.z_index = _invalid_ramp_marker_depth(tile.cell)
	marker.set_meta("projection_cell", tile.cell)

	var poly = Polygon2D.new()
	poly.polygon = _build_ramp_polygon_local(_normalize_ramp_dir(tile.ramp_uphill_dir))
	poly.color = Color(0.78, 0.56, 0.28, 0.35)
	marker.add_child(poly)

	_invalid_ramp_layer.add_child(marker)

func _build_ramp_polygon_local(dir: Vector2i) -> PackedVector2Array:
	var hw = _grid().tile_width / 2.0
	var hh = _grid().tile_height / 2.0
	var v0 = Vector2(0, -hh)
	var v1 = Vector2(hw, 0)
	var v2 = Vector2(0, hh)
	var v3 = Vector2(-hw, 0)
	var step = _grid().elevation_step

	match dir:
		Vector2i(1, 0):
			return PackedVector2Array([v0, v1 - Vector2(0, step), v2 - Vector2(0, step), v3])
		Vector2i(-1, 0):
			return PackedVector2Array([v0 - Vector2(0, step), v1, v2, v3 - Vector2(0, step)])
		Vector2i(0, 1):
			return PackedVector2Array([v0, v1, v2 - Vector2(0, step), v3 - Vector2(0, step)])
		_:
			return PackedVector2Array([v0 - Vector2(0, step), v1 - Vector2(0, step), v2, v3])

func _clear_spawn_markers() -> void:
	if _spawn_marker_layer == null:
		return
	for child in _spawn_marker_layer.get_children():
		child.queue_free()

func _draw_spawn_markers(spawns: Array, is_player: bool) -> void:
	for spawn in spawns:
		if spawn == null or not _grid().is_valid_cell(spawn.cell):
			continue
		_draw_spawn_marker(spawn.cell, is_player)

func _draw_spawn_marker(cell: Vector2i, is_player: bool) -> void:
	if _spawn_marker_layer == null:
		return

	var color = PLAYER_SPAWN_MARKER_COLOR if is_player else ENEMY_SPAWN_MARKER_COLOR
	var marker = Node2D.new()
	marker.position = _grid().cell_to_world(cell)
	marker.z_as_relative = false
	marker.z_index = _spawn_marker_depth(cell)
	marker.set_meta("projection_cell", cell)

	var shape = Polygon2D.new()
	if is_player:
		shape.polygon = PackedVector2Array([
			Vector2(0, -16),
			Vector2(12, 8),
			Vector2(-12, 8),
		])
	else:
		shape.polygon = PackedVector2Array([
			Vector2(-10, -10),
			Vector2(10, -10),
			Vector2(10, 10),
			Vector2(-10, 10),
		])
	shape.color = color
	marker.add_child(shape)

	var outline = Line2D.new()
	outline.width = 2.0
	outline.default_color = Color(0.05, 0.06, 0.08, 0.95)
	if is_player:
		outline.points = PackedVector2Array([
			Vector2(0, -16),
			Vector2(12, 8),
			Vector2(-12, 8),
		])
	else:
		outline.points = PackedVector2Array([
			Vector2(-10, -10),
			Vector2(10, -10),
			Vector2(10, 10),
			Vector2(-10, 10),
		])
	outline.closed = true
	marker.add_child(outline)

	_spawn_marker_layer.add_child(marker)

func _spawn_unit_by_id(unit_id: String, grid_pos: Vector2i) -> void:
	if not _unit_data_by_id.has(unit_id):
		push_warning("Unit id not found in CSV: %s" % unit_id)
		return
	var unit = _spawn_unit(_unit_data_by_id[unit_id], grid_pos)
	if unit != null:
		unit.set_meta("unit_id", unit_id)

func _spawn_unit(unit_data, grid_pos: Vector2i):
	if not _grid().is_valid_cell(grid_pos):
		return null
	var unit = UNIT_SCENE.instantiate()
	unit.data = unit_data
	unit.grid_pos = grid_pos
	unit.elevation_level = _grid().get_cell_height(grid_pos)
	unit.hex_mode = hex_grid != null
	unit.position = _grid().cell_to_world(grid_pos)
	units_layer.add_child(unit)
	unit.z_as_relative = false
	if unit.hex_mode:
		unit.z_index = GridDepthScript.hex_unit(grid_pos, unit.elevation_level, GridDepthScript.current_hex_size)
		if unit.has_method("refresh_hex_projection"):
			unit.refresh_hex_projection(hex_grid.projection_rotation_steps)
	else:
		unit.z_index = GridDepthScript.unit(grid_pos, unit.elevation_level)
	return unit

## Debug: 清除當前所有敵方並依 enemy_ids / spawn_positions 重新生成（僅 Debug 用）
## enemy_ids 為空時，回退為 level_config.enemy_spawns 的原始設定
func debug_reset_enemies(enemy_ids: Array, spawn_positions: Array) -> void:
	var ids: Array = enemy_ids
	var positions: Array = spawn_positions

	# 空 ids = 使用關卡原始配置
	if ids.is_empty() and level_config != null:
		ids = []
		positions = []
		for spawn in level_config.enemy_spawns:
			if spawn != null:
				ids.append(spawn.unit_id)
				positions.append(spawn.cell)

	var new_units: Array = []
	var count: int = mini(ids.size(), positions.size())
	for i: int in range(count):
		var unit_id: String = ids[i]
		var cell: Vector2i = positions[i]
		if not _unit_data_by_id.has(unit_id):
			push_warning("[Debug] Enemy unit id not found: %s" % unit_id)
			continue
		var unit = _spawn_unit(_unit_data_by_id[unit_id], cell)
		if unit != null:
			unit.set_meta("unit_id", unit_id)
			new_units.append(unit)

	if battle_manager != null and battle_manager.has_method("debug_inject_enemies"):
		battle_manager.debug_inject_enemies(new_units)

## Debug: 回傳關卡原始敵人出生格座標列表（供 DebugEnemyResetPanel 使用）
func debug_get_original_enemy_positions() -> Array:
	if level_config == null:
		return []
	var positions: Array = []
	for spawn in level_config.enemy_spawns:
		if spawn != null:
			positions.append(spawn.cell)
	return positions

func _setup_level_editor_ui() -> void:
	var layer = CanvasLayer.new()
	add_child(layer)
	_editor_ui_layer = layer

	var panel = PanelContainer.new()
	panel.position = Vector2(12, 12)
	panel.custom_minimum_size = Vector2(340, 0)
	layer.add_child(panel)
	_editor_panel = panel

	_editor_test_exit_quick_btn = Button.new()
	_editor_test_exit_quick_btn.text = "■ 退出測試"
	_editor_test_exit_quick_btn.position = Vector2(12, 12)
	_editor_test_exit_quick_btn.visible = false
	_editor_test_exit_quick_btn.pressed.connect(_exit_editor_playtest)
	layer.add_child(_editor_test_exit_quick_btn)

	var outer_vbox = VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 0)
	panel.add_child(outer_vbox)

	# ── Drag handle / title bar ───────────────────────────────────────────────
	var header = HBoxContainer.new()
	header.custom_minimum_size = Vector2(0, 28)
	outer_vbox.add_child(header)

	var drag_btn = Button.new()
	drag_btn.text = "⠿ Level Editor"
	drag_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drag_btn.flat = true
	drag_btn.button_down.connect(func() -> void:
		_panel_dragging = true
		_panel_drag_offset = get_viewport().get_mouse_position() - _editor_panel.position
	)
	header.add_child(drag_btn)

	_collapse_btn = Button.new()
	_collapse_btn.text = "▼"
	_collapse_btn.custom_minimum_size = Vector2(30, 0)
	_collapse_btn.flat = true
	_collapse_btn.pressed.connect(_toggle_editor_panel_collapse)
	header.add_child(_collapse_btn)

	# ── Scrollable content ────────────────────────────────────────────────────
	var scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(328, 488)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer_vbox.add_child(scroll)
	_scroll_container = scroll

	var root = VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 6)
	scroll.add_child(root)

	var title = Label.new()
	title.text = "Level Editor Mode"
	title.add_theme_font_size_override("font_size", 16)
	root.add_child(title)

	var mode_row = HBoxContainer.new()
	root.add_child(mode_row)
	var mode_label = Label.new()
	mode_label.text = "Mode"
	mode_row.add_child(mode_label)
	_editor_mode_option = OptionButton.new()
	_editor_mode_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_mode_option.add_item("Tile")
	_editor_mode_option.add_item("Player Spawn")
	_editor_mode_option.add_item("Enemy Spawn")
	_editor_mode_option.add_item("Surface")
	_editor_mode_option.add_item("Object")
	_editor_mode_option.add_item("Prefab")
	_editor_mode_option.select(editor_mode)
	_editor_mode_option.item_selected.connect(_on_editor_mode_selected)
	mode_row.add_child(_editor_mode_option)

	var unit_row = HBoxContainer.new()
	_editor_unit_row = unit_row
	root.add_child(unit_row)
	var unit_label = Label.new()
	unit_label.text = "Unit"
	unit_row.add_child(unit_label)
	_editor_unit_option = OptionButton.new()
	_editor_unit_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var unit_ids: Array[String] = []
	for id in _unit_data_by_id.keys():
		unit_ids.append(String(id))
	unit_ids.sort()
	for id in unit_ids:
		_editor_unit_option.add_item(id)
	if _editor_unit_option.item_count > 0:
		if brush_unit_id.is_empty():
			brush_unit_id = _editor_unit_option.get_item_text(0)
		var selected = unit_ids.find(brush_unit_id)
		_editor_unit_option.select(maxi(0, selected))
	_editor_unit_option.item_selected.connect(func(index: int): brush_unit_id = _editor_unit_option.get_item_text(index))
	unit_row.add_child(_editor_unit_option)

	var object_row = HBoxContainer.new()
	_editor_object_row = object_row
	root.add_child(object_row)
	var object_label = Label.new()
	object_label.text = "Object"
	object_row.add_child(object_label)
	_editor_object_type_option = OptionButton.new()
	_editor_object_type_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_object_type_option.add_item("tree")
	_editor_object_type_option.add_item("rock")
	_editor_object_type_option.add_item("building")
	_editor_object_type_option.select(brush_object_type)
	_editor_object_type_option.item_selected.connect(func(index: int): brush_object_type = index)
	object_row.add_child(_editor_object_type_option)

	# ── Prefab row ────────────────────────────────────────────
	var prefab_vbox = VBoxContainer.new()
	prefab_vbox.add_theme_constant_override("separation", 4)
	_editor_prefab_row = prefab_vbox
	root.add_child(prefab_vbox)

	var prefab_dir_row = HBoxContainer.new()
	prefab_vbox.add_child(prefab_dir_row)
	var prefab_dir_lbl = Label.new()
	prefab_dir_lbl.text = "Prefab Dir"
	prefab_dir_row.add_child(prefab_dir_lbl)
	_editor_prefab_dir_input = LineEdit.new()
	_editor_prefab_dir_input.text = "res://resources/levels/"
	_editor_prefab_dir_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_prefab_dir_input.placeholder_text = "res://resources/levels/"
	prefab_dir_row.add_child(_editor_prefab_dir_input)
	var prefab_scan_btn = Button.new()
	prefab_scan_btn.text = "Scan"
	prefab_scan_btn.pressed.connect(func(): _scan_prefab_dir(_editor_prefab_dir_input.text))
	prefab_dir_row.add_child(prefab_scan_btn)

	_editor_prefab_option = OptionButton.new()
	_editor_prefab_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_prefab_option.item_selected.connect(func(i: int):
		if i >= 0 and i < _scanned_prefab_files.size():
			brush_prefab_path = _scanned_prefab_files[i]
	)
	prefab_vbox.add_child(_editor_prefab_option)
	_scan_prefab_dir(_editor_prefab_dir_input.text)

	var surface_row = HBoxContainer.new()
	_editor_surface_row = surface_row
	root.add_child(surface_row)
	var surface_label = Label.new()
	surface_label.text = "Surface"
	surface_row.add_child(surface_label)
	_editor_surface_option = OptionButton.new()
	_editor_surface_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var surface_ids = _get_available_surface_ids()
	if brush_surface_id.strip_edges().is_empty():
		brush_surface_id = "none"
	for surface_id in surface_ids:
		_editor_surface_option.add_item(surface_id)
	var selected_surface = surface_ids.find(brush_surface_id)
	_editor_surface_option.select(maxi(0, selected_surface))
	_editor_surface_option.item_selected.connect(func(index: int): brush_surface_id = _editor_surface_option.get_item_text(index))
	surface_row.add_child(_editor_surface_option)

	var height_row = HBoxContainer.new()
	_editor_height_row = height_row
	root.add_child(height_row)
	var height_label = Label.new()
	height_label.text = "Height"
	height_row.add_child(height_label)
	_editor_height_input = SpinBox.new()
	_editor_height_input.min_value = -1
	_editor_height_input.max_value = 6
	_editor_height_input.step = 1
	_editor_height_input.value = brush_height
	_editor_height_input.value_changed.connect(func(v: float): brush_height = int(v))
	height_row.add_child(_editor_height_input)

	var type_row = HBoxContainer.new()
	_editor_tile_type_row = type_row
	root.add_child(type_row)
	var type_label = Label.new()
	type_label.text = "Tile Type"
	type_row.add_child(type_label)
	_editor_tile_type_option = OptionButton.new()
	_editor_tile_type_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_tile_type_option.add_item("normal")
	_editor_tile_type_option.add_item("obstacle")
	_editor_tile_type_option.add_item("ramp")
	_editor_tile_type_option.select(brush_tile_type)
	_editor_tile_type_option.item_selected.connect(func(index: int):
		brush_tile_type = index
		_update_editor_ui_visibility()
	)
	type_row.add_child(_editor_tile_type_option)

	var terrain_row = HBoxContainer.new()
	_editor_terrain_variant_row = terrain_row
	root.add_child(terrain_row)
	var terrain_label = Label.new()
	terrain_label.text = "Terrain"
	terrain_row.add_child(terrain_label)
	_editor_terrain_variant_option = OptionButton.new()
	_editor_terrain_variant_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var terrain_variants = _get_available_terrain_variants()
	for terrain_variant in terrain_variants:
		_editor_terrain_variant_option.add_item(terrain_variant)
	var selected_terrain_variant = terrain_variants.find(brush_terrain_variant)
	_editor_terrain_variant_option.select(maxi(0, selected_terrain_variant))
	_editor_terrain_variant_option.item_selected.connect(_on_terrain_variant_selected)
	terrain_row.add_child(_editor_terrain_variant_option)

	var ramp_row = HBoxContainer.new()
	_editor_ramp_row = ramp_row
	root.add_child(ramp_row)
	var ramp_label = Label.new()
	ramp_label.text = "Ramp Dir"
	ramp_row.add_child(ramp_label)
	_editor_ramp_dir_option = OptionButton.new()
	_editor_ramp_dir_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_ramp_dir_option.add_item("(1,0)")
	_editor_ramp_dir_option.add_item("(-1,0)")
	_editor_ramp_dir_option.add_item("(0,1)")
	_editor_ramp_dir_option.add_item("(0,-1)")
	_editor_ramp_dir_option.item_selected.connect(_on_ramp_dir_selected)
	ramp_row.add_child(_editor_ramp_dir_option)
	_sync_ramp_dir_selection()

	var button_row = HBoxContainer.new()
	root.add_child(button_row)

	var save_btn = Button.new()
	save_btn.text = "Save Config"
	save_btn.pressed.connect(_save_level_config)
	button_row.add_child(save_btn)

	var reload_btn = Button.new()
	reload_btn.text = "Reload Config"
	reload_btn.pressed.connect(_reload_level_config)
	button_row.add_child(reload_btn)

	_editor_playtest_btn = Button.new()
	_editor_playtest_btn.text = "▶ 立即測試"
	_editor_playtest_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_playtest_btn.pressed.connect(_enter_editor_playtest)
	root.add_child(_editor_playtest_btn)

	var help = Label.new()
	_editor_help_label = help
	help.text = "Left Click: paint/place  |  Right Click: erase  |  Shift your brush with panel controls"
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(help)

	_build_random_gen_section(root)
	_update_editor_ui_visibility()
	_update_playtest_ui_state()

func _update_playtest_ui_state() -> void:
	if _editor_playtest_btn != null:
		_editor_playtest_btn.disabled = _editor_is_playtesting
	if _editor_panel != null:
		_editor_panel.visible = not _editor_is_playtesting
	if _editor_test_exit_quick_btn != null:
		_editor_test_exit_quick_btn.visible = _editor_is_playtesting

func _clear_units_and_occupancy() -> void:
	for child in units_layer.get_children():
		if is_instance_valid(child):
			child.free()
	for x in range(_grid().map_width):
		for y in range(_grid().map_height):
			var cell = Vector2i(x, y)
			if _grid().is_valid_cell(cell):
				_grid().set_unit_on_cell(cell, null)

func _enter_editor_playtest() -> void:
	if _editor_is_playtesting:
		return
	if level_config == null:
		push_warning("[Editor] No level_config to test.")
		return
	if level_config.player_spawns.is_empty():
		push_warning("[Editor] Add at least one player spawn before testing.")
		return
	if level_config.enemy_spawns.is_empty():
		push_warning("[Editor] Add at least one enemy spawn before testing.")
		return

	_editor_is_playtesting = true
	_update_playtest_ui_state()

	_grid().clear_highlights()
	_clear_units_and_occupancy()
	_spawn_units_from_config()

	if input_handler != null:
		input_handler.set_process_unhandled_input(true)
	if battle_ui != null:
		battle_ui.visible = true
		battle_ui.battle_manager = battle_manager
		battle_ui.debug_enemy_reset_provider = Callable(self, "debug_reset_enemies")
		battle_ui.debug_enemy_position_provider = Callable(self, "debug_get_original_enemy_positions")
	battle_manager.start_battle()

func _exit_editor_playtest() -> void:
	if not _editor_is_playtesting:
		return

	_editor_is_playtesting = false
	_update_playtest_ui_state()

	if battle_manager != null and battle_manager.has_method("abort_battle"):
		battle_manager.abort_battle()
	if input_handler != null:
		input_handler.set_process_unhandled_input(false)
	if battle_ui != null:
		battle_ui.visible = false

	_grid().clear_highlights()
	_clear_units_and_occupancy()
	_apply_level_and_redraw()
	_refresh_spawn_preview_units()

func _on_editor_mode_selected(index: int) -> void:
	editor_mode = index
	_update_editor_ui_visibility()

func _update_editor_ui_visibility() -> void:
	if _editor_unit_row == null:
		return

	var is_tile_mode = editor_mode == 0
	var is_player_spawn_mode = editor_mode == 1
	var is_enemy_spawn_mode = editor_mode == 2
	var is_surface_mode = editor_mode == 3
	var is_object_mode = editor_mode == 4
	var is_prefab_mode = editor_mode == 5
	var is_spawn_mode = is_player_spawn_mode or is_enemy_spawn_mode

	_editor_unit_row.visible = is_spawn_mode
	_editor_object_row.visible = is_object_mode
	_editor_prefab_row.visible = is_prefab_mode
	_editor_surface_row.visible = is_tile_mode or is_surface_mode
	_editor_height_row.visible = is_tile_mode
	_editor_tile_type_row.visible = is_tile_mode
	_editor_terrain_variant_row.visible = is_tile_mode
	_editor_ramp_row.visible = is_tile_mode and brush_tile_type == LevelTileData.TileType.RAMP

	if _editor_help_label != null:
		if is_tile_mode:
			_editor_help_label.text = "Tile Mode: Left Click paint | Right Click erase tile override"
		elif is_surface_mode:
			_editor_help_label.text = "Surface Mode: Left Click paint surface | Right Click clear surface"
		elif is_player_spawn_mode:
			_editor_help_label.text = "Player Spawn Mode: Left Click place/move | Right Click remove"
		elif is_object_mode:
			_editor_help_label.text = "Object Mode: Left Click place object | Right Click remove object"
		elif is_prefab_mode:
			_editor_help_label.text = "Prefab Mode: Scan dir, select prefab, Left Click to stamp at cell (centered)"
		else:
			_editor_help_label.text = "Enemy Spawn Mode: Left Click place/move | Right Click remove"

func _get_available_surface_ids() -> Array[String]:
	var ids: Array[String] = ["none"]
	var dir = DirAccess.open("res://resources/surfaces")
	if dir == null:
		return ids
	var files = dir.get_files()
	files.sort()
	for file in files:
		if not file.begins_with("surface_"):
			continue
		if not file.ends_with(".tres"):
			continue
		var surface_id = file.trim_prefix("surface_").trim_suffix(".tres")
		if not surface_id.is_empty() and not ids.has(surface_id):
			ids.append(surface_id)
	return ids

func _get_available_terrain_variants() -> Array[String]:
	return [
		"plains",
		"brush",
		"sand",
		"swamp",
		"deep_water",
		"chasm",
		"wall",
		"mountain",
	]

func _on_ramp_dir_selected(index: int) -> void:
	match index:
		0:
			brush_ramp_uphill_dir = Vector2i(1, 0)
		1:
			brush_ramp_uphill_dir = Vector2i(-1, 0)
		2:
			brush_ramp_uphill_dir = Vector2i(0, 1)
		3:
			brush_ramp_uphill_dir = Vector2i(0, -1)

func _on_terrain_variant_selected(index: int) -> void:
	if _editor_terrain_variant_option == null:
		return
	brush_terrain_variant = _editor_terrain_variant_option.get_item_text(index)

func _sync_ramp_dir_selection() -> void:
	if _editor_ramp_dir_option == null:
		return
	var idx = 0
	if brush_ramp_uphill_dir == Vector2i(-1, 0):
		idx = 1
	elif brush_ramp_uphill_dir == Vector2i(0, 1):
		idx = 2
	elif brush_ramp_uphill_dir == Vector2i(0, -1):
		idx = 3
	_editor_ramp_dir_option.select(idx)

func _save_level_config() -> void:
	if level_config.resource_path.is_empty():
		push_warning("Level config has no resource_path, cannot save")
		return
	var err = ResourceSaver.save(level_config, level_config.resource_path)
	if err != OK:
		push_error("Failed to save level config: %s (error=%d)" % [level_config.resource_path, err])
		return
	print("Level config saved: %s" % level_config.resource_path)

func _reload_level_config() -> void:
	if level_config.resource_path.is_empty():
		return
	var reloaded = ResourceLoader.load(level_config.resource_path)
	if reloaded == null:
		push_error("Failed to reload level config: %s" % level_config.resource_path)
		return
	level_config = reloaded
	_apply_level_and_redraw()
	_refresh_spawn_preview_units()

func _toggle_editor_panel_collapse() -> void:
	_panel_collapsed = not _panel_collapsed
	if _scroll_container != null:
		_scroll_container.visible = not _panel_collapsed
	_editor_panel.custom_minimum_size = Vector2(340, 0)
	if _collapse_btn != null:
		_collapse_btn.text = "▶" if _panel_collapsed else "▼"

# ── Random Map Generator UI ───────────────────────────────────────────────────

func _build_random_gen_section(root: VBoxContainer) -> void:
	RandomGenSectionScript.build_random_gen_section(self, root)

# ── Shared generator configurator ─────────────────────────────────────────────
# ── Enemy ID builder ──────────────────────────────────────────────────────────

## Build a randomised list of enemy unit IDs of `count` length, allowing repeats.
## Pool is all units with team == 1 found in _unit_data_by_id.
func _build_random_enemy_ids(count: int) -> Array[String]:
	return RandomGenLogicScript.build_random_enemy_ids(self, count)

func _get_selected_difficulty_index() -> int:
	return RandomGenLogicScript.get_selected_difficulty_index(self)

func _filter_existing_unit_ids(ids: Array[String]) -> Array[String]:
	return RandomGenLogicScript.filter_existing_unit_ids(self, ids)

func _build_enemy_template(frontline: Array[String], skirmish: Array[String], ranged: Array[String], artillery: Array[String], roles: Array[String], count: int) -> Array[String]:
	return RandomGenLogicScript.build_enemy_template(frontline, skirmish, ranged, artillery, roles, count)

# ── Shared generator configurator ─────────────────────────────────────────────

func _configure_generator(gen) -> void:
	RandomGenLogicScript.configure_generator(self, gen)

# ── Action implementations ────────────────────────────────────────────────────

func _generate_terrain_only() -> void:
	RandomGenLogicScript.generate_terrain_only(self)

func _randomize_surfaces_only() -> void:
	RandomGenLogicScript.randomize_surfaces_only(self)

func _place_ramps_only() -> void:
	RandomGenLogicScript.place_ramps_only(self)

func _generate_and_apply_random_map() -> void:
	RandomGenLogicScript.generate_and_apply_random_map(self)
