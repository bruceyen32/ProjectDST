## RogueliteMagicalSpaceScene.gd
## 魔法空間場景：Roguelite 爬塔モード的出發區
## 使用等角網格，玩家可以在空間內自由行走，與瘋法師進行互相作用和對話。
## 整合了派對管理、裝備、出發等功能。

extends "res://scripts/roguelite/PartyFollowerMotionMixin.gd"

@onready var RogueliteRun: Node = get_node("/root/RogueliteRun")

const UNIT_SCENE               := preload("res://scenes/units/BattleUnit.tscn")
const WorldNpcActorScript      = preload("res://scripts/world/WorldNpcActor.gd")
const WorldNpcCatalogScript    = preload("res://scripts/world/WorldNpcCatalog.gd")
const UnitDataCsvLoader         = preload("res://scripts/units/UnitDataCsvLoader.gd")
const SkillDataCsvLoader        = preload("res://scripts/units/SkillDataCsvLoader.gd")
const LevelConfigRuntimeScript  = preload("res://scripts/battle/LevelConfigRuntime.gd")
const GridDepthScript           = preload("res://scripts/battle/GridDepth.gd")

const UNIT_DATA_CSV    := "res://resources/units/unit_data.csv"
const NPC_CATALOG_PATH := "res://resources/world/npcs/roguelite_magical_space_npcs.json"
const LEVEL_CONFIG_PATH := "res://resources/levels/magical_space_level_16x16.tres"
const ROGUELITE_TOWER_SCENE := "res://scenes/roguelite/RogueliteTowerScene.tscn"
const MAIN_MENU_SCENE := "res://scenes/ui/MainMenuScene.tscn"
const BATTLE_SCENE := "res://scenes/battle/AreaNodeEncounterBattleScene.tscn"
const ROGUELITE_PARTY_STATUS_OVERLAY_SCENE := preload("res://scenes/roguelite/RoguelitePartyStatusOverlay.tscn")

var _unit_data_by_id: Dictionary = {}
var _level_config: LevelConfigData
var _npc_cells: Dictionary = {}
var _npc_units: Dictionary = {}
var _npc_catalog: Dictionary = {}
var _pending_auto_npc_cell: Vector2i = Vector2i(-1, -1)
var _ambient_party_units: Array = []

# UI 元件
var _ui_canvas: CanvasLayer = null
var _hint_label: Label = null
var _depart_button: Button = null
var _menu_button: Button = null
var _loadout_button: Button = null
var _proof_menu: MenuButton = null
var _npc_panel: PanelContainer = null
var _npc_title_label: Label = null
var _npc_desc_label: Label = null
var _npc_action_primary_btn: Button = null
var _npc_action_secondary_btn: Button = null
var _party_status_label: Label = null
var _party_composition_panel: PanelContainer = null
var _party_composition_rows: VBoxContainer = null
var _shaman_unlock_button: Button = null
var _party_composition_body: VBoxContainer = null
var _party_composition_toggle: Button = null
var _starting_skill_panel: PanelContainer = null
var _starting_skill_rows: VBoxContainer = null
var _starting_skill_body: VBoxContainer = null
var _starting_skill_toggle: Button = null

func _get_static_blocked_cells() -> Dictionary:
	var blocked: Dictionary = {}
	for cell in _npc_cells.keys():
		blocked[cell] = true
	return blocked

func _ready() -> void:
	var _roguelite_run = get_node_or_null("/root/RogueliteRun")
	if _roguelite_run != null and _roguelite_run.has_method("ensure_town_session"):
		_roguelite_run.ensure_town_session()

	# 加載單位數據
	_unit_data_by_id = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	if _unit_data_by_id.is_empty():
		push_error("RogueliteMagicalSpaceScene: failed to load unit data from %s" % UNIT_DATA_CSV)
		return

	# 加載關卡配置
	_level_config = load(LEVEL_CONFIG_PATH) as LevelConfigData
	if _level_config == null:
		push_error("RogueliteMagicalSpaceScene: failed to load level config: %s" % LEVEL_CONFIG_PATH)
		return

	# 配置派對狀態

	# 應用等角網格
	LevelConfigRuntimeScript.apply_to_grid(iso_grid, _level_config)
	iso_grid.draw_base_map()
	iso_grid.cursor_enabled = false
	input_handler.grid = iso_grid
	if camera.has_method("refresh_limits"):
		camera.refresh_limits()

	# 設置場景提示
	_load_npc_catalog()
	_spawn_party_units()
	_spawn_npc_units()
	_build_ui()
	_refresh_ui()
	
	# 監聽點擊和移動事件
	if EventBus != null:
		EventBus.camp_world_clicked.connect(_on_town_world_clicked)

