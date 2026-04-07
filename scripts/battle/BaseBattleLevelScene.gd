## BaseBattleLevelScene.gd -- Shared level scene bootstrap with optional live config editor.

class_name BaseBattleLevelScene
extends Node2D

@onready var EventBus: Node = get_node("/root/EventBus")
@onready var battle_manager: Node = $BattleManager
@onready var iso_grid = $BattleManager/IsoGrid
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

@export var level_config: LevelConfigData
@export var enable_level_edit_mode: bool = false
@export_enum("tile", "player_spawn", "enemy_spawn", "surface") var editor_mode: int = 0
@export_enum("normal", "obstacle", "ramp") var brush_tile_type: int = 0
@export var brush_surface_id: String = "none"
@export_enum("plains", "brush", "sand", "swamp", "deep_water", "chasm", "wall", "mountain") var brush_terrain_variant: String = "plains"
@export var brush_height: int = 0
@export var brush_ramp_uphill_dir: Vector2i = Vector2i(1, 0)
@export var brush_unit_id: String = ""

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

# Random-map-generator UI widgets (only created in edit mode).
var _rng_width_input: SpinBox
var _rng_height_input: SpinBox
var _rng_max_elev_input: SpinBox
var _rng_obstacle_density_input: SpinBox
var _rng_surface_coverage_input: SpinBox
var _rng_allow_obstacle_check: CheckBox
var _rng_surface_checks: Dictionary = {}

var _rng_cluster_input: SpinBox
var _rng_hill_density_input: SpinBox
var _rng_extra_ramp_input: SpinBox
var _rng_attack_dir_option: OptionButton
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
var _rng_difficulty_option: OptionButton
var _show_connectivity_btn: CheckButton

const PLAYER_SPAWN_MARKER_COLOR := Color(0.2, 0.65, 1.0, 0.9)
const ENEMY_SPAWN_MARKER_COLOR := Color(1.0, 0.35, 0.22, 0.9)
const CONNECTIVITY_COLOR := Color(0.3, 1.0, 0.45, 0.3)

func _ready() -> void:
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
	if EventBus != null and EventBus.has_method("ensure_party_loadout_state"):
		EventBus.ensure_party_loadout_state(_unit_data_by_id)
	_load_rng_settings()

	_apply_level_and_redraw()
	input_handler.grid = iso_grid
	_center_camera_to_map()

	if enable_level_edit_mode:
		if input_handler != null:
			input_handler.set_process_unhandled_input(false)
		if battle_ui != null:
			battle_ui.visible = false
		_ensure_spawn_marker_layer()
		_setup_level_editor_ui()
		_refresh_spawn_preview_units()
		return
	elif input_handler != null:
		input_handler.set_process_unhandled_input(true)

	_spawn_units_from_config()
	_apply_runtime_combat_init_payload()
	battle_ui.battle_manager = battle_manager
	battle_manager.start_battle()

func _consume_runtime_combat_init_payload() -> void:
	_runtime_combat_init_payload.clear()
	if EventBus == null or not EventBus.has_method("consume_pending_combat_init_payload"):
		return
	var payload: Variant = EventBus.consume_pending_combat_init_payload()
	if typeof(payload) != TYPE_DICTIONARY:
		return
	_runtime_combat_init_payload = payload

func _apply_runtime_party_unit_states(raw_states: Variant) -> void:
	if typeof(raw_states) != TYPE_DICTIONARY:
		return
	for unit_id_variant in raw_states.keys():
		var unit_id := String(unit_id_variant).strip_edges().to_lower()
		if unit_id.is_empty() or not _unit_data_by_id.has(unit_id):
			continue
		var state_raw: Variant = raw_states[unit_id_variant]
		if typeof(state_raw) != TYPE_DICTIONARY:
			continue
		var original: UnitData = _unit_data_by_id[unit_id]
		if original == null:
			continue
		var copy: UnitData = original.duplicate(true)
		var state: Dictionary = state_raw
		var stat_bonus: Dictionary = state.get("stat_bonus", {})
		copy.max_hp += int(stat_bonus.get("max_hp", 0))
		copy.attack += int(stat_bonus.get("attack", 0))
		copy.defense += int(stat_bonus.get("defense", 0))
		copy.move_range += int(stat_bonus.get("move_range", 0))
		copy.speed += int(stat_bonus.get("speed", 0))
		copy.str_stat += int(stat_bonus.get("str", 0))
		copy.dex_stat += int(stat_bonus.get("dex", 0))
		copy.con_stat += int(stat_bonus.get("con", 0))
		copy.int_stat += int(stat_bonus.get("int", 0))
		copy.wis_stat += int(stat_bonus.get("wis", 0))
		copy.cha_stat += int(stat_bonus.get("cha", 0))
		var bonus_skill_ids: Variant = state.get("bonus_skill_ids", [])
		if typeof(bonus_skill_ids) == TYPE_ARRAY:
			for raw_skill_id in bonus_skill_ids:
				var skill_id := String(raw_skill_id).strip_edges().to_lower()
				if skill_id == "":
					continue
				var skill = SkillDataCsvLoader.load_skill(skill_id)
				if skill != null:
					copy.equipment_skills.append(skill)
		_unit_data_by_id[unit_id] = copy

