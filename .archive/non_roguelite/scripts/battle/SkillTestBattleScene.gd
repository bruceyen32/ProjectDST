## SkillTestBattleScene.gd — 技能測試專用關卡
## 無勝利條件，敵人全滅自動重生。支援角色/敵人選擇與技能注入(F2)。
extends "res://scripts/battle/BaseBattleLevelScene.gd"

const MAIN_MENU_SCENE := "res://scenes/ui/MainMenuScene.tscn"

# ── 可用玩家角色定義 ────────────────────────────────────────
const PLAYER_CHOICES: Array[Dictionary] = [
	{"id": "player_warrior", "label": "戰士", "default": true},
	{"id": "player_mage", "label": "法師", "default": false},
	{"id": "player_shaman", "label": "薩滿（暫用法師美術）", "default": false},
	{"id": "player_cleric", "label": "牧師", "default": false},
	{"id": "player_rogue", "label": "盜賊", "default": false},
]

# ── 可用敵人定義 ────────────────────────────────────────────
const ENEMY_CHOICES: Array[Dictionary] = [
	{"id": "enemy_warrior", "label": "推擊訓練戰士（必用推擊）", "force_push": true},
	{"id": "enemy_warrior", "label": "敵方戰士"},
	{"id": "enemy_goblin_raider", "label": "哥布林掠襲者"},
	{"id": "enemy_goblin_shieldbearer", "label": "哥布林盾衛"},
	{"id": "enemy_goblin_berserker", "label": "哥布林狂戰士"},
	{"id": "enemy_goblin_slinger", "label": "哥布林投石手"},
	{"id": "enemy_goblin_bomber", "label": "哥布林爆彈手"},
	{"id": "enemy_goblin_beast_tamer", "label": "哥布林馴獸師"},
	{"id": "boss_goblin_shaman", "label": "哥布林薩滿首領"},
	{"id": "boss_goblin_king", "label": "哥布林王"},
	{"id": "enemy_archer_fast", "label": "敵方快弓手"},
	{"id": "enemy_archer_scout", "label": "敵方斥候弓手"},
	{"id": "enemy_trap_thrower", "label": "裂谷擲投手"},
	{"id": "enemy_resonance_core", "label": "共振懲戒核"},
]

# ── 可用地表效果 ────────────────────────────────────────────
const SURFACE_CHOICES: Array[Dictionary] = [
	{"id": "none", "label": "無"},
	{"id": "oil", "label": "油汙"},
	{"id": "water", "label": "水域"},
	{"id": "fire", "label": "火焰"},
	{"id": "ice", "label": "冰凍"},
	{"id": "mud", "label": "泥濘"},
	{"id": "steam", "label": "蒸氣"},
	{"id": "holy", "label": "神聖"},
]

const TEST_SCENARIO_CHOICES: Array[Dictionary] = [
	{"id": "free", "label": "自由實驗"},
	{"id": "push_collision", "label": "推擊／碰撞測試"},
	{"id": "cliff_fall", "label": "高地墜落／反推測試"},
]

const MAGE_ENVIRONMENT_CHOICES: Array[Dictionary] = [
	{"id": "none", "label": "無（自由地表）"},
	{"id": "water_pool", "label": "大型水域池（測導雷槍／霜晶扇）"},
	{"id": "oil_patch", "label": "大型相連油污（測火球延燒）"},
	{"id": "electrified_pool", "label": "大型感電水域池（測地表 AP）"},
	{"id": "ice_patch", "label": "大型冰地群（預留冰系後續技能）"},
	{"id": "element_mix", "label": "大型水域＋油污（元素連鎖）"},
	{"id": "enemy_fire_cluster", "label": "大型敵群火海（測烈焰共鳴）"},
	{"id": "enemy_ice_cluster", "label": "大型敵群冰地（測冰晶碎裂）"},
	{"id": "enemy_electrified_cluster", "label": "大型敵群感電水域（測雷網封鎖）"},
]

# ── 地圖參數 ─────────────────────────────────────────────────
@export var map_radius: int = 6

# ── 執行期狀態 ────────────────────────────────────────────────
var _setup_overlay: CanvasLayer = null
var _player_checkboxes: Array[CheckBox] = []
var _scenario_option: OptionButton = null
var _enemy_option: OptionButton = null
var _enemy_count_spin: SpinBox = null
var _highland_checkbox: CheckBox = null
var _elevation_spin: SpinBox = null
var _dispersion_slider: HSlider = null
var _highland_detail: Control = null
var _surface_option: OptionButton = null
var _surface_coverage_slider: HSlider = null
var _surface_coverage_label: Label = null
var _mage_environment_option: OptionButton = null
var _battle_started: bool = false
var _original_enemy_id: String = ""
var _original_enemy_count: int = 0
var _selected_test_scenario_id: String = "free"
var _force_enemy_push: bool = false
var _respawn_pending: bool = false

# ═══════════════════════════════════════════════════════════════
func _ready() -> void:
	# 先隱藏戰鬥 UI，顯示設定面板
	if battle_ui != null:
		battle_ui.visible = false
	if input_handler != null:
		input_handler.set_process_unhandled_input(false)
	
	_build_setup_ui()
	
	# 不呼叫 super._ready()，等玩家按下「開始測試」才初始化戰鬥