func _load_npc_catalog() -> void:
	var loaded := WorldNpcCatalogScript.load_catalog(NPC_CATALOG_PATH)
	if not bool(loaded.get("ok", false)):
		var errors: PackedStringArray = loaded.get("errors", PackedStringArray())
		for err in errors:
			push_warning(err)
		return
	_npc_catalog = loaded
	_npc_cells.clear()

	# 透過 catalog helper 套用條件與本地化
	var entries: Array[Dictionary] = WorldNpcCatalogScript.get_area_npcs(_npc_catalog, "magical_space", EventBus, _unit_data_by_id)
	for row in entries:
		var cell: Vector2i = row.get("cell", Vector2i(-1, -1))
		if cell == Vector2i(-1, -1):
			continue
		var data: Dictionary = row.get("data", {})
		if data.is_empty():
			continue
		_npc_cells[cell] = data

func _spawn_party_units() -> void:
	var _roguelite_run = get_node_or_null("/root/RogueliteRun")
	if _roguelite_run == null:
		push_error("RogueliteMagicalSpaceScene: RogueliteRun not found")
		return
	
	var party_rows = _roguelite_run.get_party_summary_rows()
	if party_rows.is_empty():
		push_warning("RogueliteMagicalSpaceScene: no party members")
		return

	for unit in _party_units:
		if unit != null and is_instance_valid(unit):
			iso_grid.set_unit_on_cell(unit.grid_pos, null)
			unit.queue_free()
	_party_units.clear()
	for unit in _ambient_party_units:
		if unit != null and is_instance_valid(unit):
			iso_grid.set_unit_on_cell(unit.grid_pos, null)
			unit.queue_free()
	_ambient_party_units.clear()
	_player_unit = null

	var spawn_slots: Array[Vector2i] = [
		Vector2i(8, 11),
		Vector2i(5, 10),
		Vector2i(11, 10),
		Vector2i(8, 14),
	]

	for i in range(mini(party_rows.size(), spawn_slots.size())):
		var row: Dictionary = party_rows[i]
		var unit_id := String(row.get("unit_id", "")).strip_edges().to_lower()
		if unit_id == "" or not _unit_data_by_id.has(unit_id):
			push_warning("RogueliteMagicalSpaceScene: unknown unit %s" % unit_id)
			continue

		var unit = UNIT_SCENE.instantiate()
		unit.data = _unit_data_by_id[unit_id]
		unit.grid_pos = spawn_slots[i]
		unit.elevation_level = iso_grid.get_cell_height(unit.grid_pos)
		unit.position = iso_grid.cell_to_world(unit.grid_pos)
		unit.z_as_relative = false
		unit.z_index = GridDepthScript.unit(unit.grid_pos, unit.elevation_level)
		units_layer.add_child(unit)
		iso_grid.set_unit_on_cell(unit.grid_pos, unit)
		if i == 0:
			_party_units.append(unit)
		else:
			_ambient_party_units.append(unit)

	if not _party_units.is_empty():
		_player_unit = _party_units[0]
		if _player_unit.has_method("set_selected"):
			_player_unit.set_selected(true)

func _spawn_npc_units() -> void:
	for cell in _npc_cells.keys():
		var data: Dictionary = _npc_cells[cell]
		var npc := WorldNpcActorScript.new()
		npc.grid_pos = cell
		npc.elevation_level = iso_grid.get_cell_height(cell)
		npc.position = iso_grid.cell_to_world(cell)
		npc.z_as_relative = false
		npc.z_index = GridDepthScript.unit(cell, npc.elevation_level)
		npc.configure(data)
		units_layer.add_child(npc)
		iso_grid.set_unit_on_cell(cell, npc)
		_npc_units[cell] = npc