func _inject_runtime_unit_data(raw_units: Variant) -> void:
	if typeof(raw_units) != TYPE_DICTIONARY:
		return
	for unit_id_variant in raw_units.keys():
		var unit_id := String(unit_id_variant).strip_edges().to_lower()
		if unit_id == "":
			continue
		var raw_data: Variant = raw_units[unit_id_variant]
		if typeof(raw_data) != TYPE_DICTIONARY:
			continue
		var unit_data: UnitData = _deserialize_runtime_unit_data(raw_data as Dictionary)
		if unit_data != null:
			_unit_data_by_id[unit_id] = unit_data

func _deserialize_runtime_unit_data(raw: Dictionary):
	var unit_data := UnitData.new()
	unit_data.unit_name = String(raw.get("unit_name", "Recruit"))
	unit_data.unit_name_key = ""
	unit_data.class_id = String(raw.get("class_id", ""))
	unit_data.team = int(raw.get("team", 0))
	unit_data.max_hp = int(raw.get("max_hp", 72))
	unit_data.attack = int(raw.get("attack", 12))
	unit_data.defense = int(raw.get("defense", 3))
	unit_data.move_range = int(raw.get("move_range", 4))
	unit_data.attack_range = int(raw.get("attack_range", 1))
	unit_data.jump_height = int(raw.get("jump_height", 2))
	unit_data.max_ap = int(raw.get("max_ap", 6))
	unit_data.ap_per_turn = int(raw.get("ap_per_turn", 4))
	unit_data.move_ap_cost = int(raw.get("move_ap_cost", 1))
	unit_data.move_rate = int(raw.get("move_rate", 1))
	unit_data.speed = int(raw.get("speed", 10))
	unit_data.str_stat = int(raw.get("str", 8))
	unit_data.dex_stat = int(raw.get("dex", 8))
	unit_data.con_stat = int(raw.get("con", 8))
	unit_data.int_stat = int(raw.get("int", 8))
	unit_data.wis_stat = int(raw.get("wis", 8))
	unit_data.cha_stat = int(raw.get("cha", 8))
	var raw_skill_ids: Variant = raw.get("skill_ids", [])
	if typeof(raw_skill_ids) == TYPE_ARRAY:
		for raw_skill_id in raw_skill_ids:
			var skill_id := String(raw_skill_id).strip_edges().to_lower()
			if skill_id == "":
				continue
			var skill = SkillDataCsvLoader.load_skill(skill_id)
			if skill != null:
				unit_data.skills.append(skill)
	var inventory := Inventory.new()
	var raw_items: Variant = raw.get("inventory_items", [])
	if typeof(raw_items) == TYPE_ARRAY:
		for raw_item in raw_items:
			var item_id := String(raw_item).strip_edges().to_lower()
			if item_id != "":
				inventory.add_item(item_id)
	var raw_slots: Variant = raw.get("equipped_slots", {})
	if typeof(raw_slots) == TYPE_DICTIONARY:
		inventory.equipped_slots = (raw_slots as Dictionary).duplicate(true)
	unit_data.inventory = inventory
	return unit_data

func _apply_runtime_combat_init_payload() -> void:
	if _runtime_combat_init_payload.is_empty():
		return
	_apply_runtime_surfaces(_runtime_combat_init_payload.get("preplaced_surfaces", []))
	_apply_runtime_unit_modifiers(_runtime_combat_init_payload.get("initial_unit_modifiers", []))
	_apply_runtime_player_ap_bonus(int(_runtime_combat_init_payload.get("player_ap_bonus", 0)))
	var note := String(_runtime_combat_init_payload.get("note", "")).strip_edges()
	if not note.is_empty():
		print("[CombatInit] %s" % note)

func _apply_runtime_surfaces(raw_surfaces: Variant) -> void:
	if typeof(raw_surfaces) != TYPE_ARRAY:
		return
	var applied := 0
	for placement_raw in raw_surfaces:
		if typeof(placement_raw) != TYPE_DICTIONARY:
			continue
		var placement: Dictionary = placement_raw
		var surface_id := String(placement.get("surface_id", "")).strip_edges()
		if surface_id.is_empty():
			continue
		var cell := _parse_payload_cell(placement.get("cell", null))
		if not iso_grid.is_valid_cell(cell):
			continue
		var duration_rounds := int(placement.get("duration_rounds", -1))
		iso_grid.set_cell_surface(cell, surface_id, true, duration_rounds)
		applied += 1
	if applied > 0:
		iso_grid.draw_base_map()
		print("[CombatInit] Applied %d preplaced surfaces" % applied)

func _apply_runtime_unit_modifiers(raw_modifiers: Variant) -> void:
	if typeof(raw_modifiers) != TYPE_ARRAY:
		return
	for modifier_raw in raw_modifiers:
		if typeof(modifier_raw) != TYPE_DICTIONARY:
			continue
		_apply_runtime_unit_modifier(modifier_raw)

