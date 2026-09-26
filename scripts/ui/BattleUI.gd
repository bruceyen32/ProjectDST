## BattleUI.gd — 戰鬥 HUD 介面控制器
## 顯示回合順序列表、當前單位 AP、行動按鈕、Boss HP 條

extends CanvasLayer

const BattleUILayoutConfig = preload("res://scripts/ui/BattleUILayoutConfig.gd")
const DEFAULT_UI_LAYOUT: BattleUILayoutConfig = preload("res://resources/ui/battle_ui_layout_config.tres")
const CHARACTER_PORTRAIT_PANEL_SCENE = preload("res://scenes/ui/CharacterPortraitPanel.tscn")
const RoguelitePassiveOverlayScene = preload("res://scenes/ui/RoguelitePassiveOverlay.tscn")
const UnitDataCsvLoader = preload("res://scripts/units/UnitDataCsvLoader.gd")
const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
const UNIT_DATA_CSV := "res://resources/units/unit_data.csv"

@onready var EventBus: Node = get_node("/root/EventBus")
@onready var main_hud: Control = $MainHUD

# ── 子節點引用 ────────────────────────────────────────────────
@onready var action_panel: PanelContainer = %ActionPanel
@onready var btn_move: Button = %BtnMove
@onready var btn_attack: Button = %BtnAttack
@onready var btn_end_turn: Button = %BtnEndTurn
@onready var btn_delay_action: Button = %BtnDelayAction
@onready var ap_dots_row: HBoxContainer = %APDotsRow
@onready var skill_container: HBoxContainer = %SkillContainer

@onready var turn_order_panel: PanelContainer = %TurnOrderPanel
@onready var unit_info_label: RichTextLabel = %UnitInfoLabel
@onready var hover_info_label: RichTextLabel = %HoverInfoLabel
@onready var round_label: Label = %RoundLabel
@onready var log_label: RichTextLabel = %BattleLog

@onready var result_overlay: PanelContainer = %ResultOverlay
@onready var result_label: Label = %ResultLabel
@onready var btn_restart: Button = %BtnRestart

@export var layout_config: BattleUILayoutConfig = DEFAULT_UI_LAYOUT

# ── 連結 BattleManager ────────────────────────────────────────
var battle_manager: Node = null

# ── 回合順序顯示容器 ────────────────────────────────────────
var turn_order_container: VBoxContainer = null
var player_portrait_panel: PanelContainer = null
var player_portrait_container: VBoxContainer = null
var _focus_unit = null
var _hover_preview_unit = null
var _pinned_preview_unit = null
var _ap_dot_labels: Array[Label] = []
var _last_battle_winner: String = ""
const DRAFT_SCENE_PATH := "res://scenes/roguelite/RogueliteDraftScene.tscn"
var _victory_click_surface: Control
var _victory_click_ready := false
var _draft_overlay: Control
var _victory_return_scene_path: String = ""
var _victory_return_button_text: String = "返回選單"
var _defeat_return_scene_path: String = ""
var _defeat_return_button_text: String = "返回選單"
var _btn_passives: Button = null
var _btn_debug_force_victory: Button = null
var _btn_debug_force_defeat: Button = null
var _btn_debug_skill_picker: Button = null
var _debug_skill_picker = null
const DebugSkillPickerScript = preload("res://scripts/ui/DebugSkillPicker.gd")
var _btn_debug_enemy_reset: Button = null
var _debug_enemy_reset_panel = null
var _dialogue_debug_dialog: AcceptDialog = null
const DebugEnemyResetPanelScript = preload("res://scripts/ui/DebugEnemyResetPanel.gd")
var debug_enemy_reset_provider: Callable
var debug_enemy_position_provider: Callable
var _active_passive_overlay: RoguelitePassiveOverlay = null
var _skill_tooltip_panel: PanelContainer = null
var _skill_tooltip_label: RichTextLabel = null
const PLAYER_TURN_COLOR := Color(0.45, 0.9, 1.0)
const ENEMY_TURN_COLOR := Color(1.0, 0.7, 0.35)
const BASE_AP_DOT_SLOTS := 6
const AP_DOT_SLOTS := 8
const AP_DOT_ACTIVE_COLOR := Color(1.0, 0.86, 0.35, 1.0)
const AP_DOT_OVERFLOW_COLOR := Color(0.72, 0.42, 1.0, 1.0)
const AP_DOT_INACTIVE_COLOR := Color(0.23, 0.25, 0.29, 1.0)

# ── 標籤配置模式 ────────────────────────────────────────────
## 開啟動態布局計算（自動調整panel位置以避免重疊）
## 關閉則保留手動調整的位置
@export var use_dynamic_layout: bool = false