func _build_ui() -> void:
	_ui_canvas = CanvasLayer.new()
	add_child(_ui_canvas)
	
	var layout := VBoxContainer.new()
	layout.anchors_preset = Control.PRESET_FULL_RECT
	_ui_canvas.add_child(layout)
	
	# 標題欄
	var header := HBoxContainer.new()
	header.custom_minimum_size = Vector2(0, 40)
	layout.add_child(header)
	
	var title := Label.new()
	title.text = GameText.text("roguelite.space.title", "Magical Staging Space")
	title.add_theme_font_size_override("font_size", 24)
	header.add_child(title)
	
	header.add_child(Control.new()) # 空間分隔符
	header.get_child(-1).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	
	_depart_button = Button.new()
	_depart_button.text = GameText.text("roguelite.space.depart", "Depart for Tower")
	_depart_button.pressed.connect(_on_depart_pressed)
	header.add_child(_depart_button)

	_loadout_button = Button.new()
	_loadout_button.text = GameText.text("roguelite.space.loadout", "Party & Relics")
	_loadout_button.pressed.connect(_on_open_party_loadout_pressed)
	header.add_child(_loadout_button)
	if OS.is_debug_build():
		_proof_menu = MenuButton.new()
		_proof_menu.text = GameText.text("roguelite.debug.proof_menu", "Build Proof")
		var proof_popup := _proof_menu.get_popup()
		for proof_id in ["collision", "firefoot", "oilshade", "tideguard", "ridge"]:
			proof_popup.add_item(GameText.text("roguelite.debug.proof.%s" % proof_id, proof_id.capitalize()))
			proof_popup.set_item_metadata(proof_popup.item_count - 1, proof_id)
		proof_popup.id_pressed.connect(_on_proof_selected.bind(proof_popup))
		header.add_child(_proof_menu)
	
	_menu_button = Button.new()
	_menu_button.text = GameText.text("roguelite.common.return_menu", "Return to Menu")
	_menu_button.pressed.connect(_on_return_menu_pressed)
	header.add_child(_menu_button)
	
	# 提示標籤
	_hint_label = Label.new()
	_hint_label.text = GameText.text("roguelite.space.hint.welcome", "Welcome to the magical staging space. Speak with the mad wizard.")
	_hint_label.add_theme_font_size_override("font_size", 14)
	layout.add_child(_hint_label)
	
	# 派對狀態標籤
	_party_status_label = Label.new()
	_party_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_party_status_label.custom_minimum_size = Vector2(0, 60)
	layout.add_child(_party_status_label)

	_party_composition_panel = PanelContainer.new()
	layout.add_child(_party_composition_panel)
	var composition_content := VBoxContainer.new()
	composition_content.add_theme_constant_override("separation", 5)
	_party_composition_panel.add_child(composition_content)
	_party_composition_toggle = Button.new()
	_party_composition_toggle.add_theme_font_size_override("font_size", 16)
	_party_composition_toggle.pressed.connect(_toggle_party_composition)
	composition_content.add_child(_party_composition_toggle)
	_party_composition_body = VBoxContainer.new()
	_party_composition_body.add_theme_constant_override("separation", 5)
	composition_content.add_child(_party_composition_body)
	var composition_hint := Label.new()
	composition_hint.text = "Choose four different unlocked classes. Changing a member requires choosing that hero's starting skill again."
	composition_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_party_composition_body.add_child(composition_hint)
	_shaman_unlock_button = Button.new()
	_shaman_unlock_button.text = "Unlock Shaman (Test)"
	_shaman_unlock_button.pressed.connect(_on_unlock_shaman_pressed)
	_party_composition_body.add_child(_shaman_unlock_button)
	_party_composition_rows = VBoxContainer.new()
	_party_composition_body.add_child(_party_composition_rows)
	_party_composition_body.visible = false
	_refresh_party_composition_toggle()

	_starting_skill_panel = PanelContainer.new()
	layout.add_child(_starting_skill_panel)
	var starting_content := VBoxContainer.new()
	starting_content.add_theme_constant_override("separation", 5)
	_starting_skill_panel.add_child(starting_content)
	_starting_skill_toggle = Button.new()
	_starting_skill_toggle.add_theme_font_size_override("font_size", 16)
	_starting_skill_toggle.pressed.connect(_toggle_starting_skills)
	starting_content.add_child(_starting_skill_toggle)
	_starting_skill_body = VBoxContainer.new()
	_starting_skill_body.add_theme_constant_override("separation", 5)
	starting_content.add_child(_starting_skill_body)
	var starting_hint := Label.new()
	starting_hint.text = GameText.text("roguelite.space.starting_skills.hint", "Choose one skill for each hero before entering the tower.")
	starting_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_starting_skill_body.add_child(starting_hint)
	_starting_skill_rows = VBoxContainer.new()
	_starting_skill_body.add_child(_starting_skill_rows)
	_refresh_starting_skill_toggle()
	
	layout.add_child(Control.new()) # 積分空間
	layout.get_child(-1).size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	# NPC 互動面板
	_npc_panel = PanelContainer.new()
	_npc_panel.visible = false
	_ui_canvas.add_child(_npc_panel)
	
	var npc_content := VBoxContainer.new()
	npc_content.add_theme_constant_override("separation", 6)
	_npc_panel.add_child(npc_content)
	
	_npc_title_label = Label.new()
	_npc_title_label.add_theme_font_size_override("font_size", 18)
	npc_content.add_child(_npc_title_label)
	
	_npc_desc_label = Label.new()
	_npc_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_npc_desc_label.custom_minimum_size = Vector2(400, 100)
	npc_content.add_child(_npc_desc_label)
	
	_npc_action_primary_btn = Button.new()
	_npc_action_primary_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_npc_action_primary_btn.pressed.connect(_on_npc_primary_action)
	npc_content.add_child(_npc_action_primary_btn)
	
	_npc_action_secondary_btn = Button.new()
	_npc_action_secondary_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_npc_action_secondary_btn.pressed.connect(_on_npc_secondary_action)
	npc_content.add_child(_npc_action_secondary_btn)

