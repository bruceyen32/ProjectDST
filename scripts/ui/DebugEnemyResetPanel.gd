## DebugEnemyResetPanel.gd — 開發期敵人重置面板（僅 Debug 用）
## 快捷鍵：F3 開啟/關閉
## 使用：選擇敵人預設組合 → 點擊「重置敵人」按鈕
## 注意：僅在關卡進行中使用（建議於我方回合結束後操作）

extends CanvasLayer

# ── 預設敵人組合（顯示名稱 → [unit_id, ...]）─────────────────
# 空陣列 = 使用關卡原始設定（level_config.enemy_spawns）
const ENEMY_PRESETS: Dictionary = {
	"關卡原始配置": [],
	"壓迫型  (warrior + berserker)": ["enemy_warrior", "enemy_goblin_berserker"],
	"哥布林精英 (shield + berserker + slinger)": ["enemy_goblin_shieldbearer", "enemy_goblin_berserker", "enemy_goblin_slinger"],
	"反機動型 (scout + fast archer)": ["enemy_archer_scout", "enemy_archer_fast"],
	"干擾型  (bomber + slinger)": ["enemy_goblin_bomber", "enemy_goblin_slinger"],
	"召喚型  (beast tamer)": ["enemy_goblin_beast_tamer"],
	"BOSS關  (shaman + berserker)": ["boss_goblin_shaman", "enemy_goblin_berserker"],
	"地形殺組 (trap + warrior)": ["enemy_trap_thrower", "enemy_warrior"],
	"元素反應組 (resonance + slinger)": ["enemy_resonance_core", "enemy_goblin_slinger"],
	"單一 - 壓迫型戰士": ["enemy_warrior"],
	"單一 - 弓手斥候": ["enemy_archer_scout"],
	"單一 - 地形殺": ["enemy_trap_thrower"],
	"單一 - 元素共鳴核心": ["enemy_resonance_core"],
}

# ── 節點引用 ──────────────────────────────────────────────────
var _panel: PanelContainer
var _preset_list: ItemList
var _enemy_count_spin: SpinBox
var _status_label: Label
var _btn_reset: Button
var _btn_close: Button

# ── 回呼：由 BattleUI 設定 ────────────────────────────────────
var _reset_callable: Callable          # BaseBattleLevelScene.debug_reset_enemies(ids, positions)
var _get_positions_callable: Callable  # BaseBattleLevelScene.debug_get_original_enemy_positions()

# ─────────────────────────────────────────────────────────────
func _ready() -> void:
	layer = 129
	_build_ui()
	hide()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and visible:
			hide()
			get_viewport().set_input_as_handled()

# ── 公開 API ──────────────────────────────────────────────────

func open(reset_callable: Callable, get_positions_callable: Callable) -> void:
	_reset_callable = reset_callable
	_get_positions_callable = get_positions_callable
	_status_label.text = ""
	show()

func toggle(reset_callable: Callable, get_positions_callable: Callable) -> void:
	if visible:
		hide()
	else:
		open(reset_callable, get_positions_callable)

# ── UI 建構 ──────────────────────────────────────────────────

func _build_ui() -> void:
	# 半透明背景阻擋點擊穿透
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)

	# 主面板（置中）
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(380, 480)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_panel.add_child(vbox)

	# 標題列
	var title_row := HBoxContainer.new()
	vbox.add_child(title_row)

	var title_label := Label.new()
	title_label.text = "[DEBUG] 敵人重置  (F3)"
	title_label.add_theme_font_size_override("font_size", 16)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title_label)

	_btn_close = Button.new()
	_btn_close.text = "✕"
	_btn_close.custom_minimum_size = Vector2(32, 32)
	_btn_close.pressed.connect(hide)
	title_row.add_child(_btn_close)

	var hint := Label.new()
	hint.text = "選擇預設組合後點擊「重置敵人」，出生位置沿用關卡原始配置。\n建議於我方回合結束後操作，避免打斷動畫。"
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(hint)

	var sep := HSeparator.new()
	vbox.add_child(sep)

	# 預設清單
	_preset_list = ItemList.new()
	_preset_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preset_list.custom_minimum_size = Vector2(0, 300)
	for preset_name: String in ENEMY_PRESETS.keys():
		_preset_list.add_item(preset_name)
	_preset_list.select(0)
	vbox.add_child(_preset_list)

	var sep2 := HSeparator.new()
	vbox.add_child(sep2)

	# 敵人數量選擇
	var count_row := HBoxContainer.new()
	count_row.add_theme_constant_override("separation", 8)
	vbox.add_child(count_row)

	var count_label := Label.new()
	count_label.text = "敵人數量"
	count_label.custom_minimum_size = Vector2(80, 0)
	count_row.add_child(count_label)

	_enemy_count_spin = SpinBox.new()
	_enemy_count_spin.min_value = 1
	_enemy_count_spin.max_value = 10
	_enemy_count_spin.value = 2
	_enemy_count_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count_row.add_child(_enemy_count_spin)

	var sep3 := HSeparator.new()
	vbox.add_child(sep3)

	# 重置按鈕
	_btn_reset = Button.new()
	_btn_reset.text = "⚔ 重置敵人配置"
	_btn_reset.custom_minimum_size = Vector2(0, 40)
	_btn_reset.pressed.connect(_on_reset_pressed)
	vbox.add_child(_btn_reset)

	# 狀態訊息
	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", Color(0.6, 0.95, 0.6))
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status_label)

# ── 內部邏輯 ─────────────────────────────────────────────────

func _on_reset_pressed() -> void:
	var selected: Array = _preset_list.get_selected_items()
	if selected.is_empty():
		_status_label.text = "請先選擇預設組合"
		return

	var preset_name: String = _preset_list.get_item_text(selected[0])
	var base_enemy_ids: Array = ENEMY_PRESETS.get(preset_name, [])
	var desired_count: int = int(_enemy_count_spin.value)

	if not _reset_callable.is_valid():
		_status_label.text = "錯誤：重置回呼未設定"
		return

	# 根據數量調整敵人列表
	var final_enemy_ids: Array = []
	if base_enemy_ids.is_empty():
		# 關卡原始配置：直接取位置
		if _get_positions_callable.is_valid():
			var positions: Array = _get_positions_callable.call()
			final_enemy_ids = []  # 仍然空陣列表示用原始 spawns
	else:
		# 非空配置：根據數量裁切或重複
		if base_enemy_ids.size() >= desired_count:
			# 裁切：取前 desired_count 隻
			final_enemy_ids = base_enemy_ids.slice(0, desired_count)
		else:
			# 重複：循環補充
			final_enemy_ids = []
			for i: int in range(desired_count):
				final_enemy_ids.append(base_enemy_ids[i % base_enemy_ids.size()])

	# 取得關卡原始出生位置
	var spawn_positions: Array = []
	if _get_positions_callable.is_valid():
		spawn_positions = _get_positions_callable.call()

	_reset_callable.call(final_enemy_ids, spawn_positions)
	_status_label.text = "已重置：%s x %d 隻" % [preset_name, desired_count]
	hide()