# ═══════════════════════════════════════════════════════════════
#  設定 UI
# ═══════════════════════════════════════════════════════════════

func _build_setup_ui() -> void:
	_setup_overlay = CanvasLayer.new()
	_setup_overlay.layer = 100
	add_child(_setup_overlay)

	# 背景
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.1, 0.14, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_setup_overlay.add_child(bg)

	# 使用 MarginContainer 確保面板永遠在畫面可見範圍內
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	var vp_size := get_viewport().get_visible_rect().size
	var horz_margin := maxi(20, int(vp_size.x * 0.15))
	var vert_margin := maxi(16, int(vp_size.y * 0.06))
	margin.add_theme_constant_override("margin_left", horz_margin)
	margin.add_theme_constant_override("margin_top", vert_margin)
	margin.add_theme_constant_override("margin_right", horz_margin)
	margin.add_theme_constant_override("margin_bottom", vert_margin)
	_setup_overlay.add_child(margin)

	# 主面板：填滿 margin 內部，水平置中
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(400, 0)
	margin.add_child(panel)

	# ScrollContainer：填滿面板，內容過長時可捲動
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	panel.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vbox)
	
	# 標題
	var title := Label.new()
	title.text = "技能測試實驗室"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	vbox.add_child(title)
	
	var hint := Label.new()
	hint.text = "使用「測試配置」可快速建立推擊碰撞或高地墜落情境。\n自由實驗可自行調整角色、敵人與地形；戰鬥中按 F2 注入技能，按 F3 重置敵人。"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", Color(0.7, 0.75, 0.82, 1.0))
	vbox.add_child(hint)
	
	vbox.add_child(HSeparator.new())

	# ── 固定測試配置 ──────────────────────────────────────────
	var scenario_row := HBoxContainer.new()
	scenario_row.add_theme_constant_override("separation", 8)
	vbox.add_child(scenario_row)
	var scenario_label := Label.new()
	scenario_label.text = "測試配置"
	scenario_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	scenario_row.add_child(scenario_label)
	_scenario_option = OptionButton.new()
	_scenario_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for choice: Dictionary in TEST_SCENARIO_CHOICES:
		_scenario_option.add_item(choice["label"])
	_scenario_option.item_selected.connect(_on_scenario_selected)
	scenario_row.add_child(_scenario_option)
	
	# ── 玩家角色選擇 ──────────────────────────────────────────
	var player_section := VBoxContainer.new()
	player_section.add_theme_constant_override("separation", 6)
	vbox.add_child(player_section)
	
	var player_label := Label.new()
	player_label.text = "選擇測試角色（可複選）"
	player_label.add_theme_font_size_override("font_size", 14)
	player_section.add_child(player_label)
	
	for choice: Dictionary in PLAYER_CHOICES:
		var cb := CheckBox.new()
		cb.text = choice["label"]
		cb.button_pressed = choice["default"]
		cb.add_theme_font_size_override("font_size", 13)
		_player_checkboxes.append(cb)
		player_section.add_child(cb)
	
	vbox.add_child(HSeparator.new())
	
	# ── 敵人設定 ──────────────────────────────────────────────
	var enemy_label := Label.new()
	enemy_label.text = "敵人設定"
	enemy_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(enemy_label)
	
	var enemy_row := HBoxContainer.new()
	enemy_row.add_theme_constant_override("separation", 8)
	vbox.add_child(enemy_row)
	
	var type_label := Label.new()
	type_label.text = "類型"
	type_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	enemy_row.add_child(type_label)
	
	_enemy_option = OptionButton.new()
	_enemy_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for choice: Dictionary in ENEMY_CHOICES:
		_enemy_option.add_item(choice["label"])
	_enemy_option.select(0)
	enemy_row.add_child(_enemy_option)
	
	var count_label := Label.new()
	count_label.text = "數量"
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	enemy_row.add_child(count_label)
	
	_enemy_count_spin = SpinBox.new()
	_enemy_count_spin.min_value = 1
	_enemy_count_spin.max_value = 10
	_enemy_count_spin.value = 1
	_enemy_count_spin.custom_minimum_size = Vector2(60, 0)
	enemy_row.add_child(_enemy_count_spin)

	vbox.add_child(HSeparator.new())

	# ── 地形設定 ──────────────────────────────────────────────
	var terrain_label := Label.new()
	terrain_label.text = "地形設定"
	terrain_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(terrain_label)

	# 高地開關
	_highland_checkbox = CheckBox.new()
	_highland_checkbox.text = "啟用高地地形"
	_highland_checkbox.button_pressed = false
	_highland_checkbox.add_theme_font_size_override("font_size", 13)
	_highland_checkbox.toggled.connect(_on_highland_toggled)
	vbox.add_child(_highland_checkbox)

	# 高地細節（預設隱藏）
	_highland_detail = VBoxContainer.new()
	_highland_detail.add_theme_constant_override("separation", 6)
	_highland_detail.visible = false
	vbox.add_child(_highland_detail)

	var elev_row := HBoxContainer.new()
	elev_row.add_theme_constant_override("separation", 8)
	_highland_detail.add_child(elev_row)

	var elev_label := Label.new()
	elev_label.text = "最高高度"
	elev_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	elev_row.add_child(elev_label)

	_elevation_spin = SpinBox.new()
	_elevation_spin.min_value = 1
	_elevation_spin.max_value = 3
	_elevation_spin.value = 1
	_elevation_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	elev_row.add_child(_elevation_spin)

	var disp_row := HBoxContainer.new()
	disp_row.add_theme_constant_override("separation", 8)
	_highland_detail.add_child(disp_row)

	var disp_label := Label.new()
	disp_label.text = "高地分散度"
	disp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	disp_row.add_child(disp_label)

	_dispersion_slider = HSlider.new()
	_dispersion_slider.min_value = 0.0
	_dispersion_slider.max_value = 1.0
	_dispersion_slider.step = 0.1
	_dispersion_slider.value = 0.5
	_dispersion_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	disp_row.add_child(_dispersion_slider)

	var disp_val := Label.new()
	disp_val.text = "0.5"
	disp_val.custom_minimum_size = Vector2(32, 0)
	disp_val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dispersion_slider.value_changed.connect(func(v: float): disp_val.text = "%.1f" % v)
	disp_row.add_child(disp_val)

	# 地表效果（獨立於高地，平坦地圖也可用）
	var surface_section := VBoxContainer.new()
	surface_section.add_theme_constant_override("separation", 6)
	vbox.add_child(surface_section)

	var surface_label := Label.new()
	surface_label.text = "地表效果"
	surface_label.add_theme_font_size_override("font_size", 13)
	surface_section.add_child(surface_label)

	var surface_row := HBoxContainer.new()
	surface_row.add_theme_constant_override("separation", 8)
	surface_section.add_child(surface_row)

	var stype_label := Label.new()
	stype_label.text = "類型"
	stype_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	surface_row.add_child(stype_label)

	_surface_option = OptionButton.new()
	_surface_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for choice: Dictionary in SURFACE_CHOICES:
		_surface_option.add_item(choice["label"])
	_surface_option.select(0)
	_surface_option.item_selected.connect(_on_surface_selected)
	surface_row.add_child(_surface_option)

	var cov_row := HBoxContainer.new()
	cov_row.add_theme_constant_override("separation", 8)
	surface_section.add_child(cov_row)

	var cov_label := Label.new()
	cov_label.text = "覆蓋率"
	cov_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cov_row.add_child(cov_label)

	_surface_coverage_slider = HSlider.new()
	_surface_coverage_slider.min_value = 0.0
	_surface_coverage_slider.max_value = 1.0
	_surface_coverage_slider.step = 0.05
	_surface_coverage_slider.value = 0.3
	_surface_coverage_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cov_row.add_child(_surface_coverage_slider)

	_surface_coverage_label = Label.new()
	_surface_coverage_label.text = "30%"
	_surface_coverage_label.custom_minimum_size = Vector2(36, 0)
	_surface_coverage_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_surface_coverage_slider.value_changed.connect(func(v: float): _surface_coverage_label.text = "%d%%" % int(v * 100))
	cov_row.add_child(_surface_coverage_label)

	# 初始狀態：預設「無」surface，隱藏覆蓋率滑條
	_on_surface_selected(0)

	var mage_environment_row := HBoxContainer.new()
	mage_environment_row.add_theme_constant_override("separation", 8)
	surface_section.add_child(mage_environment_row)
	var mage_environment_label := Label.new()
	mage_environment_label.text = "法師測試環境"
	mage_environment_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mage_environment_row.add_child(mage_environment_label)
	_mage_environment_option = OptionButton.new()
	_mage_environment_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for choice: Dictionary in MAGE_ENVIRONMENT_CHOICES:
		_mage_environment_option.add_item(choice["label"])
	_mage_environment_option.select(0)
	mage_environment_row.add_child(_mage_environment_option)

	vbox.add_child(HSeparator.new())

	# ── 操作按鈕 ──────────────────────────────────────────────
	var btn_start := Button.new()
	btn_start.text = "開始測試"
	btn_start.custom_minimum_size = Vector2(0, 48)
	btn_start.add_theme_font_size_override("font_size", 16)
	btn_start.pressed.connect(_on_start_test)
	vbox.add_child(btn_start)
	
	var btn_back := Button.new()
	btn_back.text = "返回主選單"
	btn_back.custom_minimum_size = Vector2(0, 36)
	btn_back.pressed.connect(func(): get_tree().change_scene_to_file(MAIN_MENU_SCENE))
	vbox.add_child(btn_back)