func _refresh_ui() -> void:
	var _roguelite_run = get_node_or_null("/root/RogueliteRun")
	if _roguelite_run == null:
		return
	
	var party_rows = _roguelite_run.get_party_summary_rows()
	var status_text = "%s\n" % GameText.text("roguelite.space.party_status", "Party Members:")
	for row in party_rows:
		var unit_name = String(row.get("name", ""))
		var class_str = String(row.get("class_name", ""))
		status_text += "%s (%s)\n" % [unit_name, class_str]
	
	_party_status_label.text = status_text
	_refresh_party_composition()
	_refresh_starting_skill_picker(party_rows)
	_depart_button.disabled = not _roguelite_run.can_depart_town()
	if _loadout_button != null:
		_loadout_button.disabled = not _roguelite_run.is_run_active()

func _on_open_party_loadout_pressed() -> void:
	if RogueliteRun == null:
		return
	var overlay = ROGUELITE_PARTY_STATUS_OVERLAY_SCENE.instantiate()
	add_child(overlay)
	overlay.open_with_run(RogueliteRun)
	overlay.closed.connect(_refresh_ui)

func _on_proof_selected(index: int, popup: PopupMenu) -> void:
	if RogueliteRun == null:
		return
	var proof_id := String(popup.get_item_metadata(index)).strip_edges().to_lower()
	var result: Dictionary = RogueliteRun.debug_start_proof(proof_id)
	if not bool(result.get("ok", false)):
		_hint_label.text = String(result.get("message", ""))
		return
	var error := get_tree().change_scene_to_file(String(result.get("scene", BATTLE_SCENE)))
	if error != OK:
		push_error("Failed to start build proof %s (error %d)" % [proof_id, error])

func _refresh_party_composition() -> void:
	if _party_composition_rows == null or RogueliteRun == null:
		return
	for child in _party_composition_rows.get_children():
		child.queue_free()
	var unlocked_classes: Array[String] = RogueliteRun.get_unlocked_hero_class_ids()
	if _shaman_unlock_button != null:
		_shaman_unlock_button.visible = not unlocked_classes.has("shaman")
	for raw_row in RogueliteRun.get_party_composition_rows():
		if typeof(raw_row) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw_row
		var slot_index := int(row.get("slot_index", -1))
		var current_class := String(row.get("class_id", "")).strip_edges().to_lower()
		var selector_row := HBoxContainer.new()
		selector_row.add_theme_constant_override("separation", 8)
		_party_composition_rows.add_child(selector_row)
		var slot_label := Label.new()
		slot_label.custom_minimum_size = Vector2(82, 0)
		slot_label.text = "Member %d" % (slot_index + 1)
		selector_row.add_child(slot_label)
		var picker := OptionButton.new()
		picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for class_id in unlocked_classes:
			picker.add_item(GameText.text("class.%s.name" % class_id, class_id.capitalize()))
			picker.set_item_metadata(picker.item_count - 1, class_id)
			if class_id == current_class:
				picker.select(picker.item_count - 1)
		picker.item_selected.connect(_on_party_class_selected.bind(slot_index, picker))
		selector_row.add_child(picker)

