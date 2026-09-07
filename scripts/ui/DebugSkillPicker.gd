## DebugSkillPicker.gd — 開發期技能注入面板（僅 Debug 用）
## 快捷鍵：F2 開啟/關閉
## 使用：點擊職業頁籤 → 點擊技能按鈕 → 選擇目標角色 → 選擇注入模式（加入 / 取代）

extends CanvasLayer

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")

# ── 所有可注入的技能，按職業分組 ──────────────────────────────
const SKILL_POOL: Dictionary = {
	"⚔ 戰士": [
		"warrior_shoulder_charge",
		"warrior_heavy_suppression", "warrior_sweep", "warrior_formation_execution",
		"warrior_challenge_roar", "warrior_shield_stance",
		"warrior_guard_oath", "warrior_line_counter",
		"warrior_indomitable_counterattack",
		"warrior_cliff_crash", "warrior_cliff_execution", "warrior_anchor_roar",
	],
	"🔮 法師": [
		"mage_fireball", "mage_frost_fan", "mage_thunder_lance", "mage_teleport", "mage_flame_resonance", "mage_ice_crystal_shatter", "mage_lightning_grid_lock", "mage_molten_core_bombardment", "mage_ice_coffin", "mage_thunder_prison_pressure",
	],
	"🌿 薩滿": [
		"shaman_earthvein_shock", "shaman_gale_line", "shaman_earth_lift",
		"shaman_rock_stairs", "shaman_rock_ridge", "shaman_sinkhole_basin",
		"shaman_worldwind", "shaman_volcanic_eruption", "shaman_earthquake",
	],
	"🗡 盜賊": [
		"rogue_tar_flask", "rogue_ambush_stab", "rogue_shadow_feint", "rogue_veil_reserve",
		"rogue_mist_step", "rogue_hunter_mark", "rogue_silent_cut", "rogue_mist_barrage",
		"rogue_throat_execution", "rogue_night_return",
	],
	"✝ 牧師": [
		"cleric_holy_mend", "cleric_sanctify_rain", "cleric_ap_tithe", "cleric_guiding_lift",
		"cleric_consecrated_lane", "cleric_vow_of_intercept", "cleric_last_light", "cleric_order_reset", "cleric_tidal_benediction",
	],
}

# ── 節點引用 ──────────────────────────────────────────────────
var _panel: PanelContainer
var _title_label: Label
var _mode_label: Label
var _target_picker_label: Label
var _target_picker: OptionButton
var _tab_bar: HBoxContainer
var _skill_grid: GridContainer
var _status_label: Label
var _btn_replace: Button
var _btn_add: Button
var _btn_reset: Button
var _btn_close: Button
var _skill_tooltip_panel: PanelContainer
var _skill_tooltip_label: RichTextLabel
var _mutation_picker: OptionButton
var _passive_picker: OptionButton
var _btn_grant_mutation: Button
var _btn_grant_passive: Button
var _build_detail_label: Label

# ── 狀態 ──────────────────────────────────────────────────────
var _target_unit = null           # 目前注入目標單位
var _target_units: Array = []
var _on_skills_changed: Callable  # 回呼：注入後通知 BattleUI 刷新技能按鈕
var _target_unit_provider: Callable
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

func open(unit, on_skills_changed: Callable, target_unit_provider: Callable = Callable()) -> void:
	_on_skills_changed = on_skills_changed
	_target_unit_provider = target_unit_provider
	_selected_skill_id = ""
	_replace_mode    = false
	_refresh_target_units(unit)
	_update_status_label()
	_refresh_build_debug_options()
	show()
	_select_tab(_current_tab if _current_tab != "" else SKILL_POOL.keys()[0])