func _apply_runtime_unit_modifier(modifier: Dictionary) -> void:
	var team := int(modifier.get("team", 1))
	var max_targets := int(modifier.get("max_targets", -1))
	var hp_delta := int(modifier.get("hp_delta", 0))
	var ap_delta := int(modifier.get("ap_delta", 0))
	var wet_rounds := int(modifier.get("wet_rounds", 0))
	var status_text := String(modifier.get("status_text", "")).strip_edges()

	var candidates: Array = []
	for child in units_layer.get_children():
		if child == null or not is_instance_valid(child):
			continue
		if not child.is_alive:
			continue
		if child.data == null or int(child.data.team) != team:
			continue
		candidates.append(child)

	if candidates.is_empty():
		return

	var affected := 0
	for unit in candidates:
		if max_targets >= 0 and affected >= max_targets:
			break
		_apply_unit_runtime_delta(unit, hp_delta, ap_delta, wet_rounds, status_text)
		affected += 1

func _apply_unit_runtime_delta(unit, hp_delta: int, ap_delta: int, wet_rounds: int, status_text: String) -> void:
	if hp_delta < 0:
		unit.take_damage(abs(hp_delta), false)
	elif hp_delta > 0:
		unit.heal(hp_delta)

	if ap_delta != 0:
		var old_ap: int = unit.current_ap
		unit.current_ap = clampi(unit.current_ap + ap_delta, 0, int(unit.data.max_ap))
		EventBus.unit_ap_changed.emit(unit, old_ap, unit.current_ap)
		if unit.has_method("_update_ap_label"):
			unit._update_ap_label()

	if wet_rounds > 0:
		unit.wet_rounds = maxi(unit.wet_rounds, wet_rounds)
		if unit.has_method("_update_status_icons"):
			unit._update_status_icons()

	if not status_text.is_empty() and unit.has_method("show_status_text"):
		unit.show_status_text(status_text)

func _apply_runtime_player_ap_bonus(ap_bonus: int) -> void:
	if ap_bonus <= 0:
		return
	var granted := 0
	for child in units_layer.get_children():
		if child == null or not is_instance_valid(child):
			continue
		if child.data == null or int(child.data.team) != 0:
			continue
		var old_ap: int = child.current_ap
		child.current_ap = clampi(child.current_ap + ap_bonus, 0, int(child.data.max_ap))
		EventBus.unit_ap_changed.emit(child, old_ap, child.current_ap)
		if child.has_method("_update_ap_label"):
			child._update_ap_label()
		granted += 1
	if granted > 0:
		print("[CombatInit] Granted +%d AP to %d player units" % [ap_bonus, granted])

func _parse_payload_cell(raw_cell: Variant) -> Vector2i:
	if typeof(raw_cell) == TYPE_VECTOR2I:
		return raw_cell
	if typeof(raw_cell) == TYPE_ARRAY:
		var arr: Array = raw_cell
		if arr.size() >= 2:
			return Vector2i(int(arr[0]), int(arr[1]))
	if typeof(raw_cell) == TYPE_DICTIONARY:
		var dict: Dictionary = raw_cell
		return Vector2i(int(dict.get("x", 0)), int(dict.get("y", 0)))
	return Vector2i(-9999, -9999)

func _load_rng_settings() -> void:
	# Fallback defaults if config file is missing or malformed.
	var labels: Array = ["Easy", "Normal", "Hard", "V.Hard"]
	var counts: Array = [2, 3, 4, 5]
	var default_idx: int = 1

	var cfg := ConfigFile.new()
	var err: int = cfg.load(RNG_SETTINGS_CFG)
	if err == OK:
		var cfg_labels: Array = cfg.get_value("difficulty", "labels", labels)
		var cfg_counts: Array = cfg.get_value("difficulty", "enemy_counts", counts)
		default_idx = int(cfg.get_value("difficulty", "default_index", default_idx))
		if cfg_labels.size() == cfg_counts.size() and not cfg_labels.is_empty():
			labels = cfg_labels
			counts = cfg_counts
	else:
		push_warning("[RNG] Could not load settings file: %s" % RNG_SETTINGS_CFG)

	_rng_difficulty_defs.clear()
	for i in range(mini(labels.size(), counts.size())):
		var label: String = String(labels[i]).strip_edges()
		var count: int = maxi(0, int(counts[i]))
		if label.is_empty():
			continue
		_rng_difficulty_defs.append({"label": label, "count": count})

	if _rng_difficulty_defs.is_empty():
		_rng_difficulty_defs = [
			{"label": "Easy", "count": 2},
			{"label": "Normal", "count": 3},
			{"label": "Hard", "count": 4},
			{"label": "V.Hard", "count": 5},
		]

	_rng_default_difficulty_idx = clampi(default_idx, 0, _rng_difficulty_defs.size() - 1)