func _toggle_party_composition() -> void:
	if _party_composition_body == null:
		return
	_party_composition_body.visible = not _party_composition_body.visible
	_refresh_party_composition_toggle()

func _refresh_party_composition_toggle() -> void:
	if _party_composition_toggle != null and _party_composition_body != null:
		_party_composition_toggle.text = "%s  %s" % [
			"Party Composition",
			"▼" if _party_composition_body.visible else "▶",
		]

func _toggle_starting_skills() -> void:
	if _starting_skill_body == null:
		return
	_starting_skill_body.visible = not _starting_skill_body.visible
	_refresh_starting_skill_toggle()

func _refresh_starting_skill_toggle() -> void:
	if _starting_skill_toggle != null and _starting_skill_body != null:
		_starting_skill_toggle.text = "%s  %s" % [
			GameText.text("roguelite.space.starting_skills.title", "Choose Starting Skills"),
			"▼" if _starting_skill_body.visible else "▶",
		]

func _on_unlock_shaman_pressed() -> void:
	var result: Dictionary = RogueliteRun.unlock_hero_class_for_testing("shaman")
	_hint_label.text = String(result.get("message", ""))
	_refresh_party_composition()

func _on_party_class_selected(_index: int, slot_index: int, picker: OptionButton) -> void:
	var class_id := String(picker.get_item_metadata(picker.selected)).strip_edges().to_lower()
	var result: Dictionary = RogueliteRun.set_party_member_class(slot_index, class_id)
	_hint_label.text = String(result.get("message", ""))
	if not bool(result.get("ok", false)):
		_refresh_party_composition()
		return
	_spawn_party_units()
	_refresh_ui()

func _refresh_starting_skill_picker(party_rows: Array) -> void:
	if _starting_skill_rows == null:
		return
	for child in _starting_skill_rows.get_children():
		child.queue_free()
	for raw_row in party_rows:
		if typeof(raw_row) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw_row
		var unit_id := String(row.get("unit_id", "")).strip_edges().to_lower()
		if unit_id.is_empty():
			continue
		var selector_row := HBoxContainer.new()
		selector_row.add_theme_constant_override("separation", 8)
		_starting_skill_rows.add_child(selector_row)
		var hero_label := Label.new()
		hero_label.custom_minimum_size = Vector2(135, 0)
		hero_label.text = "%s (%s)" % [String(row.get("name", unit_id)), String(row.get("class_name", ""))]
		selector_row.add_child(hero_label)
		var first_picker := OptionButton.new()
		var second_picker := OptionButton.new()
		first_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		second_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		first_picker.add_item("核心 1")
		second_picker.add_item("核心 2")
		var selected_skill_ids: Array[String] = []
		var slots: Array[String] = RogueliteRun.get_party_skill_slots(unit_id)
		if slots.size() >= 2:
			selected_skill_ids = [String(slots[0]), String(slots[1])]
		for skill_id in RogueliteRun.get_starting_skill_candidates(unit_id):
			var skill = SkillDataCsvLoader.load_skill(skill_id)
			var display_name: String = skill.get_display_name() if skill != null else skill_id
			var selected_first := String(selected_skill_ids[0]) if selected_skill_ids.size() >= 2 else ""
			var selected_second := String(selected_skill_ids[1]) if selected_skill_ids.size() >= 2 else ""
			# Each selector keeps its own active choice visible, but hides the other
			# selected core so the same skill cannot be selected twice in the 3-choose-2 setup.
			if skill_id != selected_second or skill_id == selected_first:
				first_picker.add_item(display_name)
				first_picker.set_item_metadata(first_picker.item_count - 1, skill_id)
				if skill_id == selected_first:
					first_picker.select(first_picker.item_count - 1)
			if skill_id != selected_first or skill_id == selected_second:
				second_picker.add_item(display_name)
				second_picker.set_item_metadata(second_picker.item_count - 1, skill_id)
				if skill_id == selected_second:
					second_picker.select(second_picker.item_count - 1)
		first_picker.item_selected.connect(_on_starting_skill_pair_selected.bind(unit_id, first_picker, second_picker))
		second_picker.item_selected.connect(_on_starting_skill_pair_selected.bind(unit_id, first_picker, second_picker))
		selector_row.add_child(first_picker)
		selector_row.add_child(second_picker)

