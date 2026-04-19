## DebugSkillPicker.gd — 開發期技能注入面板（僅 Debug 用）
## 快捷鍵：F2 開啟/關閉
## 使用：點擊職業頁籤 → 點擊技能按鈕 → 選擇注入模式（加入 / 取代）
## 目標單位為當前 BattleUI 的 _focus_unit

extends CanvasLayer

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")

# ── 所有可注入的技能，按職業分組 ──────────────────────────────
const SKILL_POOL: Dictionary = {
	"⚔ 戰士": [
		"warrior_01_battering_drive", "warrior_02_bulwark_step", "warrior_03_iron_pin",
		"warrior_04_rampart_hook",    "warrior_05_faultline_cleave", "warrior_06_wall_sentence",
		"warrior_07_phalanx_exchange","warrior_08_seismic_guard",    "warrior_09_breach_lane",
		"warrior_10_ember_ram",
	],
	"🔮 法師": [
		"mage_01_elemental_surge",    "mage_02_steam_veil",         "mage_03_ice_bridge",
		"mage_04_delayed_detonation", "mage_05_arc_lens",            "mage_06_frost_parallax",
		"mage_07_tempest_drop",       "mage_08_cinder_grid",         "mage_09_gravity_well",
		"mage_10_phase_mortar",
	],
	"🗡 盜賊": [
		"rogue_01_shadow_exchange",   "rogue_02_wire_trip",          "rogue_03_oil_skate",
		"rogue_04_vapor_cut",         "rogue_05_chain_drag",          "rogue_06_backline_tax",
		"rogue_07_glass_step",        "rogue_08_predator_arc",        "rogue_09_static_thread",
		"rogue_10_night_harvest",
	],
	"✝ 牧師": [
		"cleric_01_purifying_spring", "cleric_02_ap_tithe",          "cleric_03_guiding_lift",
		"cleric_04_consecrated_lane", "cleric_05_burden_transfer",    "cleric_06_vow_of_intercept",
		"cleric_07_shaded_communion", "cleric_08_clockwork_benediction","cleric_09_last_light",
		"cleric_10_judgment_exchange",
	],
}

# ── 節點引用 ──────────────────────────────────────────────────
var _panel: PanelContainer
var _title_label: Label
var _mode_label: Label
var _tab_bar: HBoxContainer
var _skill_grid: GridContainer
var _status_label: Label
var _btn_replace: Button
var _btn_add: Button
var _btn_reset: Button
var _btn_close: Button

# ── 狀態 ──────────────────────────────────────────────────────
var _target_unit = null           # 目前注入目標單位
var _on_skills_changed: Callable  # 回呼：注入後通知 BattleUI 刷新技能按鈕
var _selected_skill_id: String = ""
var _current_tab: String = ""
var _tab_buttons: Dictionary = {}
var _replace_mode: bool = false   # true=取代全部技能；false=新增

# ─────────────────────────────────────────────────────────────
func _ready() -> void:
	layer = 128
	_build_ui()
	hide()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and visible:
			hide()
			get_viewport().set_input_as_handled()

# ── 公開 API ──────────────────────────────────────────────────

func open(unit, on_skills_changed: Callable) -> void:
	_target_unit     = unit
	_on_skills_changed = on_skills_changed
	_selected_skill_id = ""
	_replace_mode    = false
	_update_status_label()
	show()
	_select_tab(_current_tab if _current_tab != "" else SKILL_POOL.keys()[0])

func toggle(unit, on_skills_changed: Callable) -> void:
	if visible:
		hide()
	else:
		open(unit, on_skills_changed)

# ── UI 建構 ──────────────────────────────────────────────────