func toggle(unit, on_skills_changed: Callable, target_unit_provider: Callable = Callable()) -> void:
	if visible:
		hide()
	else:
		open(unit, on_skills_changed, target_unit_provider)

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

	var target_row := HBoxContainer.new()
	target_row.add_theme_constant_override("separation", 6)
	vbox.add_child(target_row)

	_target_picker_label = Label.new()
	_target_picker_label.text = "目標角色"
	_target_picker_label.custom_minimum_size = Vector2(62, 0)
	target_row.add_child(_target_picker_label)

	_target_picker = OptionButton.new()
	_target_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_target_picker.item_selected.connect(_on_target_selected)
	target_row.add_child(_target_picker)

	# 分隔線
	var sep := HSeparator.new()
	vbox.add_child(sep)

	# 職業頁籤列
	_tab_bar = HBoxContainer.new()
	_tab_bar.add_theme_constant_override("separation", 4)
	vbox.add_child(_tab_bar)

	# 技能清單（可滾動）
	var scroll := ScrollContainer.new()
	# 不讓清單吃掉所有垂直空間，確保下方的分支／被動測試固定可見。
	scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	# 構築測試區必須在常見 720p 視窗中保留可見空間；技能列表改由自身捲動。
	scroll.custom_minimum_size = Vector2(0, 150)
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

	# Roguelite 構築測試：直接注入核心分支與職業被動，省去反覆爬塔抽牌。
	var build_sep := HSeparator.new()
	vbox.add_child(build_sep)
	var build_label := Label.new()
	build_label.text = "[DEBUG] Roguelite 構築測試（略過幕次限制）"
	build_label.add_theme_font_size_override("font_size", 12)
	build_label.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0))
	vbox.add_child(build_label)

	var mutation_row := HBoxContainer.new()
	mutation_row.add_theme_constant_override("separation", 6)
	vbox.add_child(mutation_row)
	_mutation_picker = OptionButton.new()
	_mutation_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mutation_picker.tooltip_text = "核心技能分支：選取後立即套用到目前戰鬥。"
	_mutation_picker.item_selected.connect(_on_build_option_selected.bind(_mutation_picker, "分支"))
	mutation_row.add_child(_mutation_picker)
	_btn_grant_mutation = Button.new()
	_btn_grant_mutation.text = "授予分支"
	_btn_grant_mutation.pressed.connect(_on_grant_mutation_pressed)
	mutation_row.add_child(_btn_grant_mutation)

	var passive_row := HBoxContainer.new()
	passive_row.add_theme_constant_override("separation", 6)
	vbox.add_child(passive_row)
	_passive_picker = OptionButton.new()
	_passive_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_passive_picker.tooltip_text = "職業被動：選取後立即由戰鬥被動系統讀取。"
	_passive_picker.item_selected.connect(_on_build_option_selected.bind(_passive_picker, "被動"))
	passive_row.add_child(_passive_picker)
	_btn_grant_passive = Button.new()
	_btn_grant_passive.text = "授予被動"
	_btn_grant_passive.pressed.connect(_on_grant_passive_pressed)
	passive_row.add_child(_btn_grant_passive)

	_build_detail_label = Label.new()
	_build_detail_label.text = "選取分支或被動以查看效果說明。"
	_build_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_detail_label.custom_minimum_size = Vector2(0, 42)
	_build_detail_label.add_theme_font_size_override("font_size", 11)
	_build_detail_label.add_theme_color_override("font_color", Color(0.86, 0.9, 0.98))
	vbox.add_child(_build_detail_label)

	# 狀態列
	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", Color(0.6, 0.95, 0.6))
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status_label)

	# 即時技能提示（不使用內建 tooltip，避免延遲）
	_skill_tooltip_panel = PanelContainer.new()
	_skill_tooltip_panel.name = "DebugSkillTooltipPanel"
	_skill_tooltip_panel.visible = false
	_skill_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_skill_tooltip_panel)

	_skill_tooltip_label = RichTextLabel.new()
	_skill_tooltip_label.name = "DebugSkillTooltipLabel"
	_skill_tooltip_label.bbcode_enabled = true
	_skill_tooltip_label.fit_content = true
	_skill_tooltip_label.scroll_active = false
	_skill_tooltip_label.custom_minimum_size = Vector2(220, 0)
	_skill_tooltip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_tooltip_panel.add_child(_skill_tooltip_label)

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
	_hide_skill_tooltip()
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
		btn.tooltip_text = ""
		btn.mouse_entered.connect(func():
			_show_skill_tooltip(btn, sd, skill_id)
		)
		btn.mouse_exited.connect(_hide_skill_tooltip)
		btn.focus_exited.connect(_hide_skill_tooltip)
		btn.pressed.connect(_on_skill_selected.bind(skill_id, btn))
		_skill_grid.add_child(btn)