# ─────────────────────────────────────────────────────────────
func _ready() -> void:
	_ensure_hover_preview_nodes()
	_ensure_player_portrait_nodes()
	_ensure_skill_tooltip_nodes()
	if use_dynamic_layout:
		call_deferred("_configure_non_overlapping_layout")
		get_viewport().size_changed.connect(_configure_non_overlapping_layout)

	# Let clicks on empty HUD space pass through to the battlefield.
	main_hud.mouse_filter = Control.MOUSE_FILTER_PASS
	turn_order_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_parent_mouse_ignore(unit_info_label)
	_set_parent_mouse_ignore(hover_info_label)
	_set_parent_mouse_ignore(round_label)
	_set_parent_mouse_ignore(log_label)
	result_overlay.mouse_filter = Control.MOUSE_FILTER_STOP

	# 初始化回合順序容器
	turn_order_container = VBoxContainer.new()
	turn_order_container.add_theme_constant_override("separation", 4)
	if turn_order_panel.get_child_count() > 0:
		var old_child = turn_order_panel.get_child(0)
		turn_order_panel.remove_child(old_child)
		old_child.queue_free()
	turn_order_panel.add_child(turn_order_container)

	# 按鈕訊號
	btn_move.visible = false
	btn_attack.visible = false
	btn_move.pressed.connect(_on_btn_move)
	btn_attack.pressed.connect(_on_btn_attack)
	btn_end_turn.pressed.connect(_on_btn_end_turn)
	btn_delay_action.pressed.connect(_on_btn_delay_action)
	_setup_ap_dots()
	btn_restart.pressed.connect(_on_btn_restart)
	_ensure_passives_button()
	_ensure_debug_force_result_buttons()
	_ensure_debug_skill_picker()
	_ensure_debug_enemy_reset_panel()

	# EventBus 訊號
	EventBus.turn_started.connect(_on_turn_started)
	EventBus.unit_hp_changed.connect(_on_unit_hp_changed)
	EventBus.unit_ap_changed.connect(_on_unit_ap_changed)
	EventBus.unit_attacked.connect(_on_unit_attacked)
	EventBus.unit_died.connect(_on_unit_died)
	EventBus.cell_hovered.connect(_on_cell_hovered)
	EventBus.cell_clicked.connect(_on_cell_clicked)
	EventBus.round_started.connect(_on_round_started)
	EventBus.battle_ended.connect(_on_battle_ended)
	EventBus.battle_started.connect(_on_battle_started)

	result_overlay.visible = false
	action_panel.visible = false
	if hover_info_label:
		hover_info_label.text = "[b]角色預覽[/b]\n滑鼠移到角色格可查看資訊"
	_hide_skill_tooltip()
	_refresh_player_portrait_list()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F2:
			if _debug_skill_picker != null:
				_debug_skill_picker.toggle(_focus_unit, _on_debug_skill_picker_skills_changed, _get_debug_skill_picker_target_units)
				get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F3:
			if _debug_enemy_reset_panel != null:
				_debug_enemy_reset_panel.toggle(debug_enemy_reset_provider, debug_enemy_position_provider)
				get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F4:
			_show_dialogue_debug()
			get_viewport().set_input_as_handled()

func _configure_non_overlapping_layout() -> void:
	var cfg = layout_config if layout_config != null else DEFAULT_UI_LAYOUT
	var viewport_size = get_viewport().get_visible_rect().size
	var safe_bottom = viewport_size.y - cfg.panel_bottom_safe_margin

	# Turn order panel: place on right side below both round panel and battle log.
	var log_panel = log_label.get_parent() as Control
	var round_panel = round_label.get_parent() as Control
	var log_bottom = log_panel.offset_bottom if log_panel != null else cfg.turn_order_min_top
	var round_bottom = round_panel.offset_bottom if round_panel != null else cfg.turn_order_min_top
	var turn_top = maxf(cfg.turn_order_min_top, maxf(log_bottom, round_bottom) + cfg.turn_order_gap_below_battle_log)
	if turn_top + cfg.turn_order_height > safe_bottom:
		turn_top = maxf(cfg.turn_order_min_top, safe_bottom - cfg.turn_order_height)

	turn_order_panel.anchor_left = 1.0
	turn_order_panel.anchor_top = 0.0
	turn_order_panel.anchor_right = 1.0
	turn_order_panel.anchor_bottom = 0.0
	turn_order_panel.offset_left = -(cfg.right_margin + cfg.right_panel_width)
	turn_order_panel.offset_top = turn_top
	turn_order_panel.offset_right = -cfg.right_margin
	turn_order_panel.offset_bottom = turn_top + cfg.turn_order_height
	turn_order_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN

	# Portrait panel: fixed-height panel on left, clamped above bottom action area.
	var portrait_bottom = minf(cfg.portrait_top + cfg.portrait_height, viewport_size.y - 140.0)
	player_portrait_panel.anchor_left = 0.0
	player_portrait_panel.anchor_top = 0.0
	player_portrait_panel.anchor_right = 0.0
	player_portrait_panel.anchor_bottom = 0.0
	player_portrait_panel.offset_left = cfg.portrait_left
	player_portrait_panel.offset_top = cfg.portrait_top
	player_portrait_panel.offset_right = cfg.portrait_left + cfg.portrait_width
	player_portrait_panel.offset_bottom = portrait_bottom

func _ensure_hover_preview_nodes() -> void:
	if hover_info_label != null:
		return

	var hover_panel := PanelContainer.new()
	hover_panel.name = "HoverInfoPanel"
	hover_panel.layout_mode = 1
	hover_panel.anchor_left = 0.75
	hover_panel.anchor_top = 1.0
	hover_panel.anchor_right = 1.0
	hover_panel.anchor_bottom = 1.0
	hover_panel.offset_left = -8.0
	hover_panel.offset_top = -130.0
	hover_panel.offset_right = -8.0
	hover_panel.offset_bottom = 0.0
	hover_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	main_hud.add_child(hover_panel)

	var label := RichTextLabel.new()
	label.name = "HoverInfoLabel"
	label.layout_mode = 2
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	label.bbcode_enabled = true
	label.text = "[b]角色預覽[/b]\n滑鼠移到角色格可查看資訊"
	hover_panel.add_child(label)

	hover_info_label = label

func _ensure_player_portrait_nodes() -> void:
	if player_portrait_container != null:
		return

	# Instance the CharacterPortraitPanel prefab
	player_portrait_panel = CHARACTER_PORTRAIT_PANEL_SCENE.instantiate() as PanelContainer
	main_hud.add_child(player_portrait_panel)

	# Get the VBox container from the prefab
	player_portrait_container = player_portrait_panel.get_child(0) as VBoxContainer
	player_portrait_container.add_theme_constant_override("separation", 6)

func _ensure_skill_tooltip_nodes() -> void:
	if _skill_tooltip_panel != null:
		return

	_skill_tooltip_panel = PanelContainer.new()
	_skill_tooltip_panel.name = "SkillTooltipPanel"
	_skill_tooltip_panel.visible = false
	_skill_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_hud.add_child(_skill_tooltip_panel)

	_skill_tooltip_label = RichTextLabel.new()
	_skill_tooltip_label.name = "SkillTooltipLabel"
	_skill_tooltip_label.bbcode_enabled = true
	_skill_tooltip_label.fit_content = true
	_skill_tooltip_label.scroll_active = false
	_skill_tooltip_label.custom_minimum_size = Vector2(220, 0)
	_skill_tooltip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_tooltip_panel.add_child(_skill_tooltip_label)