func _get_selected_player_ids() -> Array[String]:
	var ids: Array[String] = []
	for i: int in range(_player_checkboxes.size()):
		if _player_checkboxes[i].button_pressed:
			ids.append(PLAYER_CHOICES[i]["id"])
	return ids

func _get_selected_enemy_id() -> String:
	var idx: int = _enemy_option.get_selected()
	if idx >= 0 and idx < ENEMY_CHOICES.size():
		return ENEMY_CHOICES[idx]["id"]
	return "enemy_warrior"

func _should_force_enemy_push() -> bool:
	if _battle_started:
		return _force_enemy_push
	var idx: int = _enemy_option.get_selected()
	if idx < 0 or idx >= ENEMY_CHOICES.size():
		return false
	return bool(ENEMY_CHOICES[idx].get("force_push", false))

func _get_selected_enemy_count() -> int:
	return int(_enemy_count_spin.value)

func _get_selected_test_scenario() -> String:
	if _battle_started:
		return _selected_test_scenario_id
	var idx: int = _scenario_option.get_selected()
	if idx >= 0 and idx < TEST_SCENARIO_CHOICES.size():
		return String(TEST_SCENARIO_CHOICES[idx]["id"])
	return "free"

func _on_scenario_selected(idx: int) -> void:
	var scenario_id: String = String(TEST_SCENARIO_CHOICES[idx]["id"])
	var locked: bool = scenario_id != "free"
	for i: int in range(_player_checkboxes.size()):
		_player_checkboxes[i].button_pressed = i == 0 if locked else _player_checkboxes[i].button_pressed
		_player_checkboxes[i].disabled = locked
	_enemy_option.select(0 if locked else _enemy_option.get_selected())
	_enemy_option.disabled = locked
	_enemy_count_spin.value = 1 if locked else _enemy_count_spin.value
	_enemy_count_spin.editable = not locked
	_highland_checkbox.button_pressed = false if locked else _highland_checkbox.button_pressed
	_highland_checkbox.disabled = locked
	_highland_detail.visible = _highland_checkbox.button_pressed and not locked