func _build_skill_tooltip(skill: SkillData, skill_id: String) -> String:
	if skill == null:
		return skill_id
	return "%s\n%s\nAP:%d" % [skill.get_display_name(), skill.get_display_description(), skill.ap_cost]

func _show_skill_tooltip(anchor: Control, skill: SkillData, skill_id: String) -> void:
	if _skill_tooltip_panel == null or _skill_tooltip_label == null:
		return
	if anchor == null or not is_instance_valid(anchor):
		return

	_skill_tooltip_label.text = _build_skill_tooltip(skill, skill_id)
	var tooltip_size = _skill_tooltip_panel.get_combined_minimum_size()
	var viewport_size = get_viewport().get_visible_rect().size

	var pos = anchor.global_position + Vector2(0, -tooltip_size.y - 8)
	if pos.y < 8:
		pos = anchor.global_position + Vector2(0, anchor.size.y + 8)
	if pos.x + tooltip_size.x > viewport_size.x - 8:
		pos.x = viewport_size.x - tooltip_size.x - 8
	if pos.x < 8:
		pos.x = 8

	_skill_tooltip_panel.global_position = pos
	_skill_tooltip_panel.visible = true

func _hide_skill_tooltip() -> void:
	if _skill_tooltip_panel != null:
		_skill_tooltip_panel.visible = false

func _on_skill_selected(skill_id: String, source_btn: Button) -> void:
	_selected_skill_id = skill_id
	# 取消其他按鈕的 toggle 狀態
	for child in _skill_grid.get_children():
		if child is Button and child != source_btn:
			child.button_pressed = false
	source_btn.button_pressed = true
	_update_action_buttons()
	_update_status_label()

func _on_target_selected(index: int) -> void:
	if index < 0 or index >= _target_units.size():
		_target_unit = null
	else:
		_target_unit = _target_units[index]
	_update_action_buttons()
	_update_status_label()
	_refresh_build_debug_options()

func _on_inject_pressed(replace_all: bool) -> void:
	if _selected_skill_id == "" or _target_unit == null:
		return
	if not is_instance_valid(_target_unit):
		_refresh_target_units(null)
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
		_refresh_target_units(null)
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
	_refresh_build_debug_options()

func _on_grant_mutation_pressed() -> void:
	var run := _get_roguelite_run()
	var unit_id := _get_target_unit_id()
	if run == null or unit_id == "" or _mutation_picker == null or _mutation_picker.selected < 0:
		return
	var row: Variant = _mutation_picker.get_item_metadata(_mutation_picker.selected)
	if typeof(row) != TYPE_DICTIONARY:
		return
	var mutation: Dictionary = row
	if bool(mutation.get("owned", false)):
		_set_status("⚠ 該分支已持有", Color(1.0, 0.9, 0.4))
		return
	var result: Dictionary = run.debug_grant_skill_mutation(unit_id, String(mutation.get("skill_id", "")), String(mutation.get("id", "")))
	if not bool(result.get("ok", false)):
		_set_status("❌ %s" % String(result.get("message", "無法授予分支")), Color(1.0, 0.4, 0.4))
		return
	_apply_debug_mutated_skill(run, unit_id, String(mutation.get("skill_id", "")))
	_set_status("✅ 分支已套用 → %s" % String(mutation.get("title", "")), Color(0.6, 1.0, 0.6))
	_refresh_build_debug_options()
	if _on_skills_changed.is_valid():
		_on_skills_changed.call(_target_unit)