func _set_parent_mouse_ignore(node: Node) -> void:
	if node == null:
		return
	var parent = node.get_parent()
	if parent is Control:
		(parent as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE

# ═══════════════════════════════════════════════════════════════
#  按鈕事件
# ═══════════════════════════════════════════════════════════════

func _on_btn_move() -> void:
	if battle_manager:
		battle_manager.request_move()

func _on_btn_attack() -> void:
	if battle_manager:
		battle_manager.request_attack()

func _on_btn_end_turn() -> void:
	if battle_manager:
		battle_manager.request_end_turn()

func _on_btn_delay_action() -> void:
	if battle_manager:
		battle_manager.request_delay_action()

func _on_btn_restart() -> void:
	if _last_battle_winner == "player" and _victory_return_scene_path == DRAFT_SCENE_PATH:
		_open_victory_draft()
		return
	var return_scene_path := ""
	if _last_battle_winner == "player":
		return_scene_path = _victory_return_scene_path
	elif _last_battle_winner == "enemy":
		return_scene_path = _defeat_return_scene_path
	if not return_scene_path.is_empty():
		var error := get_tree().change_scene_to_file(return_scene_path)
		if error != OK:
			push_error("Failed to return to %s (error %d)" % [return_scene_path, error])
		return
	get_tree().reload_current_scene()

func _ensure_passives_button() -> void:
	if _btn_passives != null:
		return
	_btn_passives = Button.new()
	_btn_passives.text = GameText.text("roguelite.battle.passives_button", "被動")
	_btn_passives.custom_minimum_size = Vector2(88, 36)
	_btn_passives.anchor_left = 1.0
	_btn_passives.anchor_top = 0.0
	_btn_passives.anchor_right = 1.0
	_btn_passives.anchor_bottom = 0.0
	_btn_passives.offset_left = -350
	_btn_passives.offset_top = 10
	_btn_passives.offset_right = -254
	_btn_passives.offset_bottom = 46
	_btn_passives.pressed.connect(_on_btn_passives)
	main_hud.add_child(_btn_passives)
	_refresh_passives_button_state()

func _on_btn_passives() -> void:
	if _active_passive_overlay != null and is_instance_valid(_active_passive_overlay):
		return
	var rows := _fetch_selected_passive_rows()
	_active_passive_overlay = RoguelitePassiveOverlayScene.instantiate()
	_active_passive_overlay.closed.connect(func() -> void:
		_active_passive_overlay = null
	)
	get_tree().root.add_child(_active_passive_overlay)
	_active_passive_overlay.open_with_rows(rows)

func _fetch_selected_passive_rows() -> Array:
	var run = get_node_or_null("/root/RogueliteRun")
	if run == null or not run.has_method("get_selected_passive_rows"):
		return []
	var rows: Variant = run.get_selected_passive_rows()
	if typeof(rows) != TYPE_ARRAY:
		return []
	return rows

func _refresh_passives_button_state() -> void:
	if _btn_passives == null:
		return
	var rows := _fetch_selected_passive_rows()
	_btn_passives.visible = not rows.is_empty()

func _collect_party_unit_data_for_overlay() -> Dictionary:
	var by_id: Dictionary = {}
	if battle_manager != null and battle_manager.has_method("get"):
		var units_layer_node = battle_manager.get("units_layer")
		if units_layer_node is Node2D:
			for unit in (units_layer_node as Node2D).get_children():
				if unit == null or not is_instance_valid(unit) or unit.data == null:
					continue
				var unit_id := String(unit.get_meta("unit_id", "")).strip_edges().to_lower()
				if unit_id.is_empty():
					continue
				by_id[unit_id] = unit.data

	var full_data: Dictionary = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	for id in full_data.keys():
		var uid := String(id)
		if not by_id.has(uid):
			by_id[uid] = full_data[uid]

	return by_id

func _ensure_debug_skill_picker() -> void:
	if _debug_skill_picker != null:
		return
	_debug_skill_picker = DebugSkillPickerScript.new()
	add_child(_debug_skill_picker)

	# 右上角快捷按鈕
	_btn_debug_skill_picker = Button.new()
	_btn_debug_skill_picker.text = "[F2] 技能注入"
	_btn_debug_skill_picker.custom_minimum_size = Vector2(120, 34)
	_btn_debug_skill_picker.anchor_left = 1.0
	_btn_debug_skill_picker.anchor_top = 0.0
	_btn_debug_skill_picker.anchor_right = 1.0
	_btn_debug_skill_picker.anchor_bottom = 0.0
	_btn_debug_skill_picker.offset_left = -110
	_btn_debug_skill_picker.offset_top = 86
	_btn_debug_skill_picker.offset_right = 10
	_btn_debug_skill_picker.offset_bottom = 120
	_btn_debug_skill_picker.pressed.connect(func():
		_debug_skill_picker.toggle(_focus_unit, _on_debug_skill_picker_skills_changed, _get_debug_skill_picker_target_units)
	)
	main_hud.add_child(_btn_debug_skill_picker)

func _ensure_debug_enemy_reset_panel() -> void:
	if _debug_enemy_reset_panel != null:
		return
	_debug_enemy_reset_panel = DebugEnemyResetPanelScript.new()
	add_child(_debug_enemy_reset_panel)

	# 右上角快捷按鈕（F2 下方）
	_btn_debug_enemy_reset = Button.new()
	_btn_debug_enemy_reset.text = "[F3] 敵人重置"
	_btn_debug_enemy_reset.custom_minimum_size = Vector2(120, 34)
	_btn_debug_enemy_reset.anchor_left = 1.0
	_btn_debug_enemy_reset.anchor_top = 0.0
	_btn_debug_enemy_reset.anchor_right = 1.0
	_btn_debug_enemy_reset.anchor_bottom = 0.0
	_btn_debug_enemy_reset.offset_left = -110
	_btn_debug_enemy_reset.offset_top = 124
	_btn_debug_enemy_reset.offset_right = 10
	_btn_debug_enemy_reset.offset_bottom = 158
	_btn_debug_enemy_reset.pressed.connect(func():
		_debug_enemy_reset_panel.toggle(debug_enemy_reset_provider, debug_enemy_position_provider)
	)
	main_hud.add_child(_btn_debug_enemy_reset)

func _on_debug_skill_picker_skills_changed(_changed_unit) -> void:
	# Debug 注入技能後，HUD 一律維持顯示當前行動角色，避免被非焦點角色覆蓋。
	if _focus_unit == null or not is_instance_valid(_focus_unit):
		refresh_skill_buttons(null)
		return
	refresh_skill_buttons(_focus_unit)

func _get_debug_skill_picker_target_units() -> Array:
	var result: Array = []
	if battle_manager == null:
		if _focus_unit != null and is_instance_valid(_focus_unit):
			result.append(_focus_unit)
		return result

	for unit in battle_manager.all_units:
		if unit == null or not is_instance_valid(unit):
			continue
		if unit.data == null:
			continue
		if int(unit.data.team) != 0:
			continue
		result.append(unit)
	return result

func _ensure_debug_force_result_buttons() -> void:
	if _btn_debug_force_victory != null and _btn_debug_force_defeat != null:
		return

	_btn_debug_force_victory = Button.new()
	_btn_debug_force_victory.text = GameText.text("roguelite.debug.force_victory", "[Debug] Force Victory")
	_btn_debug_force_victory.custom_minimum_size = Vector2(120, 34)
	_btn_debug_force_victory.anchor_left = 1.0
	_btn_debug_force_victory.anchor_top = 0.0
	_btn_debug_force_victory.anchor_right = 1.0
	_btn_debug_force_victory.anchor_bottom = 0.0
	_btn_debug_force_victory.offset_left = -240
	_btn_debug_force_victory.offset_top = 10
	_btn_debug_force_victory.offset_right = -114
	_btn_debug_force_victory.offset_bottom = 44
	_btn_debug_force_victory.visible = false
	_btn_debug_force_victory.pressed.connect(_on_btn_debug_force_victory)
	main_hud.add_child(_btn_debug_force_victory)

	_btn_debug_force_defeat = Button.new()
	_btn_debug_force_defeat.text = GameText.text("roguelite.debug.force_defeat", "[Debug] Force Defeat")
	_btn_debug_force_defeat.custom_minimum_size = Vector2(120, 34)
	_btn_debug_force_defeat.anchor_left = 1.0
	_btn_debug_force_defeat.anchor_top = 0.0
	_btn_debug_force_defeat.anchor_right = 1.0
	_btn_debug_force_defeat.anchor_bottom = 0.0
	_btn_debug_force_defeat.offset_left = -240
	_btn_debug_force_defeat.offset_top = 48
	_btn_debug_force_defeat.offset_right = -114
	_btn_debug_force_defeat.offset_bottom = 82
	_btn_debug_force_defeat.visible = false
	_btn_debug_force_defeat.pressed.connect(_on_btn_debug_force_defeat)
	main_hud.add_child(_btn_debug_force_defeat)

func _on_btn_debug_force_victory() -> void:
	if result_overlay.visible:
		return
	if battle_manager != null and battle_manager.has_method("force_end_battle"):
		battle_manager.force_end_battle("player")
		return
	push_warning("Debug victory requires BattleManager.")

func _on_btn_debug_force_defeat() -> void:
	if result_overlay.visible:
		return
	if battle_manager != null and battle_manager.has_method("force_end_battle"):
		battle_manager.force_end_battle("enemy")
		return
	push_warning("Debug defeat requires BattleManager.")

func _show_dialogue_debug() -> void:
	if battle_manager == null or not battle_manager.has_meta("battle_dialogue_director"):
		return
	var director = battle_manager.get_meta("battle_dialogue_director")
	if director == null or not is_instance_valid(director) or not director.has_method("debug_candidates"):
		return
	if _dialogue_debug_dialog == null:
		_dialogue_debug_dialog = AcceptDialog.new()
		_dialogue_debug_dialog.title = GameText.text("battle_dialogue.debug.title", "Dialogue Debug")
		_dialogue_debug_dialog.size = Vector2i(620, 420)
		add_child(_dialogue_debug_dialog)
	var output := "%s:\n%s\n\n" % [GameText.text("battle_dialogue.debug.context", "Context"), JSON.stringify(director.context)]
	for query in [["pre_battle", "battle_loaded"], ["reactive", "round_started"], ["reactive", "skill_used"], ["post_battle", "battle_outcome"]]:
		output += "%s/%s\n%s\n\n" % [query[0], query[1], JSON.stringify(director.debug_candidates(query[0], query[1]))]
	var label := _dialogue_debug_dialog.get_node_or_null("Output") as Label
	if label == null:
		label = Label.new(); label.name = "Output"; label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12); _dialogue_debug_dialog.add_child(label)
	label.text = output
	_dialogue_debug_dialog.popup_centered()