func _on_highland_toggled(enabled: bool) -> void:
	_highland_detail.visible = enabled

func _on_surface_selected(idx: int) -> void:
	var surface_id: String = SURFACE_CHOICES[idx]["id"]
	var show_coverage: bool = (surface_id != "none")
	_surface_coverage_slider.visible = show_coverage
	if _surface_coverage_label != null:
		_surface_coverage_label.visible = show_coverage
	# 隱藏/顯示覆蓋率列的 label
	var cov_row: Control = _surface_coverage_slider.get_parent() as Control
	if cov_row != null:
		for child in cov_row.get_children():
			child.visible = show_coverage

func _get_selected_surface_id() -> String:
	var idx: int = _surface_option.get_selected()
	if idx >= 0 and idx < SURFACE_CHOICES.size():
		return SURFACE_CHOICES[idx]["id"]
	return "none"

func _get_surface_coverage() -> float:
	return float(_surface_coverage_slider.value)

func _get_selected_mage_environment_id() -> String:
	var idx := _mage_environment_option.get_selected()
	if idx >= 0 and idx < MAGE_ENVIRONMENT_CHOICES.size():
		return String(MAGE_ENVIRONMENT_CHOICES[idx]["id"])
	return "none"

func _is_highland_enabled() -> bool:
	return _highland_checkbox.button_pressed

func _get_max_elevation() -> int:
	return int(_elevation_spin.value)

func _get_hill_dispersion() -> float:
	return float(_dispersion_slider.value)

# ═══════════════════════════════════════════════════════════════
#  開始測試
# ═══════════════════════════════════════════════════════════════

func _on_start_test() -> void:
	var player_ids: Array[String] = _get_selected_player_ids()
	if player_ids.is_empty():
		# 顯示提示：至少選一個角色
		_show_setup_warning("請至少選擇一個測試角色！")
		return
	
	_original_enemy_id = _get_selected_enemy_id()
	_original_enemy_count = _get_selected_enemy_count()
	_selected_test_scenario_id = _get_selected_test_scenario()
	_force_enemy_push = _should_force_enemy_push()
	
	# 移除設定面板
	if _setup_overlay != null:
		_setup_overlay.queue_free()
		_setup_overlay = null
	
	# 載入單位資料
	_unit_data_by_id = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	if _unit_data_by_id.is_empty():
		push_error("No unit data loaded from CSV: %s" % UNIT_DATA_CSV)
		return
	
	# 建立動態 level_config
	level_config = _build_skill_test_level_config(player_ids)
	
	# 初始化地圖與單位（來自 BaseBattleLevelScene 的流程）
	_apply_level_and_redraw()
	input_handler.grid = _grid()
	_center_camera_to_map()
	
	if input_handler != null:
		input_handler.set_process_unhandled_input(true)
	
	_spawn_units_from_config()
	_configure_scenario_enemy_skills()
	
	# 設定 BattleUI 與 BattleManager
	battle_ui.battle_manager = battle_manager
	battle_ui.debug_enemy_reset_provider = Callable(self, "debug_reset_enemies")
	battle_ui.debug_enemy_position_provider = Callable(self, "debug_get_original_enemy_positions")
	battle_ui.visible = true
	
	# 隱藏勝利/敗北疊層的返回按鈕，改用自訂
	battle_ui.set_victory_return("", "")
	battle_ui.set_defeat_return("", "")
	
	# 啟用技能測試模式
	battle_manager.skill_test_mode = true
	
	# 開始戰鬥
	battle_manager.start_battle()
	_battle_started = true
	
	# 監聽單位死亡事件（用於自動重生）
	if EventBus != null:
		EventBus.unit_died.connect(_on_unit_died_skill_test)
	
	# 在 HUD 加入自訂按鈕
	_add_skill_test_hud_buttons()