func _build_ui() -> void:
	# 半透明背景阻擋點擊穿透
	var bg := ColorRect.new()
	bg.color              = Color(0, 0, 0, 0.55)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter       = Control.MOUSE_FILTER_STOP
	add_child(bg)

	# 主面板（左側固定寬度）
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_panel.custom_minimum_size = Vector2(360, 0)
	_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_panel.add_child(vbox)

	# 標題列
	var title_row := HBoxContainer.new()
	vbox.add_child(title_row)

	_title_label = Label.new()
	_title_label.text = "[DEBUG] 技能注入"
	_title_label.add_theme_font_size_override("font_size", 16)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_title_label)

	_btn_close = Button.new()
	_btn_close.text = "✕"
	_btn_close.custom_minimum_size = Vector2(32, 32)
	_btn_close.pressed.connect(hide)
	title_row.add_child(_btn_close)

	# 模式說明
	_mode_label = Label.new()
	_mode_label.text = "選擇目標單位後使用 F2 開啟"
	_mode_label.add_theme_font_size_override("font_size", 11)
	_mode_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
	_mode_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_mode_label)

	# 分隔線
	var sep := HSeparator.new()
	vbox.add_child(sep)

	# 職業頁籤列
	_tab_bar = HBoxContainer.new()
	_tab_bar.add_theme_constant_override("separation", 4)
	vbox.add_child(_tab_bar)

	# 技能清單（可滾動）
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 300)
	vbox.add_child(scroll)

	_skill_grid = GridContainer.new()
	_skill_grid.columns = 2
	_skill_grid.add_theme_constant_override("h_separation", 6)
	_skill_grid.add_theme_constant_override("v_separation", 6)
	_skill_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_skill_grid)

	# 底部操作列
	var sep2 := HSeparator.new()
	vbox.add_child(sep2)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 6)
	vbox.add_child(action_row)

	_btn_add = Button.new()
	_btn_add.text = "➕ 新增到單位"
	_btn_add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_add.disabled = true
	_btn_add.pressed.connect(_on_inject_pressed.bind(false))
	action_row.add_child(_btn_add)

	_btn_replace = Button.new()
	_btn_replace.text = "🔄 取代全部技能"
	_btn_replace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_replace.disabled = true
	_btn_replace.pressed.connect(_on_inject_pressed.bind(true))
	action_row.add_child(_btn_replace)

	var action_row2 := HBoxContainer.new()
	action_row2.add_theme_constant_override("separation", 6)
	vbox.add_child(action_row2)

	_btn_reset = Button.new()
	_btn_reset.text = "↩ 還原職業技能"
	_btn_reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_reset.pressed.connect(_on_reset_pressed)
	action_row2.add_child(_btn_reset)

	# 狀態列
	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", Color(0.6, 0.95, 0.6))
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status_label)

	# 建立頁籤按鈕
	for tab_name in SKILL_POOL.keys():
		var btn := Button.new()
		btn.text = tab_name
		btn.toggle_mode = true
		btn.custom_minimum_size = Vector2(70, 28)
		btn.pressed.connect(_select_tab.bind(tab_name))
		_tab_bar.add_child(btn)
		_tab_buttons[tab_name] = btn

func _select_tab(tab_name: String) -> void:
	_current_tab = tab_name
	_selected_skill_id = ""
	_update_action_buttons()

	# 高亮選中頁籤
	for key in _tab_buttons:
		var b: Button = _tab_buttons[key]
		b.button_pressed = (key == tab_name)

	# 清空舊技能按鈕
	for child in _skill_grid.get_children():
		child.queue_free()

	var skills: Array = SKILL_POOL.get(tab_name, [])
	for skill_id in skills:
		var sd: SkillData = SkillDataCsvLoader.load_skill(skill_id)
		var display: String = skill_id
		if sd != null:
			display = sd.get_display_name()
		var ap_text := "AP:?" if sd == null else "AP:%d" % sd.ap_cost

		var btn := Button.new()
		btn.text = "%s\n%s" % [display, ap_text]
		btn.custom_minimum_size = Vector2(152, 52)
		btn.clip_text = true
		btn.toggle_mode = true
		btn.tooltip_text = skill_id
		btn.pressed.connect(_on_skill_selected.bind(skill_id, btn))
		_skill_grid.add_child(btn)