func _on_starting_skill_pair_selected(_index: int, unit_id: String, first_picker: OptionButton, second_picker: OptionButton) -> void:
	if first_picker.selected <= 0 or second_picker.selected <= 0:
		return
	var first_skill_id := String(first_picker.get_item_metadata(first_picker.selected)).strip_edges().to_lower()
	var second_skill_id := String(second_picker.get_item_metadata(second_picker.selected)).strip_edges().to_lower()
	var result: Dictionary = RogueliteRun.set_starting_skill_pair(unit_id, first_skill_id, second_skill_id)
	_hint_label.text = String(result.get("message", ""))
	_refresh_ui()

func _on_town_world_clicked(world_pos: Vector2, cell: Vector2i) -> void:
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
	
	if _moving:
		_kill_active_move_tweens()
	
	_start_move_to(world_pos, cell)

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

func _handle_npc_clicked(npc_cell: Vector2i) -> void:
	if not _npc_cells.has(npc_cell):
		return
	var npc: Dictionary = _npc_cells[npc_cell]
	if _is_cell_adjacent_or_same(_player_unit.grid_pos, npc_cell):
		_pending_auto_npc_cell = Vector2i(-1, -1)
		_hint_label.text = "%s: %s" % [GameText.text("roguelite.space.hint.approach", "Approached"), String(npc.get("title", "NPC"))]
		_open_npc_panel(npc, npc_cell)
		return
	
	_pending_auto_npc_cell = npc_cell
	if _moving:
		_pending_move_world_pos = iso_grid.cell_to_world(npc_cell)
		_pending_move_cell = npc_cell
		_move_interrupted = true
		return
	
	var approach := _find_npc_approach_cell(npc_cell)
	if approach == Vector2i(-1, -1):
		_hint_label.text = GameText.text("roguelite.space.hint.cannot_approach", "Cannot approach this NPC.")
		return
	
	_start_move_to(iso_grid.cell_to_world(approach), approach)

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

func _open_npc_panel(npc: Dictionary, source_cell: Vector2i = Vector2i(-1, -1)) -> void:
	_npc_title_label.text = String(npc.get("title", "NPC"))
	_npc_desc_label.text = String(npc.get("desc", ""))
	_npc_action_primary_btn.text = String(npc.get("primary", GameText.text("roguelite.space.confirm", "Confirm")))
	_npc_action_secondary_btn.text = String(npc.get("secondary", GameText.text("roguelite.space.leave", "Leave")))
	_npc_panel.set_meta("npc_id", String(npc.get("id", "")))
	_npc_panel.set_meta("npc_cell", [source_cell.x, source_cell.y])
	_npc_panel.visible = true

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
	_hint_label.text = "%s: %s" % [GameText.text("roguelite.space.hint.approach", "Approached"), String(npc.get("title", "NPC"))]
	_open_npc_panel(npc, source_cell)
	return true

func _on_move_end() -> void:
	if _try_auto_open_pending_npc_dialogue():
		return
	_hint_label.text = GameText.text("roguelite.space.hint.idle", "Magical staging space. Speak with the mad wizard for guidance.")

func _on_npc_primary_action() -> void:
	if _npc_panel == null:
		return
	var npc_id := String(_npc_panel.get_meta("npc_id", ""))
	match npc_id:
		"mad_sorcerer":
			_hint_label.text = GameText.text("roguelite.npc.mad_sorcerer.dialogue", "Mad Wizard: The tower is perilous, but your potential is undeniable. Go, gather resources, and restore the portal.")
		_:
			_hint_label.text = GameText.text("roguelite.space.hint.npc_undefined", "This NPC interaction is not defined yet.")
	_npc_panel.visible = false

func _on_npc_secondary_action() -> void:
	if _npc_panel != null:
		_npc_panel.visible = false

func _on_depart_pressed() -> void:
	var _roguelite_run = get_node_or_null("/root/RogueliteRun")
	if _roguelite_run == null:
		return
	if not _roguelite_run.can_depart_town():
		_hint_label.text = GameText.text("roguelite.space.starting_skills.required", "Choose one starting skill for every hero before departure.")
		return
	var error := get_tree().change_scene_to_file(ROGUELITE_TOWER_SCENE)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [ROGUELITE_TOWER_SCENE, error])

func _on_return_menu_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)