func _configure_scenario_enemy_skills() -> void:
	if _selected_test_scenario_id != "cliff_fall" and not _force_enemy_push:
		return
	var push_skill = SkillDataCsvLoader.load_skill("warrior_push")
	if push_skill == null:
		push_error("Skill test could not load warrior_push for the cliff scenario.")
		return
	# 戰鬥尚未開始時 BattleManager 尚未收集 all_units；直接掃描場景中的
	# 已生成單位，確保第一回合前技能已注入。
	for unit in units_layer.get_children():
		if unit == null or not is_instance_valid(unit) or unit.data == null:
			continue
		if unit.data.team != 1 or String(unit.data.unit_name_key) != "unit.enemy_warrior.name":
			continue
		var has_push: bool = false
		for existing_skill in unit.data.get_effective_skills():
			if existing_skill != null and String(existing_skill.skill_name_key) == "skill.warrior_push.name":
				has_push = true
				break
		if not has_push:
			unit.data.skills.append(push_skill)

# ═══════════════════════════════════════════════════════════════
#  動態關卡配置
# ═══════════════════════════════════════════════════════════════

func _build_skill_test_level_config(player_ids: Array[String]) -> LevelConfigData:
	var r: int = map_radius
	var enemy_id: String = _original_enemy_id
	var enemy_count: int = _original_enemy_count
	var scenario_id: String = _selected_test_scenario_id

	# 先計算 spawn cell（在隨機地圖或平坦地圖上都使用）
	# 軸座標中 q 與 r_ax 共同決定是否仍在六角邊界內。
	# 多人時若固定在最左欄，排在最上方的第一位（預設為戰士）
	# 會超出地圖半徑而被 _spawn_unit() 略過；依隊伍人數往內縮欄位，
	# 便能維持兩格間距且保證四名可選角色皆落在合法 cell。
	var player_col: int = -r + maxi(1, player_ids.size() - 1)
	var player_start_row: int = -(player_ids.size() - 1)
	var player_spawn_cells: Array[Vector2i] = []
	for i: int in range(player_ids.size()):
		player_spawn_cells.append(Vector2i(player_col, player_start_row + i * 2))

	var enemy_col: int = r - 1
	var enemy_start_row: int = -(enemy_count - 1)
	var enemy_spawn_cells: Array[Vector2i] = []
	for i: int in range(enemy_count):
		enemy_spawn_cells.append(Vector2i(enemy_col, enemy_start_row + i * 2))

	# 核心驗證：戰士與敵人相隔兩格，敵人背後是一格高地。
	# 開局即可測試兩格單位指定突進，但不會把戰士直接貼在敵人面前。
	if scenario_id == "push_collision":
		player_spawn_cells = [Vector2i(-2, 0)]
		enemy_spawn_cells = [Vector2i(0, 0)]
	elif scenario_id == "cliff_fall":
		# 雙方緊鄰生在同一座高地平台；敵方可將戰士推向右側低地，
		# 戰士也能立刻朝相同方向肩撞敵人測試墜落連段。
		player_spawn_cells = [Vector2i(-1, 0)]
		enemy_spawn_cells = [Vector2i(0, 0)]

	var config: LevelConfigData
	if _is_highland_enabled():
		config = _build_random_terrain_config(r, player_ids, enemy_id, enemy_count)
	else:
		config = LevelConfigData.new()
		config.map_radius = r

	# 預定出生格可能超出六角邊界或落在隨機地形的阻擋格；
	# 逐一驗證，必要時改挑最近的合法空格，避免單位被靜默略過。
	var used_spawn_cells: Dictionary = {}
	player_spawn_cells = _resolve_valid_spawn_cells(config, player_spawn_cells, used_spawn_cells)
	enemy_spawn_cells = _resolve_valid_spawn_cells(config, enemy_spawn_cells, used_spawn_cells)

	# 覆蓋 spawn 位置（確保使用我們計算的排列）
	config.player_spawns.clear()
	config.enemy_spawns.clear()
	for i: int in range(player_ids.size()):
		var spawn := LevelSpawnData.new()
		spawn.unit_id = player_ids[i]
		spawn.cell = player_spawn_cells[i]
		config.player_spawns.append(spawn)
	for i: int in range(enemy_count):
		var spawn := LevelSpawnData.new()
		spawn.unit_id = enemy_id
		spawn.cell = enemy_spawn_cells[i]
		config.enemy_spawns.append(spawn)

	if scenario_id == "push_collision":
		_add_single_highland_tile(config, Vector2i(1, 0))
	elif scenario_id == "cliff_fall":
		_add_highland_platform(config, [Vector2i(-1, 0), Vector2i(0, 0)], 2)

	# 地表效果：對應 tiles 設定 surface_id
	var surface_id: String = _get_selected_surface_id()
	if surface_id != "none":
		_apply_surface_to_config(config, surface_id)
	_apply_mage_environment_to_config(config, _get_selected_mage_environment_id())

	return config