func _on_grant_passive_pressed() -> void:
	var run := _get_roguelite_run()
	var unit_id := _get_target_unit_id()
	if run == null or unit_id == "" or _passive_picker == null or _passive_picker.selected < 0:
		return
	var row: Variant = _passive_picker.get_item_metadata(_passive_picker.selected)
	if typeof(row) != TYPE_DICTIONARY:
		return
	var passive: Dictionary = row
	if bool(passive.get("owned", false)):
		_set_status("⚠ 該職業被動已持有", Color(1.0, 0.9, 0.4))
		return
	var result: Dictionary = run.debug_grant_class_passive(unit_id, String(passive.get("id", "")))
	if bool(result.get("ok", false)):
		_set_status("✅ 職業被動已授予 → %s" % String(passive.get("title", "")), Color(0.6, 1.0, 0.6))
		_refresh_build_debug_options()
	else:
		_set_status("❌ %s" % String(result.get("message", "無法授予被動")), Color(1.0, 0.4, 0.4))

func _on_build_option_selected(index: int, picker: OptionButton, category: String) -> void:
	if picker == null or index < 0:
		return
	var row: Variant = picker.get_item_metadata(index)
	if typeof(row) == TYPE_DICTIONARY:
		var detail := "%s｜%s\n%s" % [category, String((row as Dictionary).get("title", "")), String((row as Dictionary).get("description", ""))]
		if _build_detail_label != null:
			_build_detail_label.text = detail
		_set_status("已選取%s：%s" % [category, String((row as Dictionary).get("title", ""))], Color(0.76, 0.84, 0.96))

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
	if _btn_grant_mutation != null:
		_btn_grant_mutation.disabled = not has_target or _mutation_picker == null or _mutation_picker.disabled or _mutation_picker.item_count == 0
	if _btn_grant_passive != null:
		_btn_grant_passive.disabled = not has_target or _passive_picker == null or _passive_picker.disabled or _passive_picker.item_count == 0

func _refresh_target_units(preferred_unit) -> void:
	_target_units.clear()
	if _target_picker != null:
		_target_picker.clear()

	if _target_unit_provider.is_valid():
		var provided = _target_unit_provider.call()
		if provided is Array:
			for unit in provided:
				if unit == null or not is_instance_valid(unit):
					continue
				if unit.data == null:
					continue
				if int(unit.data.team) != 0:
					continue
				_target_units.append(unit)

	if _target_units.is_empty() and preferred_unit != null and is_instance_valid(preferred_unit):
		_target_units.append(preferred_unit)

	var selected_index := -1
	for i in range(_target_units.size()):
		var unit = _target_units[i]
		var unit_name := str(i + 1)
		if unit.data != null and unit.data.has_method("get_display_name"):
			unit_name = unit.data.get_display_name()
		if _target_picker != null:
			_target_picker.add_item(unit_name)
		if preferred_unit != null and is_instance_valid(preferred_unit) and unit == preferred_unit:
			selected_index = i

	if selected_index == -1 and not _target_units.is_empty():
		selected_index = 0

	if _target_picker != null:
		if selected_index >= 0:
			_target_picker.select(selected_index)
		_target_picker.disabled = _target_units.is_empty()

	_target_unit = _target_units[selected_index] if selected_index >= 0 else null
	_refresh_build_debug_options()

func _get_roguelite_run() -> Node:
	var run := get_node_or_null("/root/RogueliteRun")
	if run != null and run.has_method("debug_get_core_mutation_rows"):
		return run
	return null

func _get_target_unit_id() -> String:
	if _target_unit == null or not is_instance_valid(_target_unit) or _target_unit.data == null:
		return ""
	var unit_id := String(_target_unit.get_meta("unit_id", "")).strip_edges().to_lower()
	if unit_id == "":
		unit_id = String(_target_unit.data.get("unit_id")).strip_edges().to_lower()
	return unit_id