# ═══════════════════════════════════════════════════════════════
#  技能按鈕動態生成
# ═══════════════════════════════════════════════════════════════

func refresh_skill_buttons(unit) -> void:
	# 清除舊按鈕
	for child in skill_container.get_children():
		child.queue_free()
	_hide_skill_tooltip()

	if unit == null or unit.data == null:
		return

	for skill_res in unit.data.get_effective_skills():
		if not skill_res is SkillData:
			continue
		var skill = skill_res
		var cooldown_left = 0
		if unit.has_method("get_skill_cooldown_remaining"):
			cooldown_left = unit.get_skill_cooldown_remaining(skill)
		var effective_ap_cost := int(skill.ap_cost)
		if battle_manager != null and battle_manager.has_method("get_effective_skill_ap_cost"):
			effective_ap_cost = int(battle_manager.get_effective_skill_ap_cost(unit, skill))
		var btn = Button.new()
		btn.text = "%s\n%s" % [skill.get_display_name(), "被動" if skill.is_passive else "AP:%d" % effective_ap_cost]
		btn.custom_minimum_size = Vector2(92, 56)
		btn.clip_text = true
		btn.tooltip_text = ""
		if cooldown_left > 0:
			var cd_badge := Label.new()
			cd_badge.text = "CD %d" % cooldown_left
			cd_badge.add_theme_font_size_override("font_size", 10)
			cd_badge.add_theme_color_override("font_color", Color(0.95, 0.82, 0.36, 1.0))
			cd_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cd_badge.custom_minimum_size = Vector2(40, 14)
			cd_badge.position = Vector2(4, 2)
			btn.add_child(cd_badge)
		# 若 AP 不足則禁用
		btn.disabled = skill.is_passive or unit.current_ap < effective_ap_cost or cooldown_left > 0
		btn.mouse_entered.connect(func():
			_show_skill_tooltip(btn, skill, cooldown_left, effective_ap_cost)
		)
		btn.mouse_exited.connect(_hide_skill_tooltip)
		btn.focus_exited.connect(_hide_skill_tooltip)
		if not skill.is_passive:
			btn.pressed.connect(func():
				if battle_manager:
					battle_manager.request_skill(skill)
			)
		skill_container.add_child(btn)