func _resolve_valid_spawn_cells(config: LevelConfigData, requested_cells: Array[Vector2i], used_cells: Dictionary) -> Array[Vector2i]:
	var resolved: Array[Vector2i] = []
	var candidates: Array[Vector2i] = []
	var radius: int = config.map_radius
	for q: int in range(-radius, radius + 1):
		for r_ax: int in range(-radius, radius + 1):
			var candidate := Vector2i(q, r_ax)
			if maxi(maxi(abs(q), abs(r_ax)), abs(q + r_ax)) > radius:
				continue
			if not _is_spawn_cell_blocked(config, candidate):
				candidates.append(candidate)

	for requested in requested_cells:
		var chosen: Vector2i = requested
		if not _is_valid_free_spawn_cell(config, chosen, used_cells):
			var ranked: Array[Vector2i] = candidates.duplicate()
			ranked.sort_custom(func(a: Vector2i, b: Vector2i): return _hex_distance(a, requested) < _hex_distance(b, requested))
			chosen = Vector2i(-9999, -9999)
			for candidate in ranked:
				if _is_valid_free_spawn_cell(config, candidate, used_cells):
					chosen = candidate
					break
		if chosen == Vector2i(-9999, -9999):
			push_error("Skill test could not find a valid spawn cell.")
			continue
		used_cells[chosen] = true
		resolved.append(chosen)
	return resolved

func _is_valid_free_spawn_cell(config: LevelConfigData, cell: Vector2i, used_cells: Dictionary) -> bool:
	var radius: int = config.map_radius
	if maxi(maxi(abs(cell.x), abs(cell.y)), abs(cell.x + cell.y)) > radius:
		return false
	return not used_cells.has(cell) and not _is_spawn_cell_blocked(config, cell)

func _is_spawn_cell_blocked(config: LevelConfigData, cell: Vector2i) -> bool:
	var tile := _find_tile_in_config(config, cell)
	if tile == null:
		return false
	if tile.tile_type == LevelTileData.TileType.OBSTACLE:
		return true
	return tile.terrain_variant == "chasm" or tile.terrain_variant == "deep_water"

func _hex_distance(a: Vector2i, b: Vector2i) -> int:
	var dq: int = a.x - b.x
	var dr: int = a.y - b.y
	return (abs(dq) + abs(dr) + abs(dq + dr)) / 2

func _add_single_highland_tile(config: LevelConfigData, cell: Vector2i) -> void:
	var tile := LevelTileData.new()
	tile.cell = cell
	tile.tile_type = LevelTileData.TileType.NORMAL
	tile.height = config.base_height + 1
	tile.surface_id = "none"
	tile.terrain_variant = "mountain"
	config.tiles.append(tile)

func _add_highland_platform(config: LevelConfigData, cells: Array[Vector2i], height: int) -> void:
	for cell in cells:
		var tile := LevelTileData.new()
		tile.cell = cell
		tile.tile_type = LevelTileData.TileType.NORMAL
		tile.height = config.base_height + height
		tile.surface_id = "none"
		tile.terrain_variant = "mountain"
		config.tiles.append(tile)

func _build_random_terrain_config(map_r: int, player_ids: Array[String], enemy_id: String, enemy_count: int) -> LevelConfigData:
	var gen = RandomMapGeneratorScript.new()
	gen.hex_mode = true
	gen.map_width = map_r * 2 + 1
	gen.map_height = map_r * 2 + 1
	gen.max_elevation = _get_max_elevation()
	gen.hill_dispersion = _get_hill_dispersion()
	gen.hill_density = 0.15
	gen.allow_obstacles = false
	gen.obstacle_density = 0.0
	gen.ramp_density = 0.60
	gen.surface_coverage = 0.0  # surface 由我們自己控制
	var empty_surfaces: Array[String] = []
	gen.allowed_surfaces = empty_surfaces
	gen.cluster_strength = 0.20
	gen.player_unit_ids = player_ids
	var enemy_ids: Array[String] = []
	for _i in range(enemy_count):
		enemy_ids.append(enemy_id)
	gen.enemy_unit_ids = enemy_ids
	gen.attack_direction = RandomMapGeneratorScript.ATTACK_DIR_RANDOM
	return gen.generate()

