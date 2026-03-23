## BattleUI.gd — 戰鬥 HUD 介面控制器
## 顯示回合順序列表、當前單位 AP、行動按鈕、Boss HP 條

extends CanvasLayer

@onready var EventBus: Node = get_node("/root/EventBus")
@onready var main_hud: Control = $MainHUD

# ── 子節點引用 ────────────────────────────────────────────────
@onready var action_panel: PanelContainer = %ActionPanel
@onready var btn_move: Button = %BtnMove
@onready var btn_attack: Button = %BtnAttack
@onready var btn_end_turn: Button = %BtnEndTurn
@onready var skill_container: HBoxContainer = %SkillContainer

@onready var turn_order_panel: PanelContainer = %TurnOrderPanel
@onready var unit_info_label: RichTextLabel = %UnitInfoLabel
@onready var hover_info_label: RichTextLabel = %HoverInfoLabel
@onready var round_label: Label = %RoundLabel
@onready var log_label: RichTextLabel = %BattleLog

@onready var result_overlay: PanelContainer = %ResultOverlay
@onready var result_label: Label = %ResultLabel
@onready var btn_restart: Button = %BtnRestart

# ── 連結 BattleManager ────────────────────────────────────────
var battle_manager: Node = null

# ── 回合順序顯示容器 ────────────────────────────────────────
var turn_order_container: VBoxContainer = null
var _focus_unit = null
var _hover_preview_unit = null
const PLAYER_TURN_COLOR := Color(0.45, 0.9, 1.0)
const ENEMY_TURN_COLOR := Color(1.0, 0.7, 0.35)

# ─────────────────────────────────────────────────────────────
func _ready() -> void:
	_ensure_hover_preview_nodes()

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
	btn_move.pressed.connect(_on_btn_move)
	btn_attack.pressed.connect(_on_btn_attack)
	btn_end_turn.pressed.connect(_on_btn_end_turn)
	btn_restart.pressed.connect(_on_btn_restart)

	# EventBus 訊號
	EventBus.turn_started.connect(_on_turn_started)
	EventBus.unit_hp_changed.connect(_on_unit_hp_changed)
	EventBus.unit_ap_changed.connect(_on_unit_ap_changed)
	EventBus.unit_attacked.connect(_on_unit_attacked)
	EventBus.unit_died.connect(_on_unit_died)
	EventBus.cell_hovered.connect(_on_cell_hovered)
	EventBus.round_started.connect(_on_round_started)
	EventBus.battle_ended.connect(_on_battle_ended)

	result_overlay.visible = false
	action_panel.visible = false
	if hover_info_label:
		hover_info_label.text = "[b]角色預覽[/b]\n滑鼠移到角色格可查看資訊"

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

func _on_btn_restart() -> void:
	get_tree().reload_current_scene()

# ═══════════════════════════════════════════════════════════════
#  技能按鈕動態生成
# ═══════════════════════════════════════════════════════════════

func refresh_skill_buttons(unit) -> void:
	# 清除舊按鈕
	for child in skill_container.get_children():
		child.queue_free()

	if unit == null or unit.data == null:
		return

	for skill_res in unit.data.skills:
		if not skill_res is SkillData:
			continue
		var skill = skill_res
		var btn = Button.new()
		btn.text = "%s\n(AP:%d)" % [skill.get_display_name(), skill.ap_cost]
		btn.custom_minimum_size = Vector2(80, 56)
		btn.tooltip_text = skill.get_display_description()
		# 若 AP 不足則禁用
		btn.disabled = unit.current_ap < skill.ap_cost
		btn.pressed.connect(func():
			if battle_manager:
				battle_manager.request_skill(skill)
		)
		skill_container.add_child(btn)

# ═══════════════════════════════════════════════════════════════
#  EventBus 回呼
# ═══════════════════════════════════════════════════════════════

func _on_turn_started(unit) -> void:
	_focus_unit = unit
	_update_unit_info(_focus_unit)
	if unit.data.team == 0:
		action_panel.visible = true
		refresh_skill_buttons(unit)
		btn_move.disabled = false
		btn_attack.disabled = unit.current_ap < 1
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

func _on_unit_ap_changed(unit, old_ap: int, new_ap: int) -> void:
	if unit == _focus_unit:
		_update_unit_info(unit)
		if unit.data.team == 0:
			refresh_skill_buttons(unit)
			btn_move.disabled = false
			btn_attack.disabled = unit.current_ap < 1
	# 更新回合順序顯示
	_refresh_turn_order_display()

func _on_unit_attacked(attacker, target, damage: int) -> void:
	var reduced = max(0, damage - target.data.defense)
	_add_log("[color=red]%s 攻擊 %s：造成 %d 傷害[/color]" % [attacker.data.get_display_name(), target.data.get_display_name(), reduced])

func _on_unit_died(unit) -> void:
	_add_log("[color=gray]%s 倒下了。[/color]" % unit.data.get_display_name())
	if unit == _focus_unit:
		_update_unit_info(unit)
	_refresh_turn_order_display()

func _on_round_started(round_num: int) -> void:
	round_label.text = "Round %d" % round_num
	_add_log("\n[b]═══ 第 %d 回合 ═══[/b]" % round_num)
	_refresh_turn_order_display()

func _on_battle_ended(winner: String) -> void:
	action_panel.visible = false
	result_overlay.visible = true
	if winner == "player":
		result_label.text = "勝利！"
		result_label.add_theme_color_override("font_color", Color.GOLD)
	else:
		result_label.text = "敗北..."
		result_label.add_theme_color_override("font_color", Color.RED)

# ═══════════════════════════════════════════════════════════════
#  輔助函數
# ═══════════════════════════════════════════════════════════════

func _update_unit_info(unit) -> void:
	if unit_info_label == null or unit.data == null:
		return
	unit_info_label.text = (
		"[b]%s[/b]\nHP: %d / %d\nAP: %d / %d" % [
			unit.data.get_display_name(),
			unit.current_hp, unit.data.max_hp,
			unit.current_ap, unit.data.max_ap
		]
	)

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
	var grid = battle_manager.get_node_or_null("IsoGrid")
	if grid == null:
		return
	var unit = grid.get_unit_on_cell(cell)
	if unit == null or unit.data == null:
		_hover_preview_unit = null
		hover_info_label.text = "[b]角色預覽[/b]\n滑鼠移到角色格可查看資訊"
		return
	_set_hover_preview(unit)

func _set_hover_preview(unit) -> void:
	_hover_preview_unit = unit
	if hover_info_label == null or unit == null or unit.data == null:
		return

	hover_info_label.text = (
		"[b]%s[/b]\nHP: %d / %d\n攻擊: %d  防禦: %d\n移動: %d  射程: %d\n速度: %d  回AP: %d" % [
			unit.data.get_display_name(),
			unit.current_hp,
			unit.data.max_hp,
			unit.data.attack,
			unit.data.defense,
			unit.data.move_range,
			unit.data.attack_range,
			unit.data.speed,
			unit.data.ap_per_turn,
		]
	)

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

		var label = Label.new()
		var is_current = i == current_index
		var is_spent = i < battle_manager.turn_index
		var marker = "▶" if is_current else ("✓" if is_spent else "•")
		label.text = "%s %s  SPD:%d  AP:%d" % [marker, unit.data.get_display_name(), unit.data.speed, unit.current_ap]
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override(
			"font_color",
			PLAYER_TURN_COLOR if unit.data.team == 0 else ENEMY_TURN_COLOR
		)
		if is_spent:
			label.modulate = Color(1.0, 1.0, 1.0, 0.5)
		turn_order_container.add_child(label)