func _show_skill_tooltip(anchor: Control, skill: SkillData, cooldown_left: int, effective_ap_cost: int = -1) -> void:
	if _skill_tooltip_panel == null or _skill_tooltip_label == null:
		return
	if anchor == null or not is_instance_valid(anchor):
		return

	var lines: Array[String] = []
	lines.append("[b]%s[/b]" % skill.get_display_name())
	var shown_ap_cost := int(skill.ap_cost) if effective_ap_cost < 0 else effective_ap_cost
	lines.append("AP 消耗: %d" % shown_ap_cost)
	lines.append("冷卻: %d 回合" % int(skill.cooldown_turns))
	if cooldown_left > 0:
		lines.append("[color=#f4d278]剩餘冷卻: %d[/color]" % cooldown_left)
	var skill_desc := String(skill.get_display_description())
	if skill_desc != "":
		lines.append(skill_desc)
	var skill_tags := SkillDataCsvLoader.get_skill_tags_from_skill(skill)
	if not skill_tags.is_empty():
		var chip_parts: Array[String] = []
		for raw_tag in skill_tags:
			var tag_text: String = SkillDataCsvLoader.get_localized_tag_text(String(raw_tag))
			if tag_text != "":
				chip_parts.append("[bgcolor=#2d4a80][color=#c8ddff] %s [/color][/bgcolor]" % tag_text)
		if not chip_parts.is_empty():
			lines.append(" ".join(chip_parts))
	_skill_tooltip_label.text = "\n".join(lines)
	var tooltip_size = _skill_tooltip_panel.get_combined_minimum_size()

	var pos = anchor.global_position + Vector2(0, -tooltip_size.y - 8)
	if pos.y < 8:
		pos = anchor.global_position + Vector2(0, anchor.size.y + 8)
	if pos.x + tooltip_size.x > get_viewport().get_visible_rect().size.x - 8:
		pos.x = get_viewport().get_visible_rect().size.x - tooltip_size.x - 8
	if pos.x < 8:
		pos.x = 8
	_skill_tooltip_panel.global_position = pos
	_skill_tooltip_panel.visible = true

func _hide_skill_tooltip() -> void:
	if _skill_tooltip_panel != null:
		_skill_tooltip_panel.visible = false

# ═══════════════════════════════════════════════════════════════
#  EventBus 回呼
# ═══════════════════════════════════════════════════════════════

func _on_turn_started(unit) -> void:
	_focus_unit = unit
	_update_unit_info(_focus_unit)
	_refresh_ap_dots(unit)
	_refresh_player_portrait_list()
	if unit.data.team == 0:
		action_panel.visible = true
		refresh_skill_buttons(unit)
		_refresh_delay_action_button(unit)
		# turn_started 可能先於 BattleManager 進入 PLAYER_TURN，延遲一拍再校正按鈕狀態
		call_deferred("_refresh_delay_action_button", unit)
		_add_log("[color=cyan]── %s 的回合 ──[/color]" % unit.data.get_display_name())
	else:
		action_panel.visible = false
		_add_log("[color=orange]敵方 %s 行動中...[/color]" % unit.data.get_display_name())
	
	# 更新回合順序顯示
	_refresh_turn_order_display()

func _on_unit_hp_changed(unit, old_hp: int, new_hp: int) -> void:
	if unit == _focus_unit:
		_update_unit_info(unit)
	if unit == _hover_preview_unit:
		_set_hover_preview(unit)
	_refresh_player_portrait_list()

func _on_unit_ap_changed(unit, old_ap: int, new_ap: int) -> void:
	if unit == _focus_unit:
		_update_unit_info(unit)
		_refresh_ap_dots(unit)
		if unit.data.team == 0:
			refresh_skill_buttons(unit)
			_refresh_delay_action_button(unit)
	# 更新回合順序顯示
	_refresh_turn_order_display()
	_refresh_player_portrait_list()

func _refresh_delay_action_button(unit) -> void:
	if unit == null or not is_instance_valid(unit):
		btn_delay_action.disabled = true
		return
	if unit.data == null or unit.data.team != 0:
		btn_delay_action.disabled = true
		return
	if battle_manager and battle_manager.has_method("can_request_delay_action"):
		btn_delay_action.disabled = not battle_manager.can_request_delay_action(unit)
	else:
		btn_delay_action.disabled = false

func _on_unit_attacked(attacker, target, damage: int) -> void:
	var reduced = max(0, damage - target.data.get_effective_defense())
	_add_log("[color=red]%s 攻擊 %s：造成 %d 傷害[/color]" % [attacker.data.get_display_name(), target.data.get_display_name(), reduced])