func _apply_surface_to_config(config: LevelConfigData, surface_id: String) -> void:
	var coverage: float = _get_surface_coverage()
	if coverage <= 0.0:
		return

	var r: int = config.map_radius

	# 收集所有可繪製 surface 的 cell（排除 spawn 格）
	var spawn_cells: Dictionary = {}
	for spawn in config.player_spawns:
		if spawn != null:
			spawn_cells[spawn.cell] = true
	for spawn in config.enemy_spawns:
		if spawn != null:
			spawn_cells[spawn.cell] = true

	var candidates: Array[Vector2i] = []
	for q: int in range(-r, r + 1):
		for r_ax: int in range(-r, r + 1):
			var cell := Vector2i(q, r_ax)
			# 僅納入 hex-radius 範圍內的 cell（axial distance ≤ r）
			var dist: int = maxi(maxi(abs(cell.x), abs(cell.y)), abs(cell.x + cell.y))
			if dist > r:
				continue
			if spawn_cells.has(cell):
				continue
			# 跳過 ramp / obstacle（如果 config 中有定義）
			var tile := _find_tile_in_config(config, cell)
			if tile != null:
				if tile.tile_type == LevelTileData.TileType.RAMP:
					continue
				if tile.tile_type == LevelTileData.TileType.OBSTACLE:
					continue
			candidates.append(cell)

	if candidates.is_empty():
		return

	# 根據覆蓋率隨機挑選
	var target_count: int = maxi(1, int(candidates.size() * coverage))
	candidates.shuffle()
	for i: int in range(mini(target_count, candidates.size())):
		var cell: Vector2i = candidates[i]
		var tile := _find_tile_in_config(config, cell)
		if tile == null:
			tile = LevelTileData.new()
			tile.cell = cell
			tile.tile_type = LevelTileData.TileType.NORMAL
			tile.height = config.base_height if config.base_height > 0 else 0
			tile.surface_id = surface_id
			tile.terrain_variant = "plains"
			tile.ramp_uphill_dir = Vector2i(1, 0)
			config.tiles.append(tile)
		else:
			tile.surface_id = surface_id

func _apply_mage_environment_to_config(config: LevelConfigData, environment_id: String) -> void:
	var placements: Dictionary = {}
	var anchor := Vector2i(-1, 0)
	if not config.player_spawns.is_empty() and config.player_spawns[0] != null:
		var player_anchor: Vector2i = config.player_spawns[0].cell
		var toward_enemy := Vector2i(1, 0)
		if not config.enemy_spawns.is_empty() and config.enemy_spawns[0] != null:
			toward_enemy = _hex_step_toward(player_anchor, config.enemy_spawns[0].cell)
		# 半徑 3 的大型區域從前方第四格開始，避免出生時就覆蓋玩家。
		anchor = player_anchor + toward_enemy * 4
	if environment_id.begins_with("enemy_") and not config.enemy_spawns.is_empty() and config.enemy_spawns[0] != null:
		var total_cell := Vector2i.ZERO
		var spawn_count := 0
		for spawn in config.enemy_spawns:
			if spawn != null:
				total_cell += spawn.cell
				spawn_count += 1
		if spawn_count > 0:
			anchor = Vector2i(roundi(float(total_cell.x) / spawn_count), roundi(float(total_cell.y) / spawn_count))
	# 半徑 3 的連通六角地表共有 37 格（舊版為 10 格），並以敵群中心作錨點。
	# 靠近地圖邊界時會裁掉越界格，但仍優先保留所有合法格。
	var cluster_offsets: Array[Vector2i] = []
	for q in range(-3, 4):
		for r in range(-3, 4):
			var offset := Vector2i(q, r)
			if _hex_distance(Vector2i.ZERO, offset) <= 3:
				cluster_offsets.append(offset)
	var cluster_surface := ""
	match environment_id:
		"water_pool":
			cluster_surface = "water"
		"oil_patch":
			cluster_surface = "oil"
		"electrified_pool":
			cluster_surface = "electrified_water"
		"ice_patch":
			cluster_surface = "ice"
		"element_mix":
			for offset in cluster_offsets:
				if offset.x <= 0:
					placements[anchor + offset] = "water"
				else:
					placements[anchor + offset] = "oil"
		"enemy_fire_cluster":
			cluster_surface = "fire"
		"enemy_ice_cluster":
			cluster_surface = "ice"
		"enemy_electrified_cluster":
			cluster_surface = "electrified_water"
		_:
			return
	if not cluster_surface.is_empty():
		for offset in cluster_offsets:
			placements[anchor + offset] = cluster_surface
	for cell_variant in placements.keys():
		var cell: Vector2i = cell_variant
		if not _is_inside_map_hex(config, cell) or _is_player_spawn_cell(config, cell):
			continue
		var tile := _find_tile_in_config(config, cell)
		if tile == null:
			tile = LevelTileData.new()
			tile.cell = cell
			tile.tile_type = LevelTileData.TileType.NORMAL
			tile.height = config.base_height if config.base_height > 0 else 0
			tile.terrain_variant = "plains"
			tile.ramp_uphill_dir = Vector2i(1, 0)
			config.tiles.append(tile)
		tile.surface_id = String(placements[cell])

func _is_inside_map_hex(config: LevelConfigData, cell: Vector2i) -> bool:
	var radius: int = config.map_radius
	return maxi(maxi(abs(cell.x), abs(cell.y)), abs(cell.x + cell.y)) <= radius

func _is_player_spawn_cell(config: LevelConfigData, cell: Vector2i) -> bool:
	for spawn in config.player_spawns:
		if spawn != null and spawn.cell == cell:
			return true
	return false