func _get_selected_enemy_count() -> int:
	if _rng_difficulty_defs.is_empty():
		return 3
	if _rng_difficulty_option == null:
		return int(_rng_difficulty_defs[_rng_default_difficulty_idx]["count"])
	var idx: int = clampi(_rng_difficulty_option.get_selected(), 0, _rng_difficulty_defs.size() - 1)
	return int(_rng_difficulty_defs[idx]["count"])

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
	if not iso_grid.is_valid_cell(cell):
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
	var local_pos = iso_grid.to_local(get_global_mouse_position())
	return iso_grid.world_to_cell(local_pos)

func _apply_editor_action(cell: Vector2i) -> void:
	if editor_mode == 0:
		_paint_tile(cell)
		_apply_level_and_redraw()
		return

	if editor_mode == 3:
		_paint_surface(cell, brush_surface_id)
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
		# Erasing in tile mode now means hard reset to neutral baseline.
		# This avoids revealing legacy region defaults (e.g. mud/oil strips).
		_set_tile_override(cell, LevelTileData.TileType.NORMAL, 0, "none", "plains", Vector2i(1, 0))
		_apply_level_and_redraw()
		return

	if editor_mode == 3:
		_paint_surface(cell, "none")
		_apply_level_and_redraw()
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
		clampi(brush_height, -1, 3),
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
		return clampi(tile.height, -1, 3)
	if iso_grid != null and iso_grid.is_valid_cell(cell):
		return clampi(iso_grid.get_cell_height(cell), -1, 3)
	return clampi(brush_height, -1, 3)

func _get_effective_tile_type(cell: Vector2i) -> int:
	var tile = _find_tile_override(cell)
	if tile != null:
		return tile.tile_type
	if iso_grid != null and iso_grid.is_valid_cell(cell):
		if iso_grid.is_ramp_cell(cell):
			return LevelTileData.TileType.RAMP
		if iso_grid.is_obstacle_cell(cell):
			return LevelTileData.TileType.OBSTACLE
	return LevelTileData.TileType.NORMAL

func _get_effective_terrain_variant(cell: Vector2i) -> String:
	var tile = _find_tile_override(cell)
	if tile != null:
		return tile.terrain_variant
	if iso_grid != null and iso_grid.is_valid_cell(cell):
		return iso_grid.get_cell_terrain_variant(cell)
	return "plains"

func _get_effective_ramp_dir(cell: Vector2i) -> Vector2i:
	var tile = _find_tile_override(cell)
	if tile != null and tile.tile_type == LevelTileData.TileType.RAMP:
		return _normalize_ramp_dir(tile.ramp_uphill_dir)
	if iso_grid != null and iso_grid.is_valid_cell(cell) and iso_grid.is_ramp_cell(cell):
		return _normalize_ramp_dir(iso_grid.get_ramp_uphill_dir(cell))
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
	var resolved_height = clampi(height, -1, 3)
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
	LevelConfigRuntimeScript.apply_to_grid(iso_grid, level_config)
	iso_grid.draw_base_map()
	_draw_invalid_ramp_overlays()
	_update_connectivity_overlay()

func _spawn_units_from_config() -> void:
	for spawn in level_config.player_spawns:
		if spawn != null:
			_spawn_unit_by_id(spawn.unit_id, spawn.cell)
	for spawn in level_config.enemy_spawns:
		if spawn != null:
			_spawn_unit_by_id(spawn.unit_id, spawn.cell)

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
	var p0 = iso_grid.cell_to_world(Vector2i(0, 0))
	var p1 = iso_grid.cell_to_world(Vector2i(iso_grid.map_width - 1, iso_grid.map_height - 1))
	camera.position = (p0 + p1) * 0.5
	if camera.has_method("refresh_limits"):
		camera.refresh_limits()

func _ensure_spawn_marker_layer() -> void:
	if _spawn_marker_layer != null and is_instance_valid(_spawn_marker_layer):
		return
	_spawn_marker_layer = Node2D.new()
	_spawn_marker_layer.name = "SpawnMarkerLayer"
	iso_grid.add_child(_spawn_marker_layer)
	_spawn_marker_layer.z_as_relative = false
	_spawn_marker_layer.z_index = 9999

func _ensure_invalid_ramp_layer() -> void:
	if _invalid_ramp_layer != null and is_instance_valid(_invalid_ramp_layer):
		return
	_invalid_ramp_layer = Node2D.new()
	_invalid_ramp_layer.name = "InvalidRampLayer"
	iso_grid.add_child(_invalid_ramp_layer)
	_invalid_ramp_layer.z_as_relative = false
	_invalid_ramp_layer.z_index = 600

func _update_connectivity_overlay() -> void:
	iso_grid.clear_highlights()
	if not enable_level_edit_mode:
		return
	if _show_connectivity_btn == null or not _show_connectivity_btn.button_pressed:
		return
	if level_config == null or level_config.player_spawns.is_empty():
		return
	var dirs_4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var visited: Dictionary = {}
	var queue: Array = []
	for spawn in level_config.player_spawns:
		if spawn == null:
			continue
		var c: Vector2i = spawn.cell
		if iso_grid.is_valid_cell(c) and not visited.has(c):
			visited[c] = true
			queue.append(c)
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		for dir in dirs_4:
			var nb: Vector2i = cur + dir
			if not iso_grid.is_valid_cell(nb):
				continue
			if visited.has(nb):
				continue
			if not _terrain_can_traverse(cur, nb):
				continue
			visited[nb] = true
			queue.append(nb)
	iso_grid.highlight_cells(visited.keys(), CONNECTIVITY_COLOR)