func _on_unit_died(unit) -> void:
	if unit == _pinned_preview_unit:
		_pinned_preview_unit = null
	_add_log("[color=gray]%s 倒下了。[/color]" % unit.data.get_display_name())
	if unit == _focus_unit:
		_update_unit_info(unit)
	_refresh_turn_order_display()
	_refresh_player_portrait_list()

func _on_cell_clicked(_cell: Vector2i) -> void:
	# 玩家手動點地圖後，解除列表點選預覽鎖定，恢復滑鼠懸停資訊。
	_pinned_preview_unit = null

func _on_round_started(round_num: int) -> void:
	round_label.text = "Round %d" % round_num
	_add_log("\n[b]═══ 第 %d 回合 ═══[/b]" % round_num)
	_refresh_turn_order_display()
	_refresh_player_portrait_list()

func _on_battle_started() -> void:
	_refresh_player_portrait_list()
	_refresh_passives_button_state()

func set_victory_return(scene_path: String, button_text: String = "返回選單") -> void:
	_victory_return_scene_path = scene_path
	_victory_return_button_text = button_text

func set_defeat_return(scene_path: String, button_text: String = "返回選單") -> void:
	_defeat_return_scene_path = scene_path
	_defeat_return_button_text = button_text

func set_debug_force_result_buttons(enabled: bool) -> void:
	_ensure_debug_force_result_buttons()
	if _btn_debug_force_victory != null:
		_btn_debug_force_victory.visible = enabled
	if _btn_debug_force_defeat != null:
		_btn_debug_force_defeat.visible = enabled

func _on_battle_ended(winner: String) -> void:
	if is_instance_valid(_draft_overlay) or is_instance_valid(_victory_click_surface):
		return
	_last_battle_winner = winner
	action_panel.visible = false
	_refresh_ap_dots(null)
	result_overlay.visible = true
	if winner == "player":
		result_label.text = "勝利！"
		result_label.add_theme_color_override("font_color", Color.GOLD)
		btn_restart.text = _victory_return_button_text if not _victory_return_scene_path.is_empty() else "重新開始"
		if _victory_return_scene_path == DRAFT_SCENE_PATH:
			btn_restart.hide()
			result_label.text = "勝利！\n\n點擊任意位置抽選獎勵"
			_prepare_victory_click()
	else:
		result_label.text = "敗北..."
		result_label.add_theme_color_override("font_color", Color.RED)
		btn_restart.text = _defeat_return_button_text if not _defeat_return_scene_path.is_empty() else "重新開始"

func _prepare_victory_click() -> void:
	_victory_click_surface = Control.new()
	_victory_click_surface.name = "VictoryClickSurface"
	add_child(_victory_click_surface)
	_victory_click_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_victory_click_surface.mouse_filter = Control.MOUSE_FILTER_STOP
	_victory_click_surface.gui_input.connect(_on_victory_continue_input)
	# Do not reuse the attack/debug click that produced the victory.
	await get_tree().create_timer(0.35).timeout
	_victory_click_ready = true

func _on_victory_continue_input(event: InputEvent) -> void:
	var clicked: bool = event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]
	var touched: bool = event is InputEventScreenTouch and event.pressed
	if clicked or touched:
		get_viewport().set_input_as_handled()
		if _victory_click_ready:
			_open_victory_draft()

func _open_victory_draft() -> void:
	if is_instance_valid(_draft_overlay):
		return
	var run := get_node_or_null("/root/RogueliteRun")
	if run == null or not run.has_pending_draft():
		return
	_victory_click_ready = false
	if is_instance_valid(_victory_click_surface):
		_victory_click_surface.queue_free()
	main_hud.hide()
	result_overlay.hide()
	var overlay_layer := CanvasLayer.new()
	overlay_layer.name = "BattleDraftLayer"
	overlay_layer.layer = 100
	overlay_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(overlay_layer)
	_draft_overlay = load(DRAFT_SCENE_PATH).instantiate()
	_draft_overlay.battle_overlay_mode = true
	overlay_layer.add_child(_draft_overlay)
	# Preserve the real battle world/camera; only the modal UI keeps processing.
	var battle_root := get_tree().current_scene
	if battle_root != null:
		battle_root.process_mode = Node.PROCESS_MODE_DISABLED

# ═══════════════════════════════════════════════════════════════
#  輔助函數
# ═══════════════════════════════════════════════════════════════

func _update_unit_info(unit) -> void:
	if unit_info_label == null or unit == null or not is_instance_valid(unit):
		return
	if unit.data == null:
		return
	unit_info_label.text = (
		"[b]%s[/b]\nHP: %d / %d\nAP: %d / %d" % [
			unit.data.get_display_name(),
			unit.current_hp, unit.data.get_effective_max_hp(),
			unit.current_ap, _get_effective_max_ap(unit)
		]
	)

func _setup_ap_dots() -> void:
	if ap_dots_row == null:
		return
	for child in ap_dots_row.get_children():
		child.queue_free()
	_ap_dot_labels.clear()
	ap_dots_row.add_theme_constant_override("separation", 8)
	for i in range(AP_DOT_SLOTS):
		var dot := Label.new()
		dot.text = "●"
		dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		dot.custom_minimum_size = Vector2(18, 18)
		dot.add_theme_font_size_override("font_size", 20)
		dot.add_theme_color_override("font_color", AP_DOT_INACTIVE_COLOR)
		ap_dots_row.add_child(dot)
		_ap_dot_labels.append(dot)