func _refresh_build_debug_options() -> void:
	if _mutation_picker == null or _passive_picker == null:
		return
	_mutation_picker.clear()
	_passive_picker.clear()
	var run := _get_roguelite_run()
	var unit_id := _get_target_unit_id()
	if run == null or unit_id == "":
		_mutation_picker.add_item("需選取 Roguelite 隊伍角色")
		_passive_picker.add_item("需選取 Roguelite 隊伍角色")
		_mutation_picker.disabled = true
		_passive_picker.disabled = true
		if _build_detail_label != null:
			_build_detail_label.text = "此測試入口只支援 Roguelite 隊伍角色。請在戰場選取隊員後重新開啟 F2。"
		_update_action_buttons()
		return
	if run.has_method("debug_sync_build_test_unit"):
		var core_skill_ids: Array[String] = []
		if _target_unit != null and is_instance_valid(_target_unit) and _target_unit.data != null:
			for skill in _target_unit.data.skills:
				if not (skill is SkillData):
					continue
				var skill_id := _skill_id_from_data(skill)
				if skill_id != "":
					core_skill_ids.append(skill_id)
		run.debug_sync_build_test_unit(unit_id, core_skill_ids)
	var mutations: Variant = run.debug_get_core_mutation_rows(unit_id)
	if mutations is Array:
		for raw_row in mutations:
			if typeof(raw_row) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = raw_row
			var prefix := "✓ " if bool(row.get("owned", false)) else ""
			_mutation_picker.add_item("%s%s · %s" % [prefix, String(row.get("skill_name", "")), String(row.get("title", ""))])
			_mutation_picker.set_item_metadata(_mutation_picker.item_count - 1, row)
	if _mutation_picker.item_count == 0:
		_mutation_picker.add_item("此角色沒有可測試的核心分支")
		_mutation_picker.disabled = true
	else:
		_mutation_picker.disabled = false
	var passives: Variant = run.debug_get_class_passive_catalog_rows(unit_id)
	if passives is Array:
		for raw_row in passives:
			if typeof(raw_row) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = raw_row
			var prefix := "✓ " if bool(row.get("owned", false)) else ""
			_passive_picker.add_item("%s%s" % [prefix, String(row.get("title", ""))])
			_passive_picker.set_item_metadata(_passive_picker.item_count - 1, row)
	if _passive_picker.item_count == 0:
		_passive_picker.add_item("此角色沒有可測試的職業被動")
		_passive_picker.disabled = true
	else:
		_passive_picker.disabled = false
	if _build_detail_label != null:
		var selected_row: Variant = _mutation_picker.get_item_metadata(_mutation_picker.selected)
		if typeof(selected_row) == TYPE_DICTIONARY:
			var mutation: Dictionary = selected_row
			_build_detail_label.text = "分支｜%s\n%s" % [String(mutation.get("title", "")), String(mutation.get("description", ""))]
		else:
			_build_detail_label.text = "此角色目前沒有可測試的核心分支；可改用下方職業被動。"
	_update_action_buttons()

func _apply_debug_mutated_skill(run: Node, unit_id: String, skill_id: String) -> void:
	if _target_unit == null or not is_instance_valid(_target_unit) or _target_unit.data == null:
		return
	# Prioritize mutating the exact resource currently used by BattleUI and any
	# in-progress targeting state.  This keeps preview and execution in sync.
	for existing in _target_unit.data.skills:
		if existing is SkillData and _skill_id_from_data(existing) == skill_id.strip_edges().to_lower():
			if run.has_method("debug_apply_mutations_to_runtime_skill"):
				run.debug_apply_mutations_to_runtime_skill(unit_id, skill_id, existing)
			return
	var replacement = run.debug_build_skill_for_unit(unit_id, skill_id)
	if replacement == null:
		return
	var name_key := "skill.%s.name" % skill_id.strip_edges().to_lower()
	for i in range(_target_unit.data.skills.size()):
		var existing = _target_unit.data.skills[i]
		if existing is SkillData and String(existing.skill_name_key).strip_edges().to_lower() == name_key:
			_target_unit.data.skills[i] = replacement
			return

func _skill_id_from_data(skill: SkillData) -> String:
	if skill == null:
		return ""
	var name_key := String(skill.skill_name_key).strip_edges().to_lower()
	if name_key.begins_with("skill.") and name_key.ends_with(".name"):
		return name_key.trim_prefix("skill.").trim_suffix(".name")
	var description_key := String(skill.description_key).strip_edges().to_lower()
	if description_key.begins_with("skill.") and description_key.ends_with(".desc"):
		return description_key.trim_prefix("skill.").trim_suffix(".desc")
	return ""

func _set_status(msg: String, col: Color) -> void:
	_status_label.text = msg
	_status_label.add_theme_color_override("font_color", col)

func _exit_tree() -> void:
	_hide_skill_tooltip()