func _on_skill_selected(skill_id: String, source_btn: Button) -> void:
	_selected_skill_id = skill_id
	# 取消其他按鈕的 toggle 狀態
	for child in _skill_grid.get_children():
		if child is Button and child != source_btn:
			child.button_pressed = false
	source_btn.button_pressed = true
	_update_action_buttons()
	_update_status_label()

func _on_inject_pressed(replace_all: bool) -> void:
	if _selected_skill_id == "" or _target_unit == null:
		return
	if not is_instance_valid(_target_unit):
		_set_status("❌ 目標單位已失效", Color(1, 0.4, 0.4))
		return

	var skill = SkillDataCsvLoader.load_skill(_selected_skill_id)
	if skill == null:
		_set_status("❌ 無法載入技能：%s" % _selected_skill_id, Color(1, 0.4, 0.4))
		return

	var data = _target_unit.data
	if data == null:
		_set_status("❌ 單位沒有 data 物件", Color(1, 0.4, 0.4))
		return

	if replace_all:
		data.skills = [skill]
		_set_status("✅ 已取代技能 → %s" % skill.get_display_name(), Color(0.6, 1.0, 0.6))
	else:
		# 避免重複新增同一技能
		for existing in data.skills:
			if existing is SkillData and existing.skill_name_key == skill.skill_name_key:
				_set_status("⚠ 技能已存在於單位", Color(1.0, 0.9, 0.4))
				return
		data.skills.append(skill)
		_set_status("✅ 已新增 → %s（共 %d 個技能）" % [skill.get_display_name(), data.skills.size()], Color(0.6, 1.0, 0.6))

	if _on_skills_changed.is_valid():
		_on_skills_changed.call(_target_unit)

func _on_reset_pressed() -> void:
	if _target_unit == null or not is_instance_valid(_target_unit):
		_set_status("❌ 無目標單位", Color(1, 0.4, 0.4))
		return
	var data = _target_unit.data
	if data == null:
		return

	# 從 class_id 重新讀職業技能
	var cid: String = data.get("class_id") if data.get("class_id") != null else ""
	if cid == "":
		_set_status("⚠ 此單位沒有 class_id，無法還原", Color(1.0, 0.9, 0.4))
		return

	const ClassDataLoader = preload("res://scripts/units/ClassDataLoader.gd")
	var cdata = ClassDataLoader.find_class(cid)
	if cdata == null:
		_set_status("❌ 找不到職業：%s" % cid, Color(1, 0.4, 0.4))
		return

	data.skills = cdata.base_skills.duplicate()
	_set_status("↩ 已還原 %s 職業初始技能（%d 個）" % [cid, data.skills.size()], Color(0.6, 1.0, 0.6))
	if _on_skills_changed.is_valid():
		_on_skills_changed.call(_target_unit)

# ── 私有輔助 ──────────────────────────────────────────────────

func _update_status_label() -> void:
	if _target_unit == null or not is_instance_valid(_target_unit):
		_mode_label.text = "⚠ 尚無目標單位（請先在戰場選取玩家單位）"
		_mode_label.add_theme_color_override("font_color", Color(1.0, 0.7, 0.3))
	else:
		var unit_name := ""
		if _target_unit.data and _target_unit.data.has_method("get_display_name"):
			unit_name = _target_unit.data.get_display_name()
		var skill_count: int = _target_unit.data.skills.size() if _target_unit.data else 0
		_mode_label.text = "目標：%s（現有 %d 個技能）" % [unit_name, skill_count]
		_mode_label.add_theme_color_override("font_color", Color(0.7, 0.95, 1.0))

func _update_action_buttons() -> void:
	var has_target  := _target_unit != null and is_instance_valid(_target_unit)
	var has_skill   := _selected_skill_id != ""
	_btn_add.disabled     = not (has_target and has_skill)
	_btn_replace.disabled = not (has_target and has_skill)
	_btn_reset.disabled   = not has_target

func _set_status(msg: String, col: Color) -> void:
	_status_label.text = msg
	_status_label.add_theme_color_override("font_color", col)