func _hex_step_toward(from_cell: Vector2i, target_cell: Vector2i) -> Vector2i:
	var best_step := Vector2i(1, 0)
	var best_distance := _hex_distance(from_cell + best_step, target_cell)
	for step in [Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1)]:
		var distance := _hex_distance(from_cell + step, target_cell)
		if distance < best_distance:
			best_step = step
			best_distance = distance
	return best_step

func _find_tile_in_config(config: LevelConfigData, cell: Vector2i) -> LevelTileData:
	for tile in config.tiles:
		if tile != null and tile.cell == cell:
			return tile
	return null

func _get_default_level_config() -> LevelConfigData:
	return level_config

# ═══════════════════════════════════════════════════════════════
#  自動重生 logic
# ═══════════════════════════════════════════════════════════════

func _on_unit_died_skill_test(unit) -> void:
	if not _battle_started:
		return
	if _respawn_pending:
		return
	
	# 檢查是否還有敵方存活
	var enemies_alive := false
	for u in battle_manager.all_units:
		if is_instance_valid(u) and u.is_alive and u.data != null and u.data.team == 1:
			enemies_alive = true
			break
	
	if not enemies_alive:
		_respawn_pending = true
		# 延遲重生，避免在動畫/技能執行中干擾
		call_deferred("_respawn_enemies")

func _respawn_enemies() -> void:
	if not _battle_started:
		_respawn_pending = false
		return
	
	var ids: Array[String] = []
	var positions: Array = []
	for spawn in level_config.enemy_spawns:
		if spawn != null:
			ids.append(spawn.unit_id)
			positions.append(spawn.cell)
	
	# 使用既有 debug 重生邏輯
	debug_reset_enemies(ids, positions)
	_configure_scenario_enemy_skills()
	
	_respawn_pending = false

func _get_enemy_display_name(enemy_id: String) -> String:
	for choice: Dictionary in ENEMY_CHOICES:
		if choice["id"] == enemy_id:
			return choice["label"]
	return enemy_id

# ═══════════════════════════════════════════════════════════════
#  HUD 自訂按鈕
# ═══════════════════════════════════════════════════════════════

func _add_skill_test_hud_buttons() -> void:
	if battle_ui == null:
		return
	
	var main_hud: Control = battle_ui.get_node_or_null("MainHUD")
	if main_hud == null:
		return
	
	# 「返回設定」按鈕（右上角）
	var btn_return := Button.new()
	btn_return.text = "返回設定"
	btn_return.custom_minimum_size = Vector2(110, 34)
	btn_return.anchor_left = 1.0
	btn_return.anchor_top = 0.0
	btn_return.anchor_right = 1.0
	btn_return.anchor_bottom = 0.0
	btn_return.offset_left = -130
	btn_return.offset_top = 10
	btn_return.offset_right = -10
	btn_return.offset_bottom = 44
	btn_return.pressed.connect(_return_to_setup)
	main_hud.add_child(btn_return)
	
	# 重生按鈕（手動觸發）
	var btn_respawn := Button.new()
	btn_respawn.text = "手動重生敵人"
	btn_respawn.custom_minimum_size = Vector2(120, 34)
	btn_respawn.anchor_left = 1.0
	btn_respawn.anchor_top = 0.0
	btn_respawn.anchor_right = 1.0
	btn_respawn.anchor_bottom = 0.0
	btn_respawn.offset_left = -130
	btn_respawn.offset_top = 50
	btn_respawn.offset_right = -10
	btn_respawn.offset_bottom = 84
	btn_respawn.pressed.connect(func():
		_respawn_pending = false
		_respawn_enemies()
	)
	main_hud.add_child(btn_respawn)

func _return_to_setup() -> void:
	# 清除狀態並重新載入此場景
	if battle_manager != null and battle_manager.has_method("abort_battle"):
		battle_manager.abort_battle()
	_battle_started = false
	get_tree().reload_current_scene()

# ═══════════════════════════════════════════════════════════════
#  輔助
# ═══════════════════════════════════════════════════════════════

func _show_setup_warning(msg: String) -> void:
	if _setup_overlay == null:
		return
	var warn := Label.new()
	warn.text = msg
	warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warn.add_theme_color_override("font_color", Color(1.0, 0.35, 0.25, 1.0))
	warn.add_theme_font_size_override("font_size", 14)
	# 找到 vbox 並插入警告（路徑：overlay → margin → panel → scroll → vbox）
	var margin: MarginContainer = _setup_overlay.get_child(1) as MarginContainer
	if margin != null:
		var panel2: PanelContainer = margin.get_child(0) as PanelContainer
		if panel2 != null:
			var scroll2: ScrollContainer = panel2.get_child(0) as ScrollContainer
			if scroll2 != null:
				var vbox2: VBoxContainer = scroll2.get_child(0) as VBoxContainer
				if vbox2 != null:
					vbox2.add_child(warn)
					# 2 秒後自動移除
					get_tree().create_timer(2.0).timeout.connect(func():
						if is_instance_valid(warn):
							warn.queue_free()
					)