## Terrain-only traversal (no unit blocking), strict 4-directional + ramp rules.
func _terrain_can_traverse(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if iso_grid.is_obstacle_cell(to_cell):
		return false
	var to_variant = iso_grid.get_cell_terrain_variant(to_cell)
	if to_variant == "deep_water" or to_variant == "chasm":
		return false
	if iso_grid.is_ramp_cell(from_cell):
		var d: Vector2i = iso_grid.get_ramp_uphill_dir(from_cell)
		if to_cell != from_cell + d and to_cell != from_cell - d:
			return false
	if iso_grid.is_ramp_cell(to_cell):
		var d: Vector2i = iso_grid.get_ramp_uphill_dir(to_cell)
		if from_cell != to_cell + d and from_cell != to_cell - d:
			return false
	var from_h: int = iso_grid.get_cell_height(from_cell)
	var to_h: int = iso_grid.get_cell_height(to_cell)
	if from_h == to_h:
		return true
	if abs(from_h - to_h) == 1:
		return iso_grid.is_ramp_cell(from_cell) or iso_grid.is_ramp_cell(to_cell)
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
		if not iso_grid.is_valid_cell(tile.cell):
			continue
		if iso_grid.is_ramp_cell(tile.cell):
			continue
		_draw_invalid_ramp_marker(tile)

func _draw_invalid_ramp_marker(tile) -> void:
	if _invalid_ramp_layer == null:
		return
	var marker = Node2D.new()
	marker.position = iso_grid.cell_to_world(tile.cell)
	marker.z_as_relative = false
	marker.z_index = GridDepthScript.invalid_ramp_overlay(tile.cell, iso_grid.get_cell_height(tile.cell))

	var poly = Polygon2D.new()
	poly.polygon = _build_ramp_polygon_local(_normalize_ramp_dir(tile.ramp_uphill_dir))
	poly.color = Color(0.78, 0.56, 0.28, 0.35)
	marker.add_child(poly)

	_invalid_ramp_layer.add_child(marker)

func _build_ramp_polygon_local(dir: Vector2i) -> PackedVector2Array:
	var hw = iso_grid.tile_width / 2.0
	var hh = iso_grid.tile_height / 2.0
	var v0 = Vector2(0, -hh)
	var v1 = Vector2(hw, 0)
	var v2 = Vector2(0, hh)
	var v3 = Vector2(-hw, 0)
	var step = iso_grid.elevation_step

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
		if spawn == null or not iso_grid.is_valid_cell(spawn.cell):
			continue
		_draw_spawn_marker(spawn.cell, is_player)

func _draw_spawn_marker(cell: Vector2i, is_player: bool) -> void:
	if _spawn_marker_layer == null:
		return

	var color = PLAYER_SPAWN_MARKER_COLOR if is_player else ENEMY_SPAWN_MARKER_COLOR
	var marker = Node2D.new()
	marker.position = iso_grid.cell_to_world(cell)
	marker.z_as_relative = false
	marker.z_index = GridDepthScript.spawn_marker(cell)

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
	if not iso_grid.is_valid_cell(grid_pos):
		return null
	var unit = UNIT_SCENE.instantiate()
	unit.data = unit_data
	unit.grid_pos = grid_pos
	unit.elevation_level = iso_grid.get_cell_height(grid_pos)
	unit.position = iso_grid.cell_to_world(grid_pos)

	units_layer.add_child(unit)
	unit.z_as_relative = false
	unit.z_index = GridDepthScript.unit(grid_pos, unit.elevation_level)
	return unit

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
	_editor_height_input.max_value = 3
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
	for x in range(iso_grid.map_width):
		for y in range(iso_grid.map_height):
			iso_grid.set_unit_on_cell(Vector2i(x, y), null)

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

	iso_grid.clear_highlights()
	_clear_units_and_occupancy()
	_spawn_units_from_config()

	if input_handler != null:
		input_handler.set_process_unhandled_input(true)
	if battle_ui != null:
		battle_ui.visible = true
		battle_ui.battle_manager = battle_manager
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

	iso_grid.clear_highlights()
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
	var is_spawn_mode = is_player_spawn_mode or is_enemy_spawn_mode

	_editor_unit_row.visible = is_spawn_mode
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
	var sep = HSeparator.new()
	root.add_child(sep)

	var title = Label.new()
	title.text = "Random Map Generator"
	title.add_theme_font_size_override("font_size", 14)
	root.add_child(title)

	# Map size row.
	var size_row = HBoxContainer.new()
	root.add_child(size_row)
	var w_label = Label.new()
	w_label.text = "W"
	size_row.add_child(w_label)
	_rng_width_input = SpinBox.new()
	_rng_width_input.min_value = 5
	_rng_width_input.max_value = 60
	_rng_width_input.step = 1
	_rng_width_input.value = 15
	_rng_width_input.custom_minimum_size = Vector2(64, 0)
	size_row.add_child(_rng_width_input)
	var h_label = Label.new()
	h_label.text = " H"
	size_row.add_child(h_label)
	_rng_height_input = SpinBox.new()
	_rng_height_input.min_value = 5
	_rng_height_input.max_value = 60
	_rng_height_input.step = 1
	_rng_height_input.value = 15
	_rng_height_input.custom_minimum_size = Vector2(64, 0)
	size_row.add_child(_rng_height_input)
	var elev_label2 = Label.new()
	elev_label2.text = " MaxElev"
	size_row.add_child(elev_label2)
	_rng_max_elev_input = SpinBox.new()
	_rng_max_elev_input.min_value = 0
	_rng_max_elev_input.max_value = 3
	_rng_max_elev_input.step = 1
	_rng_max_elev_input.value = 3
	_rng_max_elev_input.custom_minimum_size = Vector2(52, 0)
	size_row.add_child(_rng_max_elev_input)

	# Obstacle row.
	var obs_row = HBoxContainer.new()
	root.add_child(obs_row)
	_rng_allow_obstacle_check = CheckBox.new()
	_rng_allow_obstacle_check.text = "Obstacles"
	_rng_allow_obstacle_check.button_pressed = false
	_rng_allow_obstacle_check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	obs_row.add_child(_rng_allow_obstacle_check)
	var obs_pct_label = Label.new()
	obs_pct_label.text = "Density%"
	obs_row.add_child(obs_pct_label)
	_rng_obstacle_density_input = SpinBox.new()
	_rng_obstacle_density_input.min_value = 0
	_rng_obstacle_density_input.max_value = 50
	_rng_obstacle_density_input.step = 5
	_rng_obstacle_density_input.value = 12
	_rng_obstacle_density_input.custom_minimum_size = Vector2(68, 0)
	obs_row.add_child(_rng_obstacle_density_input)

	# Highland density row.
	var hill_row = HBoxContainer.new()
	root.add_child(hill_row)
	var hill_label = Label.new()
	hill_label.text = "Highland%"
	hill_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hill_row.add_child(hill_label)
	_rng_hill_density_input = SpinBox.new()
	_rng_hill_density_input.min_value = 10
	_rng_hill_density_input.max_value = 200
	_rng_hill_density_input.step = 10
	_rng_hill_density_input.value = 150
	_rng_hill_density_input.custom_minimum_size = Vector2(68, 0)
	hill_row.add_child(_rng_hill_density_input)

	# Extra ramps row.
	var extra_ramp_row = HBoxContainer.new()
	root.add_child(extra_ramp_row)
	var extra_ramp_label = Label.new()
	extra_ramp_label.text = "Ramp Density%"
	extra_ramp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	extra_ramp_row.add_child(extra_ramp_label)
	_rng_extra_ramp_input = SpinBox.new()
	_rng_extra_ramp_input.min_value = 0
	_rng_extra_ramp_input.max_value = 100
	_rng_extra_ramp_input.step = 10
	_rng_extra_ramp_input.value = 60
	_rng_extra_ramp_input.custom_minimum_size = Vector2(68, 0)
	extra_ramp_row.add_child(_rng_extra_ramp_input)

	# Surface coverage row.
	var surf_cov_row = HBoxContainer.new()
	root.add_child(surf_cov_row)
	var surf_cov_label = Label.new()
	surf_cov_label.text = "Surface Coverage%"
	surf_cov_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	surf_cov_row.add_child(surf_cov_label)
	_rng_surface_coverage_input = SpinBox.new()
	_rng_surface_coverage_input.min_value = 0
	_rng_surface_coverage_input.max_value = 100
	_rng_surface_coverage_input.step = 5
	_rng_surface_coverage_input.value = 25
	_rng_surface_coverage_input.custom_minimum_size = Vector2(68, 0)
	surf_cov_row.add_child(_rng_surface_coverage_input)

	# Cluster strength row.
	var cluster_row = HBoxContainer.new()
	root.add_child(cluster_row)
	var cluster_label = Label.new()
	cluster_label.text = "Cluster Strength%"
	cluster_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cluster_row.add_child(cluster_label)
	_rng_cluster_input = SpinBox.new()
	_rng_cluster_input.min_value = 0
	_rng_cluster_input.max_value = 100
	_rng_cluster_input.step = 5
	_rng_cluster_input.value = 80
	_rng_cluster_input.custom_minimum_size = Vector2(68, 0)
	cluster_row.add_child(_rng_cluster_input)

	# Attack direction row.
	var dir_row = HBoxContainer.new()
	root.add_child(dir_row)
	var dir_label = Label.new()
	dir_label.text = "Attack Dir"
	dir_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dir_row.add_child(dir_label)
	_rng_attack_dir_option = OptionButton.new()
	_rng_attack_dir_option.add_item("S → N",  0)
	_rng_attack_dir_option.add_item("N → S",  1)
	_rng_attack_dir_option.add_item("W → E",  2)
	_rng_attack_dir_option.add_item("E → W",  3)
	_rng_attack_dir_option.add_item("SW → NE", 4)
	_rng_attack_dir_option.add_item("NE → SW", 5)
	_rng_attack_dir_option.add_item("SE → NW", 6)
	_rng_attack_dir_option.add_item("NW → SE", 7)
	_rng_attack_dir_option.add_item("Random",  8)
	_rng_attack_dir_option.select(8)
	_rng_attack_dir_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dir_row.add_child(_rng_attack_dir_option)

	# Surface type checkboxes.
	var surf_title = Label.new()
	surf_title.text = "Allowed Surfaces:"
	root.add_child(surf_title)
	var surf_grid = GridContainer.new()
	surf_grid.columns = 3
	root.add_child(surf_grid)
	_rng_surface_checks = {}
	var available_surfs = _get_available_surface_ids()
	for surface_id in available_surfs:
		if surface_id == "none":
			continue
		var cb = CheckBox.new()
		cb.text = surface_id
		cb.button_pressed = surface_id == "oil" or surface_id == "water"
		surf_grid.add_child(cb)
		_rng_surface_checks[surface_id] = cb

	# Difficulty row.
	var diff_row = HBoxContainer.new()
	root.add_child(diff_row)
	var diff_label = Label.new()
	diff_label.text = "Difficulty"
	diff_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diff_row.add_child(diff_label)
	_rng_difficulty_option = OptionButton.new()
	for i in range(_rng_difficulty_defs.size()):
		var d: Dictionary = _rng_difficulty_defs[i]
		_rng_difficulty_option.add_item("%s (%d)" % [String(d["label"]), int(d["count"])], i)
	_rng_difficulty_option.select(_rng_default_difficulty_idx)
	_rng_difficulty_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diff_row.add_child(_rng_difficulty_option)

	root.add_child(HSeparator.new())

	# ── Action buttons ────────────────────────────────────────────────────────
	var row1 = HBoxContainer.new()
	root.add_child(row1)

	var terrain_btn = Button.new()
	terrain_btn.text = "Gen Terrain"
	terrain_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	terrain_btn.pressed.connect(_generate_terrain_only)
	row1.add_child(terrain_btn)

	var surface_btn = Button.new()
	surface_btn.text = "Rand Surfaces"
	surface_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	surface_btn.pressed.connect(_randomize_surfaces_only)
	row1.add_child(surface_btn)

	var ramp_btn = Button.new()
	ramp_btn.text = "Place Ramps"
	ramp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ramp_btn.pressed.connect(_place_ramps_only)
	row1.add_child(ramp_btn)

	var gen_all_btn = Button.new()
	gen_all_btn.text = "▶ Generate All"
	gen_all_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gen_all_btn.pressed.connect(_generate_and_apply_random_map)
	root.add_child(gen_all_btn)

	root.add_child(HSeparator.new())

	_show_connectivity_btn = CheckButton.new()
	_show_connectivity_btn.text = "Show Connectivity"
	_show_connectivity_btn.button_pressed = false
	_show_connectivity_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_show_connectivity_btn.toggled.connect(func(_v: bool) -> void: _update_connectivity_overlay())
	root.add_child(_show_connectivity_btn)

# ── Shared generator configurator ─────────────────────────────────────────────
# ── Enemy ID builder ──────────────────────────────────────────────────────────

## Build a randomised list of enemy unit IDs of `count` length, allowing repeats.
## Pool is all units with team == 1 found in _unit_data_by_id.
func _build_random_enemy_ids(count: int) -> Array[String]:
	var frontline: Array[String] = _filter_existing_unit_ids([
		"enemy_warrior",
		"enemy_goblin_shieldbearer",
	])
	var skirmish: Array[String] = _filter_existing_unit_ids([
		"enemy_goblin_raider",
		"enemy_goblin_berserker",
		"enemy_goblin_beast_tamer",
	])
	var ranged: Array[String] = _filter_existing_unit_ids([
		"enemy_archer_fast",
		"enemy_archer_scout",
		"enemy_goblin_slinger",
	])
	var artillery: Array[String] = _filter_existing_unit_ids([
		"enemy_goblin_bomber",
	])
	var all_regulars: Array[String] = []
	all_regulars.append_array(frontline)
	all_regulars.append_array(skirmish)
	all_regulars.append_array(ranged)
	all_regulars.append_array(artillery)
	if all_regulars.is_empty():
		return []

	var difficulty_idx: int = _get_selected_difficulty_index()
	var result: Array[String] = []

	match difficulty_idx:
		0:
			result.append_array(_build_enemy_template(frontline, skirmish, ranged, artillery, ["frontline", "skirmish", "ranged", "artillery"], count))
		1:
			result.append_array(_build_enemy_template(frontline, skirmish, ranged, artillery, ["frontline", "frontline", "skirmish", "skirmish", "ranged", "artillery"], count))
		2:
			result.append_array(_build_enemy_template(frontline, skirmish, ranged, artillery, ["frontline", "frontline", "skirmish", "skirmish", "ranged", "ranged", "artillery", "artillery"], count))
		_:
			result.append_array(_build_enemy_template(frontline, skirmish, ranged, artillery, ["frontline", "frontline", "skirmish", "skirmish", "skirmish", "ranged", "ranged", "artillery", "artillery"], count))

	while result.size() < count:
		result.append(all_regulars[randi() % all_regulars.size()])
	return result

func _get_selected_difficulty_index() -> int:
	if _rng_difficulty_defs.is_empty():
		return 1
	if _rng_difficulty_option == null:
		return _rng_default_difficulty_idx
	return clampi(_rng_difficulty_option.get_selected(), 0, _rng_difficulty_defs.size() - 1)

func _filter_existing_unit_ids(ids: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for unit_id in ids:
		if _unit_data_by_id.has(unit_id):
			result.append(unit_id)
	return result

func _build_enemy_template(frontline: Array[String], skirmish: Array[String], ranged: Array[String], artillery: Array[String], roles: Array[String], count: int) -> Array[String]:
	var result: Array[String] = []
	for role in roles:
		if result.size() >= count:
			break
		var pool: Array[String] = []
		match role:
			"frontline":
				pool = frontline
			"skirmish":
				pool = skirmish
			"ranged":
				pool = ranged
			"artillery":
				pool = artillery
		if pool.is_empty():
			continue
		result.append(pool[randi() % pool.size()])
	return result

# ── Shared generator configurator ─────────────────────────────────────────────

func _configure_generator(gen) -> void:
	gen.map_width        = int(_rng_width_input.value)
	gen.map_height       = int(_rng_height_input.value)
	gen.max_elevation    = int(_rng_max_elev_input.value)
	gen.hill_density     = _rng_hill_density_input.value / 100.0
	gen.allow_obstacles  = _rng_allow_obstacle_check.button_pressed
	gen.obstacle_density = _rng_obstacle_density_input.value / 100.0
	gen.ramp_density     = _rng_extra_ramp_input.value / 100.0
	gen.surface_coverage = _rng_surface_coverage_input.value / 100.0
	gen.cluster_strength = _rng_cluster_input.value / 100.0
	gen.attack_direction = _rng_attack_dir_option.get_selected_id()
	var surfaces: Array[String] = []
	for surface_id in _rng_surface_checks.keys():
		if _rng_surface_checks[surface_id].button_pressed:
			surfaces.append(surface_id)
	gen.allowed_surfaces = surfaces

# ── Action implementations ────────────────────────────────────────────────────

func _generate_terrain_only() -> void:
	var gen = RandomMapGeneratorScript.new()
	_configure_generator(gen)
	# Four base classes
	var player_ids: Array[String] = ["player_eir", "player_lena", "player_sister_lyra", "player_kade"]
	var enemy_count: int = _get_selected_enemy_count()
	var enemy_ids: Array[String] = _build_random_enemy_ids(enemy_count)
	gen.player_unit_ids = player_ids
	gen.enemy_unit_ids  = enemy_ids
	var original_path: String = level_config.resource_path if level_config != null else ""
	if level_config == null:
		level_config = LevelConfigData.new()
	gen.apply_new_terrain(level_config)
	if not original_path.is_empty() and level_config.resource_path.is_empty():
		level_config.take_over_path(original_path)
	_apply_level_and_redraw()
	_center_camera_to_map()
	_refresh_spawn_preview_units()
	print("[RNG] Terrain generated %dx%d." % [gen.map_width, gen.map_height])

func _randomize_surfaces_only() -> void:
	if level_config == null:
		push_warning("[RNG] No level_config to apply surfaces to.")
		return
	var gen = RandomMapGeneratorScript.new()
	_configure_generator(gen)
	gen.apply_new_surfaces(level_config)
	_apply_level_and_redraw()
	print("[RNG] Surfaces randomized.")

func _place_ramps_only() -> void:
	if level_config == null:
		push_warning("[RNG] No level_config to place ramps on.")
		return
	var gen = RandomMapGeneratorScript.new()
	_configure_generator(gen)
	gen.apply_new_ramps(level_config)
	_apply_level_and_redraw()
	print("[RNG] Ramps placed.")

func _generate_and_apply_random_map() -> void:
	var gen = RandomMapGeneratorScript.new()
	_configure_generator(gen)
	# Four base classes
	var player_ids: Array[String] = ["player_eir", "player_lena", "player_sister_lyra", "player_kade"]
	var enemy_count: int = _get_selected_enemy_count()
	var enemy_ids: Array[String] = _build_random_enemy_ids(enemy_count)
	gen.player_unit_ids = player_ids
	gen.enemy_unit_ids  = enemy_ids
	var original_path: String = level_config.resource_path if level_config != null else ""
	var new_config: LevelConfigData = gen.generate()
	if not original_path.is_empty():
		new_config.take_over_path(original_path)
	level_config = new_config
	_apply_level_and_redraw()
	_center_camera_to_map()
	_refresh_spawn_preview_units()
	print("[RNG] Full map generated %dx%d." % [gen.map_width, gen.map_height])