func _refresh_ap_dots(unit) -> void:
	if _ap_dot_labels.is_empty():
		return
	var current_ap := 0
	var max_ap := 0
	if unit != null and unit.data != null:
		current_ap = clampi(int(unit.current_ap), 0, AP_DOT_SLOTS)
		max_ap = clampi(_get_effective_max_ap(unit), 0, AP_DOT_SLOTS)
	for i in range(_ap_dot_labels.size()):
		var dot = _ap_dot_labels[i]
		var is_active = i < current_ap and i < max_ap
		# 額外 AP 只在實際持有超過一般上限時顯示，避免平時誤認為有八格可用。
		dot.visible = i < BASE_AP_DOT_SLOTS or i < current_ap
		if not is_active:
			dot.add_theme_color_override("font_color", AP_DOT_INACTIVE_COLOR)
		elif i >= BASE_AP_DOT_SLOTS:
			dot.add_theme_color_override("font_color", AP_DOT_OVERFLOW_COLOR)
		else:
			dot.add_theme_color_override("font_color", AP_DOT_ACTIVE_COLOR)

func _get_effective_max_ap(unit) -> int:
	if unit == null or unit.data == null:
		return 0
	if battle_manager != null and battle_manager.has_method("get_effective_max_ap"):
		return int(battle_manager.get_effective_max_ap(unit))
	return int(unit.data.max_ap)

var _log_lines: Array[String] = []
const MAX_LOG_LINES := 12

func _add_log(text: String) -> void:
	_log_lines.append(text)
	if _log_lines.size() > MAX_LOG_LINES:
		_log_lines.remove_at(0)
	log_label.text = "\n".join(_log_lines)

func _on_cell_hovered(cell: Vector2i) -> void:
	if hover_info_label == null:
		return
	if battle_manager == null:
		return
	if _pinned_preview_unit != null and is_instance_valid(_pinned_preview_unit):
		if cell != _pinned_preview_unit.grid_pos:
			return
	var grid = battle_manager.get_node_or_null("HexGrid")
	if grid == null:
		grid = battle_manager.get_node_or_null("IsoGrid")
	if grid == null:
		return
	var unit = grid.get_unit_on_cell(cell)
	if unit == null or unit.data == null:
		_hover_preview_unit = null
		hover_info_label.text = "[b]格子(%d,%d)[/b]\n%s" % [
			cell.x,
			cell.y,
			grid.get_cell_hover_text(cell)
		]
		return
	_set_hover_preview(unit)

func _set_hover_preview(unit) -> void:
	_hover_preview_unit = unit
	if hover_info_label == null or unit == null or unit.data == null:
		return
	if int(unit.data.team) == 1:
		hover_info_label.text = _build_enemy_hover_info(unit)
		return

	hover_info_label.text = (
		"[b]%s[/b]\nHP: %d / %d\n攻擊: %d  防禦: %d\n移動: %d  射程: %d\n速度: %d  回AP: %d" % [
			unit.data.get_display_name(),
			unit.current_hp,
			unit.data.get_effective_max_hp(),
			unit.data.get_effective_attack(),
			unit.data.get_effective_defense(),
			unit.data.get_effective_move_range(),
			unit.data.attack_range,
			unit.data.get_effective_speed(),
			unit.data.ap_per_turn,
		]
	)

## Developer-facing enemy dossier.  It deliberately exposes the data that a
## player can infer from an enemy's identity during this test phase, so trait,
## surface and role wiring can be checked without leaving a battle.
func _build_enemy_hover_info(unit) -> String:
	var data: UnitData = unit.data
	var trait_profile: EnemyTraitProfile = data.enemy_trait_profile
	var lines: Array[String] = [
		"[b][color=#ffbf78]%s[/color][/b]" % (GameText.text("battle.enemy_info.header", "Enemy: %s") % data.get_display_name()),
		GameText.text("battle.enemy_info.stats", "HP %d / %d   ATK %d  DEF %d") % [unit.current_hp, data.get_effective_max_hp(), data.get_effective_attack(), data.get_effective_defense()],
		GameText.text("battle.enemy_info.identity", "Type: %s   Tier: %s") % [_display_or_dash(data.creature_type), _display_or_dash(data.threat_tier)],
		GameText.text("battle.enemy_info.role_environment", "Role: %s   Environment: %s") % [_display_or_dash(data.combat_role), _display_or_dash(data.environment_profile)],
	]
	if trait_profile != null:
		lines.append(GameText.text("battle.enemy_info.trait", "Trait: %s") % _display_or_dash(trait_profile.trait_id))
		if not trait_profile.immune_damage_tags.is_empty():
			lines.append(GameText.text("battle.enemy_info.damage_immunity", "Damage immune: %s") % _tags_text(trait_profile.immune_damage_tags))
		if not trait_profile.resistance_damage_tags.is_empty():
			lines.append(GameText.text("battle.enemy_info.resistance", "Resist: %s (x%.2f)") % [_tags_text(trait_profile.resistance_damage_tags), trait_profile.resistance_multiplier])
		if not trait_profile.weakness_damage_tags.is_empty():
			lines.append(GameText.text("battle.enemy_info.weakness", "Weak: %s (x%.2f)") % [_tags_text(trait_profile.weakness_damage_tags), trait_profile.weakness_multiplier])
		if not trait_profile.immune_surface_damage_ids.is_empty():
			lines.append(GameText.text("battle.enemy_info.surface_immunity", "Surface immune: %s") % _tags_text(trait_profile.immune_surface_damage_ids))
	var skill_names: Array[String] = []
	for skill in data.get_effective_skills():
		if skill != null:
			skill_names.append(skill.get_display_name())
	if not skill_names.is_empty():
		lines.append(GameText.text("battle.enemy_info.skills", "Skills: %s") % ", ".join(skill_names))
	return "\n".join(lines)

func _tags_text(tags: PackedStringArray) -> String:
	var values: Array[String] = []
	for tag in tags:
		values.append(String(tag))
	return ", ".join(values)

func _display_or_dash(value: String) -> String:
	return value if not value.strip_edges().is_empty() else "-"

# ═══════════════════════════════════════════════════════════════
#  回合順序顯示
# ═══════════════════════════════════════════════════════════════

func _refresh_turn_order_display() -> void:
	if turn_order_container == null or battle_manager == null:
		return

	# 清除舊列表
	for child in turn_order_container.get_children():
		child.queue_free()

	var title = Label.new()
	title.text = "行動順序"
	title.add_theme_font_size_override("font_size", 14)
	turn_order_container.add_child(title)

	var current_index = clampi(battle_manager.turn_index, 0, max(0, battle_manager.turn_order.size() - 1))
	for i in range(battle_manager.turn_order.size()):
		var unit = battle_manager.turn_order[i]
		if unit == null or unit.current_hp <= 0:
			continue

		var is_current: bool = (i == current_index)
		var is_spent: bool = (i < battle_manager.turn_index)

		# 每個單位一行：頭像色塊 + 名字按鈕
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(160, 36)
		row.add_theme_constant_override("separation", 4)

		# 頭像色塊（按隊伍上色，藍色=玩家，橘色=敵方）
		var avatar_bg := ColorRect.new()
		avatar_bg.custom_minimum_size = Vector2(28, 28)
		avatar_bg.color = Color(0.26, 0.46, 0.8) if unit.data.team == 0 else Color(0.8, 0.35, 0.2)
		avatar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(avatar_bg)

		var avatar_lbl := Label.new()
		avatar_lbl.text = unit.data.get_display_name().left(1)
		avatar_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		avatar_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		avatar_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		avatar_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		avatar_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		avatar_bg.add_child(avatar_lbl)

		# 名字按鈕（可點擊移動鏡頭）
		var name_btn := Button.new()
		name_btn.text = unit.data.get_display_name()
		name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_btn.custom_minimum_size = Vector2(0, 36)
		name_btn.add_theme_font_size_override("font_size", 12)
		name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var captured_unit: BattleUnit = unit
		name_btn.pressed.connect(func():
			_focus_camera_on_unit(captured_unit)
		)
		row.add_child(name_btn)

		# 當前行動中：整排亮起
		if is_current:
			row.modulate = PLAYER_TURN_COLOR if unit.data.team == 0 else ENEMY_TURN_COLOR
		# 已行動過：壓灰
		elif is_spent:
			row.modulate = Color(0.6, 0.6, 0.6, 0.55)

		turn_order_container.add_child(row)

func _refresh_player_portrait_list() -> void:
	if player_portrait_container == null:
		return

	for child in player_portrait_container.get_children():
		child.queue_free()

	var title = Label.new()
	title.text = "玩家角色"
	title.add_theme_font_size_override("font_size", 14)
	player_portrait_container.add_child(title)

	if battle_manager == null:
		return

	for unit in battle_manager.all_units:
		if unit == null or not is_instance_valid(unit):
			continue
		if unit.data == null or unit.data.team != 0:
			continue

		var row = HBoxContainer.new()
		row.custom_minimum_size = Vector2(150, 42)
		row.add_theme_constant_override("separation", 6)

		var avatar_bg = ColorRect.new()
		avatar_bg.custom_minimum_size = Vector2(28, 28)
		avatar_bg.color = Color(0.26, 0.46, 0.8, 1.0)
		row.add_child(avatar_bg)

		var avatar_label = Label.new()
		avatar_label.text = unit.data.get_display_name().left(1)
		avatar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		avatar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		avatar_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		avatar_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		avatar_bg.add_child(avatar_label)

		var item_btn = Button.new()
		item_btn.custom_minimum_size = Vector2(112, 42)
		item_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		item_btn.add_theme_font_size_override("font_size", 12)
		var marker = "●" if unit.is_alive else "✖"
		item_btn.text = "%s %s\nHP %d/%d" % [
			marker,
			unit.data.get_display_name(),
			unit.current_hp,
			unit.data.get_effective_max_hp()
		]
		if not unit.is_alive:
			item_btn.disabled = true
			item_btn.modulate = Color(1.0, 1.0, 1.0, 0.5)
			avatar_bg.modulate = Color(1.0, 1.0, 1.0, 0.5)
		item_btn.pressed.connect(func():
			_focus_camera_on_unit(unit)
		)
		row.add_child(item_btn)
		player_portrait_container.add_child(row)

func _focus_camera_on_unit(unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	if battle_manager == null:
		return
	var camera = battle_manager.get_node_or_null("../Camera2D")
	if camera == null:
		return
	if camera.has_method("focus_on_unit"):
		camera.focus_on_unit(unit, 0.15)
	elif camera is Camera2D:
		(camera as Camera2D).position = unit.global_position
	
	# 顯示該單位位置的白框遊標
	_show_unit_cursor(unit)
	_pinned_preview_unit = unit
	_set_hover_preview(unit)
	
	# 更新右下角的單位資訊
	_update_unit_info(unit)

## 在指定單位的位置顯示白框遊標
func _show_unit_cursor(unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var iso_grid = battle_manager.get_node_or_null("IsoGrid")
	if iso_grid == null:
		return
	
	# 清除舊遊標
	if iso_grid.has_method("_clear_cursor_highlight"):
		iso_grid.call("_clear_cursor_highlight")
	
	# 繪製新遊標
	if iso_grid.has_method("get_display_polygon"):
		var poly = iso_grid.call("get_display_polygon", unit.grid_pos)
		var line = Line2D.new()
		line.points = poly
		line.closed = true
		line.width = 2.0
		line.default_color = Color.WHITE
		line.z_as_relative = false
		var GridDepthScript = preload("res://scripts/battle/GridDepth.gd")
		line.z_index = GridDepthScript.cursor(unit.grid_pos, iso_grid.call("get_cell_height", unit.grid_pos))
		var highlight_layer = iso_grid.get_node_or_null("HighlightLayer")
		if highlight_layer != null:
			highlight_layer.add_child(line)
			# 由於無法直接訪問私有變數_cursor_polys，我們使用call_deferred來延遲設置
			if iso_grid.has_method("call"):
				# 嘗試直接添加到ISO Grid的內部list
				var cursor_polys = iso_grid.get("_cursor_polys")
				if cursor_polys != null:
					cursor_polys.append(line)
