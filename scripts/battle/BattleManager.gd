## BattleManager.gd — 戰鬥核心狀態機
## 控制回合順序、玩家輸入階段、勝負判定

extends Node

@onready var EventBus: Node = get_node("/root/EventBus")

# ── 狀態機列舉 ────────────────────────────────────────────────
enum BattleState {
	IDLE,            # 等待開始
	ROUND_START,     # 本大回合初始化（重排序）
	PLAYER_TURN,     # 等待玩家輸入
	SELECT_MOVE,     # 已選單位，等待點選移動目標
	SELECT_ATTACK,   # 等待選擇普攻目標
	SELECT_SKILL,    # 等待選擇技能目標
	ANIMATING,       # 執行動畫中（鎖定輸入）
	ENEMY_TURN,      # AI 回合
	BATTLE_END,      # 戰鬥結束
}

# ── 場景連結的參考 ────────────────────────────────────────────
@onready var iso_grid = $IsoGrid
@onready var units_layer: Node2D = $UnitsLayer
@onready var battle_ui: CanvasLayer = $BattleUI
@onready var battle_camera: Camera2D = get_node_or_null("../Camera2D")

# ── 執行期狀態 ────────────────────────────────────────────────
var state: BattleState = BattleState.IDLE
var all_units: Array = []
var turn_order: Array = []
var turn_index: int = 0
var round_number: int = 0
var _round_started_units: Dictionary = {}
var _round_delayed_units: Dictionary = {}
var _turn_entry_ap_by_unit: Dictionary = {}

var selected_unit = null
var pending_skill = null      # 待選擇目標的技能（SkillData）
var pending_teleport_unit = null
var teleport_selecting_destination: bool = false

var _reachable_tiered: Dictionary = {}
var _reachable_cells: Array = []
var _targetable_cells: Array = []
var _cached_unreachable_cells: Array[Vector2i] = []
var _cached_basic_attack_range_cells: Array[Vector2i] = []
var _cached_attackable_enemy_cells: Array[Vector2i] = []
var _cached_attackable_enemy_cell_set: Dictionary = {}
var _hover_preview_mode: String = "none"
var _hover_preview_target_unit_id: int = 0

# Warrior status round trackers.
var _off_balance_rounds_by_unit: Dictionary = {}
var _root_rounds_by_unit: Dictionary = {}
var _bleed_rounds_by_unit: Dictionary = {}
var _stun_rounds_by_unit: Dictionary = {}
var _burning_rounds_by_unit: Dictionary = {}
var _guard_rounds_by_unit: Dictionary = {}
var _counter_rounds_by_unit: Dictionary = {}
var _damage_transfer_target_by_guardian: Dictionary = {}
var _damage_transfer_rounds_by_guardian: Dictionary = {}

const SKILL_WARRIOR_01_BATTERING_DRIVE := "skill.warrior_01_battering_drive.name"
const SKILL_WARRIOR_02_BULWARK_STEP := "skill.warrior_02_bulwark_step.name"
const SKILL_WARRIOR_03_IRON_PIN := "skill.warrior_03_iron_pin.name"
const SKILL_WARRIOR_05_FAULTLINE_CLEAVE := "skill.warrior_05_faultline_cleave.name"
const SKILL_WARRIOR_06_WALL_SENTENCE := "skill.warrior_06_wall_sentence.name"
const SKILL_WARRIOR_07_PHALANX_EXCHANGE := "skill.warrior_07_phalanx_exchange.name"
const SKILL_WARRIOR_08_SEISMIC_GUARD := "skill.warrior_08_seismic_guard.name"
const SKILL_WARRIOR_10_EMBER_RAM := "skill.warrior_10_ember_ram.name"

const STATUS_DAMAGE_BLEED := 10
const STATUS_DAMAGE_BURNING := 12

# ─────────────────────────────────────────────────────────────
func _ready() -> void:
	EventBus.cell_clicked.connect(_on_cell_clicked)
	EventBus.cell_hovered.connect(Callable(self, "_on_cell_hovered"))
	EventBus.unit_selected.connect(_on_unit_selected)
	EventBus.unit_deselected.connect(_on_unit_deselected)
	EventBus.action_cancelled.connect(_on_action_cancelled)
	EventBus.unit_died.connect(_on_unit_died)

# ═══════════════════════════════════════════════════════════════
#  戰鬥初始化
# ═══════════════════════════════════════════════════════════════

func start_battle() -> void:
	_enter_state(BattleState.ROUND_START)
	round_number = 0
	_clear_all_skill_statuses()
	all_units = []
	for child in units_layer.get_children():
		if child.has_method("start_turn"):
			all_units.append(child)
			iso_grid.set_unit_on_cell(child.grid_pos, child)
	EventBus.battle_started.emit()
	_start_round()

func abort_battle() -> void:
	_enter_state(BattleState.BATTLE_END)
	selected_unit = null
	pending_skill = null
	pending_teleport_unit = null
	teleport_selecting_destination = false
	_reachable_cells.clear()
	_targetable_cells.clear()
	turn_order.clear()
	all_units.clear()
	turn_index = 0
	round_number = 0
	_round_started_units.clear()
	_round_delayed_units.clear()
	_turn_entry_ap_by_unit.clear()
	_clear_all_skill_statuses()
	EventBus.unit_deselected.emit()
	EventBus.tile_highlight_cleared.emit()
	if battle_camera and battle_camera.has_method("stop_follow"):
		battle_camera.stop_follow()

func _start_round() -> void:
	round_number += 1
	if round_number > 1:
		iso_grid.advance_surface_round()
	_prune_unit_lists()
	# 依速度降冪排列行動順序（FFT 風格：快者先手）
	turn_order.clear()
	for u in all_units:
		if is_instance_valid(u) and u.is_alive:
			turn_order.append(u)
	turn_order.sort_custom(func(a, b): return a.data.get_effective_speed() > b.data.get_effective_speed())
	turn_index = 0
	_round_started_units.clear()
	_round_delayed_units.clear()
	_turn_entry_ap_by_unit.clear()
	EventBus.round_started.emit(round_number)
	# 所有單位重置回合已行動顏色
	for u in turn_order:
		if is_instance_valid(u):
			u.reset_done_visual()
	_begin_next_turn()

func _begin_next_turn() -> void:
	if state == BattleState.BATTLE_END:
		return
	_prune_unit_lists()
	if turn_order.is_empty():
		_enter_state(BattleState.BATTLE_END)
		return
	while turn_index < turn_order.size():
		var candidate = turn_order[turn_index]
		if is_instance_valid(candidate) and candidate.is_alive:
			break
		turn_index += 1

	if turn_index >= turn_order.size():
		_start_round()
		return

	var unit = turn_order[turn_index]
	if not is_instance_valid(unit) or not unit.is_alive:
		turn_index += 1
		_begin_next_turn()
		return
	var unit_id = unit.get_instance_id()
	if not _round_started_units.has(unit_id):
		_round_started_units[unit_id] = true
		unit.start_turn()
		await _apply_fire_dot_if_needed(unit)
		var stunned_on_turn_start := _get_status_rounds(_stun_rounds_by_unit, unit) > 0
		await _apply_turn_start_status_effects(unit)
		if not is_instance_valid(unit) or not unit.is_alive:
			_begin_next_turn()
			return
		if stunned_on_turn_start:
			unit.show_status_text(GameText.text("battle.status.stun", "Stun"), Color(1.0, 0.93, 0.52, 1.0))
			turn_index += 1
			_begin_next_turn()
			return
	_turn_entry_ap_by_unit[unit_id] = unit.current_ap

	if unit.data.team == 0:
		if battle_camera and battle_camera.has_method("start_follow_unit"):
			battle_camera.start_follow_unit(unit, true)
		selected_unit = unit
		unit.set_selected(true)
		unit.show_action_indicator()
		EventBus.unit_selected.emit(unit)
		EventBus.turn_started.emit(unit)
		_enter_player_command_phase()
	else:
		_enter_state(BattleState.ENEMY_TURN)
		unit.show_action_indicator()
		EventBus.turn_started.emit(unit)
		_run_enemy_ai(unit)

# ── 前進至下一個行動者 ────────────────────────────────────────
func advance_turn() -> void:
	if state == BattleState.BATTLE_END:
		return
	if selected_unit and is_instance_valid(selected_unit):
		selected_unit.set_selected(false)
		selected_unit.set_turn_done()
		selected_unit.hide_action_indicator()
	selected_unit = null
	EventBus.unit_deselected.emit()
	EventBus.tile_highlight_cleared.emit()
	turn_index += 1
	_begin_next_turn()

# ═══════════════════════════════════════════════════════════════
#  玩家行動 API（由 UI 呼叫）
# ═══════════════════════════════════════════════════════════════

## 玩家按下「移動」按鈕
func request_move() -> void:
	if state != BattleState.PLAYER_TURN:
		return
	_enter_player_command_phase()

## 玩家按下「攻擊」按鈕
func request_attack() -> void:
	if state != BattleState.PLAYER_TURN:
		return
	_enter_player_command_phase()

## 玩家選擇使用技能
func request_skill(skill) -> void:
	if state != BattleState.PLAYER_TURN:
		return
	if selected_unit.current_ap < skill.ap_cost:
		return
	if selected_unit.has_method("is_skill_on_cooldown") and selected_unit.is_skill_on_cooldown(skill):
		return
	pending_skill = skill
	pending_teleport_unit = null
	teleport_selecting_destination = false
	if _is_teleport_skill(skill):
		_targetable_cells = _get_teleportable_unit_cells(selected_unit, skill)
	else:
		_targetable_cells = _get_skill_targetable_cells(selected_unit, skill)
	_refresh_skill_preview(Vector2i(-9999, -9999))
	_enter_state(BattleState.SELECT_SKILL)

## 玩家按下「結束回合」按鈕
func request_end_turn() -> void:
	if selected_unit == null or not is_instance_valid(selected_unit):
		return
	if selected_unit.data.team != 0:
		return
	if state in [BattleState.IDLE, BattleState.ROUND_START, BattleState.ANIMATING, BattleState.ENEMY_TURN, BattleState.BATTLE_END]:
		return
	if state in [BattleState.SELECT_MOVE, BattleState.SELECT_ATTACK, BattleState.SELECT_SKILL]:
		_cancel_selection()
	advance_turn()

## 玩家按下「推遲行動」按鈕
## 將當前角色移到本大回合行動序列最後，不觸發二次回合開始效果
func request_delay_action() -> void:
	if selected_unit == null or not is_instance_valid(selected_unit):
		return
	if selected_unit.data.team != 0:
		return
	var unit_id = selected_unit.get_instance_id()
	if not _turn_entry_ap_by_unit.has(unit_id):
		return
	if selected_unit.current_ap < int(_turn_entry_ap_by_unit[unit_id]):
		return
	if state in [BattleState.IDLE, BattleState.ROUND_START, BattleState.ANIMATING, BattleState.ENEMY_TURN, BattleState.BATTLE_END]:
		return
	if state in [BattleState.SELECT_MOVE, BattleState.SELECT_ATTACK, BattleState.SELECT_SKILL]:
		_cancel_selection()
	if _round_delayed_units.has(unit_id):
		return
	if turn_index < 0 or turn_index >= turn_order.size():
		return
	if turn_order.size() <= 1 or turn_index == turn_order.size() - 1:
		return

	var unit = selected_unit
	turn_order.remove_at(turn_index)
	turn_order.append(unit)
	_round_delayed_units[unit_id] = true

	if selected_unit and is_instance_valid(selected_unit):
		selected_unit.set_selected(false)
	selected_unit = null
	EventBus.unit_deselected.emit()
	EventBus.tile_highlight_cleared.emit()

	_begin_next_turn()

## Debug: 強制結束戰鬥並發出既有 battle_ended 事件流程。
func force_end_battle(winner: String) -> void:
	if state == BattleState.BATTLE_END:
		return
	var normalized := winner.strip_edges().to_lower()
	if normalized != "player" and normalized != "enemy":
		return
	_enter_state(BattleState.BATTLE_END)
	if selected_unit and is_instance_valid(selected_unit):
		selected_unit.set_selected(false)
		selected_unit.hide_action_indicator()
	selected_unit = null
	pending_skill = null
	pending_teleport_unit = null
	teleport_selecting_destination = false
	EventBus.unit_deselected.emit()
	EventBus.tile_highlight_cleared.emit()
	if battle_camera and battle_camera.has_method("stop_follow"):
		battle_camera.stop_follow()
	EventBus.battle_ended.emit(normalized)

func can_request_delay_action(unit) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	if selected_unit != unit:
		return false
	if unit.data.team != 0:
		return false
	var unit_id = unit.get_instance_id()
	if not _turn_entry_ap_by_unit.has(unit_id):
		return false
	if unit.current_ap < int(_turn_entry_ap_by_unit[unit_id]):
		return false
	if state in [BattleState.IDLE, BattleState.ROUND_START, BattleState.ANIMATING, BattleState.ENEMY_TURN, BattleState.BATTLE_END]:
		return false
	if turn_index < 0 or turn_index >= turn_order.size():
		return false
	if turn_order.size() <= 1 or turn_index == turn_order.size() - 1:
		return false
	return not _round_delayed_units.has(unit_id)

# ═══════════════════════════════════════════════════════════════
#  格子點擊處理
# ═══════════════════════════════════════════════════════════════

func _on_cell_clicked(cell: Vector2i) -> void:
	match state:
		BattleState.SELECT_MOVE:
			_handle_move_select(cell)
		BattleState.SELECT_ATTACK:
			_handle_attack_select(cell)
		BattleState.SELECT_SKILL:
			_handle_skill_select(cell)
		BattleState.PLAYER_TURN:
			_handle_player_turn_click(cell)

func _enter_player_command_phase() -> void:
	pending_skill = null
	pending_teleport_unit = null
	teleport_selecting_destination = false
	_enter_state(BattleState.PLAYER_TURN)
	_refresh_player_command_preview()

func _refresh_player_command_preview() -> void:
	_reachable_tiered = {}
	_reachable_cells.clear()
	_targetable_cells.clear()
	_cached_unreachable_cells.clear()
	_cached_basic_attack_range_cells.clear()
	_cached_attackable_enemy_cells.clear()
	_cached_attackable_enemy_cell_set.clear()
	_hover_preview_mode = "none"
	_hover_preview_target_unit_id = 0
	EventBus.tile_highlight_cleared.emit()
	if selected_unit == null or not is_instance_valid(selected_unit):
		return
	if selected_unit.data == null or selected_unit.data.team != 0:
		return
	_reachable_tiered = _build_reachable_tiered_for_selected_unit()
	_reachable_cells.assign(_reachable_tiered.keys())
	if not _reachable_tiered.is_empty():
		for x in range(iso_grid.map_width):
			for y in range(iso_grid.map_height):
				var cell := Vector2i(x, y)
				if not _reachable_tiered.has(cell):
					_cached_unreachable_cells.append(cell)
	_cached_basic_attack_range_cells = _get_basic_attack_range_cells_from_unit(selected_unit)
	_cached_attackable_enemy_cells = _build_attackable_enemy_cells_fast()
	for enemy_cell in _cached_attackable_enemy_cells:
		_cached_attackable_enemy_cell_set[enemy_cell] = true
	_show_move_preview_from_cache()

func _build_reachable_tiered_for_selected_unit() -> Dictionary:
	if selected_unit == null or not is_instance_valid(selected_unit):
		return {}
	var tiered: Dictionary = iso_grid.get_reachable_tiered(
		selected_unit.grid_pos,
		selected_unit.movement_buffer,
		selected_unit.data.move_rate,
		selected_unit.current_ap,
		selected_unit,
		true
	)
	var filtered_tiered: Dictionary = {}
	for cell in tiered.keys():
		var path = iso_grid.find_path(selected_unit.grid_pos, cell, selected_unit, true)
		if not path.is_empty():
			filtered_tiered[cell] = tiered[cell]
	return filtered_tiered

func _handle_player_turn_click(cell: Vector2i) -> void:
	if selected_unit == null or not is_instance_valid(selected_unit) or selected_unit.data == null:
		return
	var clicked_unit = iso_grid.get_unit_on_cell(cell)
	if clicked_unit != null and clicked_unit != selected_unit and clicked_unit.data != null and clicked_unit.data.team != selected_unit.data.team:
		_handle_player_basic_attack_click(clicked_unit)
		return
	if cell in _reachable_cells:
		_handle_player_move_click(cell)

func _handle_player_move_click(cell: Vector2i) -> void:
	var path = iso_grid.find_path(selected_unit.grid_pos, cell, selected_unit, true)
	if path.is_empty():
		return
	_enter_state(BattleState.ANIMATING)
	EventBus.tile_highlight_cleared.emit()
	await _move_unit_with_surface_checks(selected_unit, path)
	if not is_instance_valid(selected_unit) or not selected_unit.is_alive:
		if state != BattleState.BATTLE_END:
			_begin_next_turn()
		return
	if state != BattleState.BATTLE_END:
		_enter_player_command_phase()

func _handle_player_basic_attack_click(target) -> void:
	var plan := _get_basic_attack_plan(selected_unit, target)
	if not bool(plan.get("is_valid", false)):
		return
	_enter_state(BattleState.ANIMATING)
	EventBus.tile_highlight_cleared.emit()
	var move_path: Array = plan.get("move_path", [])
	if not move_path.is_empty():
		await _move_unit_with_surface_checks(selected_unit, move_path)
	if not is_instance_valid(selected_unit) or not selected_unit.is_alive:
		if state != BattleState.BATTLE_END:
			_begin_next_turn()
		return
	if target == null or not is_instance_valid(target) or not target.is_alive:
		if state != BattleState.BATTLE_END:
			_enter_player_command_phase()
		return
	if selected_unit.current_ap < 1:
		if state != BattleState.BATTLE_END:
			_enter_player_command_phase()
		return
	if not _can_basic_attack_target_from_cell(selected_unit, selected_unit.grid_pos, target.grid_pos):
		if state != BattleState.BATTLE_END:
			_enter_player_command_phase()
		return
	await _execute_basic_attack(selected_unit, target)
	if state == BattleState.BATTLE_END:
		return
	var target_cell := Vector2i(-9999, -9999)
	var keep_attack_preview: bool = is_instance_valid(target) and target.is_alive
	if keep_attack_preview:
		target_cell = target.grid_pos
	_enter_player_command_phase()
	if keep_attack_preview:
		_sync_player_turn_cursor(target_cell)

func _get_basic_attack_plan(attacker, target) -> Dictionary:
	var plan := {
		"is_valid": false,
		"move_path": [],
		"move_ap_cost": 0,
		"total_ap_cost": 0,
	}
	if attacker == null or not is_instance_valid(attacker) or attacker.data == null:
		return plan
	if target == null or not is_instance_valid(target) or not target.is_alive or target.data == null:
		return plan
	if attacker.current_ap < 1 or attacker.data.team == target.data.team:
		return plan
	if _can_basic_attack_target_from_cell(attacker, attacker.grid_pos, target.grid_pos):
		plan["is_valid"] = true
		plan["total_ap_cost"] = 1
		return plan

	var best_total_ap := 2147483647
	var best_move_ap := 2147483647
	var best_path_len := 2147483647
	var best_path: Array = []
	for goal in _get_basic_attack_goal_cells(attacker, target):
		var path = iso_grid.find_path(attacker.grid_pos, goal, attacker, true)
		if goal != attacker.grid_pos and path.is_empty():
			continue
		var move_ap_cost := _get_path_move_ap_cost(attacker, path)
		var total_ap_cost := move_ap_cost + 1
		if total_ap_cost > attacker.current_ap:
			continue
		var path_len: int = path.size()
		if total_ap_cost < best_total_ap \
		or (total_ap_cost == best_total_ap and move_ap_cost < best_move_ap) \
		or (total_ap_cost == best_total_ap and move_ap_cost == best_move_ap and path_len < best_path_len):
			best_total_ap = total_ap_cost
			best_move_ap = move_ap_cost
			best_path_len = path_len
			best_path = path

	if best_total_ap == 2147483647:
		return plan
	plan["is_valid"] = true
	plan["move_path"] = best_path
	plan["move_ap_cost"] = best_move_ap
	plan["total_ap_cost"] = best_total_ap
	return plan

func _get_basic_attack_goal_cells(attacker, target) -> Array[Vector2i]:
	var goals: Array[Vector2i] = []
	if iso_grid == null or target == null or not is_instance_valid(target):
		return goals
	for x in range(iso_grid.map_width):
		for y in range(iso_grid.map_height):
			var cell := Vector2i(x, y)
			if cell == target.grid_pos:
				continue
			if iso_grid.is_obstacle_cell(cell):
				continue
			var occupant = iso_grid.get_unit_on_cell(cell)
			if occupant != null and occupant != attacker:
				continue
			if not _can_basic_attack_target_from_cell(attacker, cell, target.grid_pos):
				continue
			goals.append(cell)
	return goals

func _can_basic_attack_target_from_cell(attacker, from_cell: Vector2i, target_cell: Vector2i) -> bool:
	if not _is_in_basic_attack_range_from_cell(attacker, from_cell, target_cell):
		return false
	if not _has_basic_attack_line_of_sight(attacker, from_cell, target_cell):
		return false
	return true

func _has_basic_attack_line_of_sight(attacker, from_cell: Vector2i, target_cell: Vector2i) -> bool:
	if not _is_linear_trajectory_basic_attack(attacker):
		return true
	if _is_ranged_basic_attack(attacker):
		return iso_grid.has_ranged_target_line_of_sight(from_cell, target_cell)
	# 近戰普攻不受蒸氣雲目標格封鎖，只檢查路徑中間阻擋。
	return iso_grid.has_linear_trajectory_line_of_sight(from_cell, target_cell)

func _get_path_move_ap_cost(unit, path: Array) -> int:
	if unit == null or not is_instance_valid(unit) or unit.data == null:
		return 2147483647
	var buffer_cost := 0
	var prev_cell: Vector2i = unit.grid_pos
	for step_variant in path:
		var step: Vector2i = step_variant
		buffer_cost += iso_grid.get_step_buffer_cost(prev_cell, step)
		prev_cell = step
	if buffer_cost <= unit.movement_buffer:
		return 0
	var shortfall: int = buffer_cost - unit.movement_buffer
	var move_rate: int = maxi(1, int(unit.data.move_rate))
	return (shortfall + move_rate - 1) / move_rate

func _is_actionable_basic_attack_target(target) -> bool:
	var plan := _get_basic_attack_plan(selected_unit, target)
	return bool(plan.get("is_valid", false))

func _execute_basic_attack(attacker, target) -> void:
	attacker.spend_ap(1)
	if _is_linear_trajectory_basic_attack(attacker):
		await _play_projectile(iso_grid.cell_to_world(attacker.grid_pos), iso_grid.cell_to_world(target.grid_pos), Color(0.96, 0.92, 0.78, 1.0), 850.0)
	var damage = attacker.data.get_effective_attack()
	await _apply_combat_damage(attacker, target, damage)
	await get_tree().create_timer(0.3).timeout

func _handle_move_select(cell: Vector2i) -> void:
	if not cell in _reachable_cells:
		# 點擊無效格子 = 取消
		_cancel_selection()
		return
	if iso_grid.get_unit_on_cell(cell) != null and iso_grid.get_unit_on_cell(cell) != selected_unit:
		_cancel_selection()
		return
	var path = iso_grid.find_path(selected_unit.grid_pos, cell, selected_unit, true)
	if path.is_empty():
		_cancel_selection()
		return
	_enter_state(BattleState.ANIMATING)
	EventBus.tile_highlight_cleared.emit()
	await _move_unit_with_surface_checks(selected_unit, path)
	if not is_instance_valid(selected_unit) or not selected_unit.is_alive:
		if state != BattleState.BATTLE_END:
			_begin_next_turn()
		return
	_enter_player_command_phase()

func _handle_attack_select(cell: Vector2i) -> void:
	if not cell in _targetable_cells:
		_cancel_selection()
		return
	var target = iso_grid.get_unit_on_cell(cell)
	if target == null or target.data.team == selected_unit.data.team:
		_cancel_selection()
		return
	if not _has_basic_attack_line_of_sight(selected_unit, selected_unit.grid_pos, cell):
		_cancel_selection()
		return
	_enter_state(BattleState.ANIMATING)
	EventBus.tile_highlight_cleared.emit()
	await _execute_basic_attack(selected_unit, target)
	if state != BattleState.BATTLE_END:
		_enter_player_command_phase()

func _handle_skill_select(cell: Vector2i) -> void:
	if not cell in _targetable_cells or pending_skill == null:
		_cancel_selection()
		return

	if _is_teleport_skill(pending_skill):
		if not teleport_selecting_destination:
			var picked = iso_grid.get_unit_on_cell(cell)
			if picked == null or not is_instance_valid(picked) or not picked.is_alive:
				_cancel_selection()
				return
			pending_teleport_unit = picked
			teleport_selecting_destination = true
			_targetable_cells = _get_teleport_destination_cells(selected_unit, pending_skill, pending_teleport_unit)
			_refresh_skill_preview(Vector2i(-9999, -9999))
			return

		if iso_grid.get_unit_on_cell(cell) != null:
			_cancel_selection()
			return
		if pending_teleport_unit == null or not is_instance_valid(pending_teleport_unit) or not pending_teleport_unit.is_alive:
			_cancel_selection()
			return
		_enter_state(BattleState.ANIMATING)
		EventBus.tile_highlight_cleared.emit()
		selected_unit.spend_ap(pending_skill.ap_cost)
		await _execute_teleport_skill(selected_unit, pending_skill, pending_teleport_unit, cell)
		if selected_unit.has_method("put_skill_on_cooldown"):
			selected_unit.put_skill_on_cooldown(pending_skill)
			EventBus.unit_ap_changed.emit(selected_unit, selected_unit.current_ap, selected_unit.current_ap)
		pending_teleport_unit = null
		teleport_selecting_destination = false
		pending_skill = null
		if state != BattleState.BATTLE_END:
			_enter_player_command_phase()
		return

	var target = iso_grid.get_unit_on_cell(cell)
	if pending_skill.effect_pattern == SkillData.EffectPattern.SINGLE:
		if target == null:
			if not pending_skill.can_target_empty_cell:
				_cancel_selection()
				return
		else:
			var same_team: bool = target.data.team == selected_unit.data.team
			match pending_skill.target_type:
				SkillData.TargetType.SINGLE_ENEMY:
					if same_team:
						_cancel_selection()
						return
				SkillData.TargetType.SINGLE_ALLY:
					if not same_team:
						_cancel_selection()
						return
				SkillData.TargetType.SELF:
					if target != selected_unit:
						_cancel_selection()
						return
	
	_enter_state(BattleState.ANIMATING)
	EventBus.tile_highlight_cleared.emit()
	selected_unit.spend_ap(pending_skill.ap_cost)
	await _execute_skill(selected_unit, pending_skill, cell)
	if selected_unit.has_method("put_skill_on_cooldown"):
		selected_unit.put_skill_on_cooldown(pending_skill)
		EventBus.unit_ap_changed.emit(selected_unit, selected_unit.current_ap, selected_unit.current_ap)
	pending_skill = null
	if state != BattleState.BATTLE_END:
		_enter_player_command_phase()

# ═══════════════════════════════════════════════════════════════
#  技能執行
# ═══════════════════════════════════════════════════════════════

func _execute_skill(caster, skill, target_cell: Vector2i) -> void:
	if _is_skill_key(skill, SKILL_WARRIOR_07_PHALANX_EXCHANGE):
		await _execute_warrior_phalanx_exchange(caster, skill, target_cell)
		return
	if _is_skill_key(skill, SKILL_WARRIOR_08_SEISMIC_GUARD):
		_apply_status_rounds(_counter_rounds_by_unit, caster, 1)
		caster.show_status_text(GameText.text("battle.status.counter", "Counter"), Color(1.0, 0.95, 0.55, 1.0))

	var affected_cells: Array = _get_skill_affected_cells(caster, skill, target_cell)

	if skill.skill_name_key == "skill.mage_00_fireball.name":
		await _play_projectile(
			iso_grid.cell_to_world(caster.grid_pos),
			iso_grid.cell_to_world(target_cell),
			Color(1.0, 0.5, 0.2, 1.0),
			650.0
		)

	# 火球術特殊邏輯：先處理所有相連油汙區塊的轉化（再處理敵人傷害）
	var oil_blocks_processed: Dictionary = {}  # 已處理的油汙連通塊（避免重複）
	var steam_changed := false
	if skill.damage_type == SkillData.DamageType.FIRE:
		for cell in affected_cells:
			var current_surface_id = iso_grid.get_cell_surface_id(cell)
			# 對 AoE 內的油汙施放特殊轉換：找出所有相連油汙並轉為火海
			if current_surface_id == "oil" and not oil_blocks_processed.has(cell):
				var connected_oils = await _ignite_connected_oils(cell, caster)
				# 標記此區塊為已處理（避免同一油汙塊重複轉化）
				for oil_cell in connected_oils:
					oil_blocks_processed[oil_cell] = true
			elif current_surface_id == "water" or current_surface_id == "electrified_water":
				iso_grid.set_cell_surface(cell, "steam")
				steam_changed = true
		if not oil_blocks_processed.is_empty() or steam_changed:
			iso_grid.draw_base_map()  # 刷新渲染

	if skill.skill_name_key == "skill.mage_00_thunder_lance.name":
		var electrified_any = _electrify_connected_waters(affected_cells)
		if electrified_any:
			iso_grid.draw_base_map()

	# 處理敵人傷害與其他地表效果
	for cell in affected_cells:
		var target = iso_grid.get_unit_on_cell(cell)
		if target == null:
			# 火球術的油汙轉化已在前置處理完成，不對任何空地額外施加地表效果
			# 其他技能若有 surface_effect，才對空地施加
			if skill.damage_type != SkillData.DamageType.FIRE and not skill.surface_effect.is_empty():
				_apply_surface_effect(skill, cell)
			continue

		if skill.damage_type == SkillData.DamageType.HEAL:
			# 治療：只對友方生效
			if target.data.team == caster.data.team:
				var heal_amt = int(skill.base_damage + caster.data.get_effective_attack() * skill.damage_multiplier)
				target.heal(heal_amt)
				if _is_skill_key(skill, SKILL_WARRIOR_02_BULWARK_STEP):
					_apply_status_rounds(_guard_rounds_by_unit, target, 1)
					target.show_status_text(GameText.text("battle.status.guard", "Guard"), Color(0.62, 0.87, 1.0, 1.0))
					if _can_displace_target(target):
						await _apply_knockback(target, caster.grid_pos, -1)
		else:
			# 攻擊：只對敵方生效
			if target.data.team != caster.data.team:
				if _is_skill_key(skill, SKILL_WARRIOR_06_WALL_SENTENCE) and not _is_unit_adjacent_to_wall(target.grid_pos):
					continue
				var dmg = int(skill.base_damage + caster.data.get_effective_attack() * skill.damage_multiplier)
				var hit_result: Dictionary = await _apply_combat_damage(caster, target, dmg, skill.knockback_force != 0)
				var displaced_target = hit_result.get("final_target", target)
				if skill.skill_name_key == "skill.mage_00_rainstorm.name" and target.has_method("apply_wet"):
					target.apply_wet(3)
				_apply_warrior_on_hit_status(caster, skill, displaced_target)
				# 擊退效果
				if skill.knockback_force != 0 and is_instance_valid(displaced_target) and _can_displace_target(displaced_target):
					await _apply_knockback(displaced_target, caster.grid_pos, skill.knockback_force)
			
			# 擊中單位後的地表效果
			if not skill.surface_effect_when_hit.is_empty():
				_apply_surface_effect(skill, cell, skill.surface_effect_when_hit)

	EventBus.unit_used_skill.emit(caster, skill.skill_name_key, affected_cells)
	await get_tree().create_timer(0.2).timeout

func _execute_warrior_phalanx_exchange(caster, skill, target_cell: Vector2i) -> void:
	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return
	var target = iso_grid.get_unit_on_cell(target_cell)
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if target.data.team != caster.data.team:
		return
	if target == caster:
		return

	var caster_cell = caster.grid_pos
	var ally_cell = target.grid_pos
	iso_grid.set_unit_on_cell(caster_cell, target)
	iso_grid.set_unit_on_cell(ally_cell, caster)
	await target.move_to_cell(caster_cell, iso_grid.cell_to_world(caster_cell), iso_grid.get_cell_height(caster_cell))
	await caster.move_to_cell(ally_cell, iso_grid.cell_to_world(ally_cell), iso_grid.get_cell_height(ally_cell))
	_damage_transfer_target_by_guardian[caster.get_instance_id()] = target.get_instance_id()
	_apply_status_rounds(_damage_transfer_rounds_by_guardian, caster, 1)
	target.show_status_text(GameText.text("battle.status.link", "Linked"), Color(0.75, 0.92, 1.0, 1.0))
	EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [target_cell])
	await get_tree().create_timer(0.2).timeout

func _electrify_connected_waters(cells: Array) -> bool:
	var processed: Dictionary = {}
	var changed_any := false
	for cell in cells:
		if processed.has(cell):
			continue
		if iso_grid.get_cell_surface_id(cell) != "water":
			continue

		var connected_waters = iso_grid.find_connected_surfaces(cell, "water")
		if connected_waters.is_empty():
			continue

		for water_cell in connected_waters:
			processed[water_cell] = true
		iso_grid.convert_surfaces(connected_waters, "water", "electrified_water")
		changed_any = true

	return changed_any

func _execute_teleport_skill(caster, skill, target_unit, destination_cell: Vector2i) -> void:
	if target_unit == null or not is_instance_valid(target_unit) or not target_unit.is_alive:
		return
	var from_cell: Vector2i = target_unit.grid_pos
	if not iso_grid.is_valid_cell(destination_cell):
		return
	if iso_grid.get_unit_on_cell(destination_cell) != null:
		return

	iso_grid.set_unit_on_cell(from_cell, null)
	iso_grid.set_unit_on_cell(destination_cell, target_unit)
	await target_unit.move_to_cell(destination_cell, iso_grid.cell_to_world(destination_cell), iso_grid.get_cell_height(destination_cell))
	EventBus.unit_used_skill.emit(caster, skill.skill_name_key, [destination_cell])
	await get_tree().create_timer(0.2).timeout

func _get_skill_targetable_cells(caster, skill) -> Array:
	# Default rule: skills use 8-direction range.
	# Explicit exception: front-sweep keeps orthogonal targeting for design intent.
	var base_range = skill.range
	var query_range = base_range
	if _is_ranged_skill(skill):
		query_range += _get_max_downhill_range_bonus(caster.grid_pos)
	var cells: Array = []
	if skill.effect_pattern == SkillData.EffectPattern.FRONT_SWEEP_3:
		cells = iso_grid.get_cells_in_range(caster.grid_pos, query_range)
	else:
		cells = iso_grid.get_cells_in_range_8(caster.grid_pos, query_range)

	if _is_ranged_skill(skill):
		cells = cells.filter(func(cell):
			return _is_in_effective_range_with_high_ground_bonus(caster.grid_pos, cell, base_range)
		)
		cells = cells.filter(func(cell):
			return _has_skill_target_line_of_sight(caster, skill, cell)
		)
	else:
		cells = cells.filter(func(cell):
			return _can_melee_target_from_cell(caster.grid_pos, cell)
		)

	if _uses_linear_trajectory_skill(skill):
		cells = cells.filter(func(cell):
			# 可對地施放技能允許以蒸氣雲地格為目標；其他技能維持蒸氣雲目標格封鎖。
			return _has_skill_target_line_of_sight(caster, skill, cell)
		)

	return cells

func _uses_linear_trajectory_skill(skill) -> bool:
	if skill == null:
		return false
	return skill.trajectory_type == SkillData.TrajectoryType.LINEAR

func _has_skill_target_line_of_sight(caster, skill, target_cell: Vector2i) -> bool:
	if caster == null or skill == null:
		return false
	if skill.can_target_empty_cell:
		# 對地施放：允許直接指定蒸氣雲地格，但中途阻擋依舊生效。
		return iso_grid.has_linear_trajectory_line_of_sight(caster.grid_pos, target_cell)
	return iso_grid.has_ranged_target_line_of_sight(caster.grid_pos, target_cell)

func _is_teleport_skill(skill) -> bool:
	return skill != null and skill.skill_name_key == "skill.mage_00_teleport.name"

func _get_teleportable_unit_cells(caster, skill) -> Array:
	var cells: Array = []
	for unit in all_units:
		if unit == null or not is_instance_valid(unit) or not unit.is_alive:
			continue
		if _chebyshev(caster.grid_pos, unit.grid_pos) <= skill.range:
			cells.append(unit.grid_pos)
	return cells

func _get_teleport_destination_cells(caster, skill, target_unit) -> Array:
	var cells = iso_grid.get_cells_in_range_8(caster.grid_pos, skill.range, 0)
	var out: Array = []
	for cell in cells:
		var occupant = iso_grid.get_unit_on_cell(cell)
		if occupant == null:
			out.append(cell)
	return out

func _get_skill_affected_cells(caster, skill, target_cell: Vector2i) -> Array:
	if skill.target_type == SkillData.TargetType.LINE:
		return _get_line_skill_cells(caster.grid_pos, target_cell, skill.range)
	if skill.effect_pattern == SkillData.EffectPattern.FRONT_SWEEP_3:
		return _get_front_sweep_cells(caster.grid_pos, target_cell)
	if skill.skill_name_key == "skill.mage_00_rainstorm.name":
		return iso_grid.get_cells_in_range_8(target_cell, skill.area_radius, 0)
	if skill.area_radius > 0:
		return iso_grid.get_cells_in_range_8(target_cell, skill.area_radius, 0)
	return [target_cell]

func _get_line_skill_cells(origin_cell: Vector2i, target_cell: Vector2i, max_range: int) -> Array:
	var direction = Vector2i(
		sign(target_cell.x - origin_cell.x),
		sign(target_cell.y - origin_cell.y)
	)
	if direction == Vector2i.ZERO:
		return []

	var end_cell = origin_cell + direction * max_range
	var line_cells: Array = iso_grid.get_line_cells(origin_cell, end_cell)
	if line_cells.is_empty():
		return []

	line_cells.remove_at(0)  # 移除施法者所在格
	return line_cells

func _get_front_sweep_cells(origin_cell: Vector2i, target_cell: Vector2i) -> Array:
	var direction = Vector2i(
		sign(target_cell.x - origin_cell.x),
		sign(target_cell.y - origin_cell.y)
	)
	if direction == Vector2i.ZERO:
		return []

	var origin_height = iso_grid.get_cell_height(origin_cell)
	var front_cell = origin_cell + direction
	var perpendicular = Vector2i(direction.y, -direction.x)
	var cells: Array = []
	for offset in [-1, 0, 1]:
		var sweep_cell = front_cell + perpendicular * offset
		if not iso_grid.is_valid_cell(sweep_cell):
			continue
		var can_hit: bool = iso_grid.get_cell_height(sweep_cell) <= origin_height
		if not can_hit:
			can_hit = _can_melee_target_from_cell(origin_cell, sweep_cell)
		if can_hit and not cells.has(sweep_cell):
			cells.append(sweep_cell)
	return cells

func _refresh_skill_preview(hovered_cell: Vector2i) -> void:
	EventBus.tile_highlight_cleared.emit()
	if pending_skill == null:
		return
	if _is_teleport_skill(pending_skill):
		if teleport_selecting_destination:
			if not _targetable_cells.is_empty():
				EventBus.tile_highlight_requested.emit(_targetable_cells, "skill")
			if pending_teleport_unit != null and is_instance_valid(pending_teleport_unit):
				EventBus.tile_highlight_requested.emit([pending_teleport_unit.grid_pos], "select")
			if hovered_cell in _targetable_cells:
				EventBus.tile_highlight_requested.emit([hovered_cell], "select")
		else:
			var teleport_range_cells = iso_grid.get_cells_in_range_8(selected_unit.grid_pos, pending_skill.range, 0)
			if not teleport_range_cells.is_empty():
				EventBus.tile_highlight_requested.emit(teleport_range_cells, "skill")
			if not _targetable_cells.is_empty():
				EventBus.tile_highlight_requested.emit(_targetable_cells, "select")
			if hovered_cell in _targetable_cells:
				EventBus.tile_highlight_requested.emit([hovered_cell], "select")
		return
	if _targetable_cells.is_empty():
		return
	EventBus.tile_highlight_requested.emit(_targetable_cells, "skill")
	if hovered_cell in _targetable_cells:
		var preview_cells = _get_skill_affected_cells(selected_unit, pending_skill, hovered_cell)
		if not preview_cells.is_empty():
			EventBus.tile_highlight_requested.emit(preview_cells, "select")

## 應用地表轉換效果（火球術接觸油汙才觸發，其他技能直接設定地表）
func _apply_surface_effect(skill, cell: Vector2i, override_surface: String = "") -> void:
	var target_surface = override_surface if not override_surface.is_empty() else skill.surface_effect
	if target_surface.is_empty():
		return  # 技能無地表效果

	var current_surface_id = iso_grid.get_cell_surface_id(cell)
	var reacted_surface = _resolve_surface_reaction(current_surface_id, target_surface)
	if not reacted_surface.is_empty():
		iso_grid.set_cell_surface(cell, reacted_surface)
		iso_grid.draw_base_map()
		return

	# 火球術：只對油汙有反應，非油汙格子完全不受影響
	if skill.damage_type == SkillData.DamageType.FIRE:
		if current_surface_id == "oil":
			await _ignite_connected_oils(cell)
			iso_grid.draw_base_map()
		elif current_surface_id == "water" or current_surface_id == "electrified_water":
			iso_grid.set_cell_surface(cell, "steam")
			iso_grid.draw_base_map()
		# 非油汙/非水域：直接返回，不做任何地表轉換
		return

	# 其他技能：直接設定目標地表
	iso_grid.set_cell_surface(cell, target_surface)
	iso_grid.draw_base_map()

func _resolve_surface_reaction(current_surface_id: String, incoming_surface_id: String) -> String:
	if incoming_surface_id == "":
		return ""

	var current_is_water = current_surface_id == "water" or current_surface_id == "electrified_water"
	var incoming_is_water = incoming_surface_id == "water" or incoming_surface_id == "electrified_water"
	if (current_surface_id == "fire" and incoming_is_water) or (incoming_surface_id == "fire" and current_is_water):
		return "steam"

	return ""

func _ignite_connected_oils(origin_cell: Vector2i, caster = null) -> Array:
	var connected_oils = iso_grid.find_connected_surfaces(origin_cell, "oil")
	if connected_oils.is_empty():
		return []

	# 油汙遇火：對油汙格上的單位造成一次爆炸傷害
	var explosion_surface = iso_grid.get_surface_data("explosion")
	var explosion_damage = 0
	var explosion_damage_color = Color(1.0, 0.63, 0.2, 1.0)
	if explosion_surface != null:
		explosion_damage = maxi(0, explosion_surface.step_damage)
		explosion_damage_color = Color(explosion_surface.tint.r, explosion_surface.tint.g, explosion_surface.tint.b, 1.0)

	if explosion_damage > 0:
		for oil_cell in connected_oils:
			var unit = iso_grid.get_unit_on_cell(oil_cell)
			if unit != null and is_instance_valid(unit) and unit.is_alive:
				await _apply_combat_damage(caster, unit, explosion_damage, false, explosion_damage_color)

	# 短暫爆炸視覺後轉為火海
	iso_grid.convert_surfaces(connected_oils, "oil", "explosion")
	await get_tree().create_timer(0.3).timeout
	iso_grid.convert_surfaces(connected_oils, "explosion", "fire")
	return connected_oils

## 擊退：沿施法者→目標方向推移 knockback_force 格
func _apply_knockback(target, source_cell: Vector2i, force: int) -> void:
	if not is_instance_valid(target) or not _can_displace_target(target):
		return
	if iso_grid.is_displacement_blocked(target.grid_pos):
		return

	var direction = Vector2i(
		sign(target.grid_pos.x - source_cell.x),
		sign(target.grid_pos.y - source_cell.y)
	)
	if direction == Vector2i.ZERO:
		target.resolve_pending_death()
		return

	var steps_remaining = abs(force)
	var forward = sign(force)  # 1=推遠, -1=拉近
	var push_dir = direction * forward
	var current = target.grid_pos
	var allow_oil_slide: bool = force > 0

	while true:
		if not is_instance_valid(target) or not _can_displace_target(target):
			break

		# 拉近不觸發油汙滑行；僅推遠在油汙上可持續滑行。
		if steps_remaining <= 0 and not (allow_oil_slide and iso_grid.get_cell_surface_id(current) == "oil"):
			break

		var desired_next = current + push_dir
		var next = desired_next
		if not iso_grid.can_traverse(current, next, target):
			next = _resolve_displacement_fallback_cell(current, desired_next, source_cell, target, force)
		if next == Vector2i(-9999, -9999):
			# 撞牆：額外 5 點碰撞傷害
			if target.current_hp > 0:
				target.take_damage(5, true)
			break

		iso_grid.set_unit_on_cell(current, null)
		iso_grid.set_unit_on_cell(next, target)
		current = next
		await target.move_to_cell(current, iso_grid.cell_to_world(current), iso_grid.get_cell_height(current))
		await _apply_surface_on_enter_effects(target, false)
		if not is_instance_valid(target) or not target.is_alive:
			break

		if steps_remaining > 0:
			steps_remaining -= 1

	if is_instance_valid(target):
		target.resolve_pending_death()

# ═══════════════════════════════════════════════════════════════
#  AI（簡易：移近 + 攻擊）
# ═══════════════════════════════════════════════════════════════

func _run_enemy_ai(unit) -> void:
	_enter_state(BattleState.ANIMATING)
	if battle_camera and battle_camera.has_method("start_follow_unit"):
		battle_camera.start_follow_unit(unit, true)
	await get_tree().create_timer(0.5).timeout  # 敵方思考延遲（視覺反饋）

	var decisions_taken: int = 0
	while decisions_taken < 2 and is_instance_valid(unit) and unit.is_alive and unit.current_ap > 0:
		var nearest = _get_nearest_player_unit(unit)
		if nearest == null:
			break

		if await _enemy_try_basic_attack(unit, nearest):
			decisions_taken += 1
			continue

		if await _enemy_move_toward_target(unit, nearest):
			decisions_taken += 1
			if not is_instance_valid(unit) or not unit.is_alive:
				await get_tree().create_timer(0.1).timeout
				if battle_camera and battle_camera.has_method("stop_follow"):
					battle_camera.stop_follow()
				if state != BattleState.BATTLE_END:
					_begin_next_turn()
				return
			continue

		break

	await get_tree().create_timer(0.3).timeout
	if battle_camera and battle_camera.has_method("stop_follow"):
		battle_camera.stop_follow()
	if state != BattleState.BATTLE_END:
		advance_turn()

func _get_nearest_player_unit(unit):
	var player_units = all_units.filter(func(u): return u.is_alive and u.data.team == 0)
	if player_units.is_empty():
		return null
	var nearest = player_units[0]
	for pu in player_units:
		if _manhattan(unit.grid_pos, pu.grid_pos) < _manhattan(unit.grid_pos, nearest.grid_pos):
			nearest = pu
	return nearest

func _enemy_move_toward_target(unit, target) -> bool:
	var ai_tiered = iso_grid.get_reachable_tiered(
		unit.grid_pos, unit.movement_buffer, unit.data.move_rate, unit.current_ap, unit
	)
	var reachable: Array = ai_tiered.keys()
	if reachable.is_empty():
		return false

	# 先做全域規劃：找出「可從該格攻擊目標」的落點，避免卡在牆邊局部最短來回。
	var goals: Array[Vector2i] = _enemy_get_attack_goal_cells(unit, target)
	if goals.is_empty():
		goals = _enemy_get_chase_goal_cells(unit, target)

	var planned_path: Array[Vector2i] = _enemy_find_shortest_path_to_any_goal(unit, goals)
	if not planned_path.is_empty():
		var reachable_lookup: Dictionary = {}
		for cell in reachable:
			reachable_lookup[cell] = true

		var move_path: Array[Vector2i] = []
		for step in planned_path:
			if not reachable_lookup.has(step):
				break
			move_path.append(step)

		if not move_path.is_empty():
			await _move_unit_with_surface_checks(unit, move_path)
			return true

	# 備援：維持原本的局部最短策略，避免在無可規劃路徑時卡死。
	reachable.sort_custom(func(a, b): return _manhattan(a, target.grid_pos) < _manhattan(b, target.grid_pos))
	var best: Vector2i = reachable[0]
	if best == unit.grid_pos:
		return false
	var fallback_path = iso_grid.find_path(unit.grid_pos, best, unit)
	if fallback_path.is_empty():
		return false
	await _move_unit_with_surface_checks(unit, fallback_path)
	return true

func _enemy_get_attack_goal_cells(unit, target) -> Array[Vector2i]:
	var goals: Array[Vector2i] = []
	if iso_grid == null or target == null or not is_instance_valid(target):
		return goals

	for x in range(iso_grid.map_width):
		for y in range(iso_grid.map_height):
			var cell := Vector2i(x, y)
			if cell == target.grid_pos:
				continue
			if iso_grid.is_obstacle_cell(cell):
				continue
			var occupant = iso_grid.get_unit_on_cell(cell)
			if occupant != null and occupant != unit:
				continue
			if not _is_in_basic_attack_range_from_cell(unit, cell, target.grid_pos):
				continue
			if not _has_basic_attack_line_of_sight(unit, cell, target.grid_pos):
				continue
			goals.append(cell)

	return goals

func _enemy_get_chase_goal_cells(unit, target) -> Array[Vector2i]:
	var goals: Array[Vector2i] = []
	if iso_grid == null or target == null or not is_instance_valid(target):
		return goals

	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var cell = target.grid_pos + Vector2i(dx, dy)
			if cell == target.grid_pos:
				continue
			if not iso_grid.is_valid_cell(cell):
				continue
			if iso_grid.is_obstacle_cell(cell):
				continue
			var occupant = iso_grid.get_unit_on_cell(cell)
			if occupant != null and occupant != unit:
				continue
			goals.append(cell)

	return goals

func _enemy_find_shortest_path_to_any_goal(unit, goals: Array[Vector2i]) -> Array[Vector2i]:
	var best_path: Array[Vector2i] = []
	var best_len: int = 2147483647
	for goal in goals:
		var path = iso_grid.find_path(unit.grid_pos, goal, unit)
		if path.is_empty():
			continue
		if path.size() < best_len:
			best_len = path.size()
			best_path = path
	return best_path

func _enemy_try_basic_attack(unit, target) -> bool:
	if unit.current_ap < 1:
		return false
	if not is_instance_valid(target) or not target.is_alive:
		return false
	if not _is_in_basic_attack_range(unit, target.grid_pos):
		return false
	if not _has_basic_attack_line_of_sight(unit, unit.grid_pos, target.grid_pos):
		return false
	unit.spend_ap(1)
	if _is_linear_trajectory_basic_attack(unit):
		await _play_projectile(iso_grid.cell_to_world(unit.grid_pos), iso_grid.cell_to_world(target.grid_pos), Color(0.96, 0.92, 0.78, 1.0), 850.0)
	var dmg = unit.data.get_effective_attack()
	await _apply_combat_damage(unit, target, dmg)
	await get_tree().create_timer(0.3).timeout
	return true

func _can_displace_target(target) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not target.can_be_displaced():
		return false
	return _get_status_rounds(_root_rounds_by_unit, target) <= 0

func _apply_warrior_on_hit_status(_caster, skill, target) -> void:
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if _is_skill_key(skill, SKILL_WARRIOR_01_BATTERING_DRIVE):
		_apply_status_rounds(_off_balance_rounds_by_unit, target, 1)
		target.show_status_text(GameText.text("battle.status.off_balance", "Off Balance"), Color(1.0, 0.82, 0.5, 1.0))
		return
	if _is_skill_key(skill, SKILL_WARRIOR_03_IRON_PIN):
		_apply_status_rounds(_root_rounds_by_unit, target, 1)
		target.show_status_text(GameText.text("battle.status.root", "Root"), Color(1.0, 0.75, 0.52, 1.0))
		return
	if _is_skill_key(skill, SKILL_WARRIOR_05_FAULTLINE_CLEAVE):
		_apply_status_rounds(_bleed_rounds_by_unit, target, 1)
		target.show_status_text(GameText.text("battle.status.bleed", "Bleed"), Color(1.0, 0.55, 0.55, 1.0))
		return
	if _is_skill_key(skill, SKILL_WARRIOR_06_WALL_SENTENCE):
		_apply_status_rounds(_stun_rounds_by_unit, target, 1)
		target.show_status_text(GameText.text("battle.status.stun", "Stun"), Color(1.0, 0.93, 0.52, 1.0))
		return
	if _is_skill_key(skill, SKILL_WARRIOR_10_EMBER_RAM):
		_apply_status_rounds(_burning_rounds_by_unit, target, 2)
		target.show_status_text(GameText.text("battle.status.burn", "Burn"), Color(1.0, 0.62, 0.28, 1.0))
		return
	if _is_skill_key(skill, SKILL_WARRIOR_02_BULWARK_STEP):
		_apply_status_rounds(_guard_rounds_by_unit, target, 1)
		target.show_status_text(GameText.text("battle.status.guard", "Guard"), Color(0.62, 0.87, 1.0, 1.0))
		return

func _is_skill_key(skill, key: String) -> bool:
	if skill == null:
		return false
	return String(skill.skill_name_key) == key

func _is_unit_adjacent_to_wall(cell: Vector2i) -> bool:
	for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var check = cell + dir
		if not iso_grid.is_valid_cell(check):
			return true
		if iso_grid.is_obstacle_cell(check):
			return true
	return false

func _apply_status_rounds(status_map: Dictionary, unit, rounds: int) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var unit_id = unit.get_instance_id()
	status_map[unit_id] = maxi(int(status_map.get(unit_id, 0)), rounds)

func _get_status_rounds(status_map: Dictionary, unit) -> int:
	if unit == null or not is_instance_valid(unit):
		return 0
	return int(status_map.get(unit.get_instance_id(), 0))

func _tick_status_for_unit(status_map: Dictionary, unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var unit_id = unit.get_instance_id()
	if not status_map.has(unit_id):
		return
	var next_rounds = int(status_map[unit_id]) - 1
	if next_rounds <= 0:
		status_map.erase(unit_id)
	else:
		status_map[unit_id] = next_rounds

func _apply_turn_start_status_effects(unit) -> void:
	if unit == null or not is_instance_valid(unit) or not unit.is_alive:
		return
	if _get_status_rounds(_bleed_rounds_by_unit, unit) > 0:
		unit.apply_surface_damage(STATUS_DAMAGE_BLEED, Color(0.95, 0.32, 0.36, 1.0))
		unit.show_status_text(GameText.text("battle.status.bleed", "Bleed"), Color(1.0, 0.55, 0.55, 1.0))
		await get_tree().create_timer(0.1).timeout
	if not is_instance_valid(unit) or not unit.is_alive:
		return
	if _get_status_rounds(_burning_rounds_by_unit, unit) > 0:
		unit.apply_surface_damage(STATUS_DAMAGE_BURNING, Color(1.0, 0.52, 0.25, 1.0))
		unit.show_status_text(GameText.text("battle.status.burn", "Burn"), Color(1.0, 0.62, 0.28, 1.0))
		await get_tree().create_timer(0.1).timeout
	if not is_instance_valid(unit) or not unit.is_alive:
		return
	if _get_status_rounds(_off_balance_rounds_by_unit, unit) > 0:
		var old_ap = unit.current_ap
		unit.current_ap = max(0, unit.current_ap - 1)
		EventBus.unit_ap_changed.emit(unit, old_ap, unit.current_ap)
		if unit.has_method("show_status_text"):
			unit.show_status_text(GameText.text("battle.status.off_balance", "Off Balance"), Color(1.0, 0.82, 0.5, 1.0))

	_tick_status_for_unit(_off_balance_rounds_by_unit, unit)
	_tick_status_for_unit(_root_rounds_by_unit, unit)
	_tick_status_for_unit(_bleed_rounds_by_unit, unit)
	_tick_status_for_unit(_stun_rounds_by_unit, unit)
	_tick_status_for_unit(_burning_rounds_by_unit, unit)
	_tick_status_for_unit(_guard_rounds_by_unit, unit)
	_tick_status_for_unit(_counter_rounds_by_unit, unit)
	_tick_damage_transfer_status_for_guardian(unit)

func _tick_damage_transfer_status_for_guardian(guardian) -> void:
	if guardian == null or not is_instance_valid(guardian):
		return
	var guardian_id = guardian.get_instance_id()
	if not _damage_transfer_rounds_by_guardian.has(guardian_id):
		return
	var next_rounds = int(_damage_transfer_rounds_by_guardian[guardian_id]) - 1
	if next_rounds <= 0:
		_damage_transfer_rounds_by_guardian.erase(guardian_id)
		_damage_transfer_target_by_guardian.erase(guardian_id)
	else:
		_damage_transfer_rounds_by_guardian[guardian_id] = next_rounds

func _find_damage_transfer_guardian_for_target(target) -> Variant:
	if target == null or not is_instance_valid(target):
		return null
	var target_id = target.get_instance_id()
	for guardian_id in _damage_transfer_target_by_guardian.keys():
		if int(_damage_transfer_target_by_guardian[guardian_id]) != target_id:
			continue
		if int(_damage_transfer_rounds_by_guardian.get(guardian_id, 0)) <= 0:
			continue
		for unit in all_units:
			if unit != null and is_instance_valid(unit) and unit.get_instance_id() == int(guardian_id) and unit.is_alive:
				return unit
	return null

func _apply_combat_damage(attacker, target, raw_damage: int, defer_death: bool = false, damage_color: Color = Color.WHITE) -> Dictionary:
	var result := {"final_target": target, "damage": 0}
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return result
	var final_target = target
	if attacker != null and is_instance_valid(attacker) and attacker.data != null:
		var guardian = _find_damage_transfer_guardian_for_target(target)
		if guardian != null and guardian != target and guardian.data != null and guardian.data.team == target.data.team and attacker.data.team != target.data.team:
			final_target = guardian
			final_target.show_status_text(GameText.text("battle.status.link", "Linked"), Color(0.75, 0.92, 1.0, 1.0))

	var final_damage = maxi(0, raw_damage)
	if _get_status_rounds(_guard_rounds_by_unit, final_target) > 0:
		final_damage = maxi(0, int(ceil(float(final_damage) * 0.7)))
		final_target.show_status_text(GameText.text("battle.status.guard", "Guard"), Color(0.62, 0.87, 1.0, 1.0))

	final_target.take_damage(final_damage, defer_death, damage_color)
	result["final_target"] = final_target
	result["damage"] = final_damage
	if attacker != null and is_instance_valid(attacker):
		EventBus.unit_attacked.emit(attacker, final_target, final_damage)
	await _try_trigger_counter(final_target, attacker)
	return result

func _try_trigger_counter(defender, attacker) -> void:
	if defender == null or not is_instance_valid(defender) or attacker == null or not is_instance_valid(attacker):
		return
	if not defender.is_alive or not attacker.is_alive:
		return
	if defender.data == null or attacker.data == null:
		return
	if defender.data.team == attacker.data.team:
		return
	if _get_status_rounds(_counter_rounds_by_unit, defender) <= 0:
		return
	if not _is_in_basic_attack_range(defender, attacker.grid_pos):
		return
	if not _has_basic_attack_line_of_sight(defender, defender.grid_pos, attacker.grid_pos):
		return
	_counter_rounds_by_unit.erase(defender.get_instance_id())
	defender.show_status_text(GameText.text("battle.status.counter", "Counter"), Color(1.0, 0.95, 0.55, 1.0))
	var counter_damage = maxi(1, int(round(float(defender.data.get_effective_attack()) * 0.7)))
	attacker.take_damage(counter_damage)
	EventBus.unit_attacked.emit(defender, attacker, counter_damage)
	await get_tree().create_timer(0.1).timeout

func _clear_all_skill_statuses() -> void:
	_off_balance_rounds_by_unit.clear()
	_root_rounds_by_unit.clear()
	_bleed_rounds_by_unit.clear()
	_stun_rounds_by_unit.clear()
	_burning_rounds_by_unit.clear()
	_guard_rounds_by_unit.clear()
	_counter_rounds_by_unit.clear()
	_damage_transfer_target_by_guardian.clear()
	_damage_transfer_rounds_by_guardian.clear()

func _move_unit_with_surface_checks(unit, path: Array) -> void:
	if not is_instance_valid(unit) or not unit.is_alive:
		return
	var prev_cell = unit.grid_pos
	for i in range(path.size()):
		var step: Vector2i = path[i]
		var is_last_step: bool = i == path.size() - 1
		var step_occupant = iso_grid.get_unit_on_cell(step)
		var passing_through_ally = step_occupant != null and step_occupant != unit and step_occupant.data != null and unit.data != null and step_occupant.data.team == unit.data.team and not is_last_step

		# 逐格消耗移動配額/AP，避免中途滑倒時預扣整條路徑成本
		var step_buffer_cost = iso_grid.get_step_buffer_cost(prev_cell, step)
		if not unit.consume_movement(step_buffer_cost):
			return
		if iso_grid.get_unit_on_cell(prev_cell) == unit:
			iso_grid.set_unit_on_cell(prev_cell, null)
		await unit.move_to_cell(step, iso_grid.cell_to_world(step), iso_grid.get_cell_height(step))
		if not is_instance_valid(unit) or not unit.is_alive:
			return
		if not passing_through_ally:
			iso_grid.set_unit_on_cell(step, unit)
		else:
			# 穿越友軍時不覆蓋佔位，僅更新角色座標與動畫
			pass
		if passing_through_ally:
			prev_cell = step
			continue
		if await _check_oil_slip_interrupt(unit):
			return
		if await _apply_surface_on_enter_effects(unit, true):
			return
		if not is_instance_valid(unit) or not unit.is_alive:
			return
		prev_cell = step

func _check_oil_slip_interrupt(unit) -> bool:
	if not is_instance_valid(unit) or not unit.is_alive:
		return false
	var surface_data = iso_grid.get_cell_surface_data(unit.grid_pos)
	if surface_data == null:
		return false
	if surface_data.surface_id != "oil":
		return false
	if surface_data.slip_chance <= 0.0:
		return false
	if randf() >= surface_data.slip_chance:
		return false

	unit.show_status_text(GameText.text("battle.status.slip", "Slip"), Color(0.98, 0.92, 0.42, 1.0))
	await unit.apply_slip_effect(1)
	return true

func _apply_fire_dot_if_needed(unit) -> void:
	if not is_instance_valid(unit) or not unit.is_alive:
		return
	var surface_data = iso_grid.get_cell_surface_data(unit.grid_pos)
	if surface_data == null:
		return
	if surface_data.surface_id != "fire":
		return
	if surface_data.step_damage <= 0:
		return
	unit.apply_surface_damage(surface_data.step_damage)
	await get_tree().create_timer(0.1).timeout

func _apply_surface_on_enter_effects(unit, stop_on_ap_depleted: bool = false) -> bool:
	if not is_instance_valid(unit) or not unit.is_alive:
		return true
	var surface_data = iso_grid.get_cell_surface_data(unit.grid_pos)
	if surface_data == null:
		return false

	if surface_data.step_damage > 0:
		var damage_color = Color(surface_data.tint.r, surface_data.tint.g, surface_data.tint.b, 1.0)
		unit.apply_surface_damage(surface_data.step_damage, damage_color)
		await get_tree().create_timer(0.1).timeout
		if not is_instance_valid(unit) or not unit.is_alive:
			return true

	if surface_data.surface_id == "electrified_water" and surface_data.paralysis_chance > 0.0:
		if randf() < surface_data.paralysis_chance:
			var ap_depleted = unit.apply_paralysis(1)
			if stop_on_ap_depleted and ap_depleted:
				return true

	return false

# ═══════════════════════════════════════════════════════════════
#  勝負判定
# ═══════════════════════════════════════════════════════════════

func _on_unit_died(unit) -> void:
	_clear_unit_statuses(unit)
	var dead_index = turn_order.find(unit)
	all_units.erase(unit)
	turn_order.erase(unit)
	iso_grid.set_unit_on_cell(unit.grid_pos, null)

	if selected_unit == unit:
		selected_unit = null

	if dead_index != -1 and dead_index < turn_index:
		turn_index -= 1

	_prune_unit_lists()

	var players_alive = all_units.any(func(u): return u.is_alive and u.data.team == 0)
	var enemies_alive = all_units.any(func(u): return u.is_alive and u.data.team == 1)

	if not players_alive:
		_enter_state(BattleState.BATTLE_END)
		EventBus.battle_ended.emit("enemy")
	elif not enemies_alive:
		_enter_state(BattleState.BATTLE_END)
		EventBus.battle_ended.emit("player")

func _clear_unit_statuses(unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var unit_id = unit.get_instance_id()
	_off_balance_rounds_by_unit.erase(unit_id)
	_root_rounds_by_unit.erase(unit_id)
	_bleed_rounds_by_unit.erase(unit_id)
	_stun_rounds_by_unit.erase(unit_id)
	_burning_rounds_by_unit.erase(unit_id)
	_guard_rounds_by_unit.erase(unit_id)
	_counter_rounds_by_unit.erase(unit_id)
	_damage_transfer_target_by_guardian.erase(unit_id)
	_damage_transfer_rounds_by_guardian.erase(unit_id)
	for guardian_id in _damage_transfer_target_by_guardian.keys().duplicate():
		if int(_damage_transfer_target_by_guardian[guardian_id]) == unit_id:
			_damage_transfer_target_by_guardian.erase(guardian_id)
			_damage_transfer_rounds_by_guardian.erase(guardian_id)

# ═══════════════════════════════════════════════════════════════
#  輔助函數
# ═══════════════════════════════════════════════════════════════

func _on_unit_selected(unit) -> void:
	if state == BattleState.PLAYER_TURN and unit != selected_unit:
		if unit.data.team == 0:
			if selected_unit:
				selected_unit.set_selected(false)
			selected_unit = unit
			unit.set_selected(true)

func _on_cell_hovered(cell: Vector2i) -> void:
	if state == BattleState.SELECT_SKILL and pending_skill != null:
		if pending_skill.effect_pattern == SkillData.EffectPattern.FRONT_SWEEP_3 and not cell in _targetable_cells:
			return
		_refresh_skill_preview(cell)
		return
	if state == BattleState.PLAYER_TURN:
		_sync_player_turn_cursor(cell)

func _sync_player_turn_cursor(cell: Vector2i) -> void:
	if EventBus == null or not EventBus.has_method("set_cursor_mode"):
		return
	if selected_unit == null or not is_instance_valid(selected_unit) or selected_unit.data == null or selected_unit.data.team != 0:
		EventBus.set_cursor_mode("move")
		return
	var hovered_unit = iso_grid.get_unit_on_cell(cell)
	if hovered_unit != null and hovered_unit != selected_unit and hovered_unit.data != null and hovered_unit.data.team != selected_unit.data.team and _cached_attackable_enemy_cell_set.has(hovered_unit.grid_pos):
		EventBus.set_cursor_mode("battle")
		var target_unit_id: int = hovered_unit.get_instance_id()
		if _hover_preview_mode != "attack":
			_show_attack_preview_for_target(hovered_unit)
		else:
			# 攻擊預覽底圖在同一回合內固定，切換敵人時避免整張重繪造成卡頓
			_hover_preview_target_unit_id = target_unit_id
		return
	if _hover_preview_mode != "move":
		_show_move_preview_from_cache()
	EventBus.set_cursor_mode("move")

func _show_attack_preview_for_target(target) -> void:
	if not is_instance_valid(target) or target.data == null:
		return
	_hover_preview_mode = "attack"
	_hover_preview_target_unit_id = target.get_instance_id()
	EventBus.tile_highlight_cleared.emit()
	if not _cached_unreachable_cells.is_empty():
		EventBus.tile_highlight_requested.emit(_cached_unreachable_cells, "move_unreachable")
	if not _cached_attackable_enemy_cells.is_empty():
		EventBus.tile_highlight_requested.emit(_cached_attackable_enemy_cells, "attackable_enemy")
	if not _cached_basic_attack_range_cells.is_empty():
		EventBus.tile_highlight_requested.emit(_cached_basic_attack_range_cells, "attack")
	EventBus.tile_highlight_requested.emit([target.grid_pos], "select")

func _show_move_preview_from_cache() -> void:
	_hover_preview_mode = "move"
	_hover_preview_target_unit_id = 0
	EventBus.tile_highlight_cleared.emit()
	if not _cached_unreachable_cells.is_empty():
		EventBus.tile_highlight_requested.emit(_cached_unreachable_cells, "move_unreachable")
	if not _cached_attackable_enemy_cells.is_empty():
		EventBus.tile_highlight_requested.emit(_cached_attackable_enemy_cells, "attackable_enemy")

func _get_basic_attack_range_cells_from_unit(attacker) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if attacker == null or not is_instance_valid(attacker) or attacker.data == null:
		return cells
	var attack_query_range: int = attacker.data.attack_range
	if _is_ranged_basic_attack(attacker):
		attack_query_range += _get_max_downhill_range_bonus(attacker.grid_pos)
	cells = iso_grid.get_cells_in_range_8(attacker.grid_pos, attack_query_range)
	if _is_ranged_basic_attack(attacker):
		cells = cells.filter(func(cell):
			return _is_in_effective_range_with_high_ground_bonus(attacker.grid_pos, cell, attacker.data.attack_range)
		)
	else:
		cells = cells.filter(func(cell):
			return _can_melee_target_from_cell(attacker.grid_pos, cell)
		)
	if _is_linear_trajectory_basic_attack(attacker):
		cells = cells.filter(func(cell):
			return _has_basic_attack_line_of_sight(attacker, attacker.grid_pos, cell)
		)
	return cells

## 快速判斷哪些敵人可被攻擊（含移動後），不做 A* 路徑搜尋
## 利用已算好的 _reachable_tiered 逐格比對，僅做範圍 + LoS 檢查
func _build_attackable_enemy_cells_fast() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if selected_unit == null or not is_instance_valid(selected_unit) or selected_unit.data == null:
		return cells
	if selected_unit.current_ap < 1:
		return cells
	var max_move_ap: int = selected_unit.current_ap - 1
	for u in all_units:
		if not is_instance_valid(u) or not u.is_alive or u == selected_unit:
			continue
		if u.data == null or u.data.team == selected_unit.data.team:
			continue
		# 先嘗試從目前位置直接攻擊（最快路徑）
		if _can_basic_attack_target_from_cell(selected_unit, selected_unit.grid_pos, u.grid_pos):
			cells.append(u.grid_pos)
			continue
		# 否則遍歷可到達格，確認是否有格能攻到此敵人
		var found := false
		for cell: Vector2i in _reachable_tiered.keys():
			if cell == u.grid_pos:
				continue
			var occupant = iso_grid.get_unit_on_cell(cell)
			if occupant != null and occupant != selected_unit:
				continue
			if int(_reachable_tiered[cell]) > max_move_ap:
				continue
			if _can_basic_attack_target_from_cell(selected_unit, cell, u.grid_pos):
				found = true
				break
		if found:
			cells.append(u.grid_pos)
	return cells

func _on_unit_deselected() -> void:
	pass

func _on_action_cancelled() -> void:
	_cancel_selection()

func _cancel_selection() -> void:
	EventBus.tile_highlight_cleared.emit()
	pending_skill = null
	pending_teleport_unit = null
	teleport_selecting_destination = false
	_targetable_cells.clear()
	if state in [BattleState.SELECT_MOVE, BattleState.SELECT_ATTACK, BattleState.SELECT_SKILL]:
		if selected_unit != null and is_instance_valid(selected_unit) and selected_unit.data != null and selected_unit.data.team == 0:
			_enter_player_command_phase()
		else:
			_enter_state(BattleState.PLAYER_TURN)

func _enter_state(new_state: BattleState) -> void:
	state = new_state
	_sync_cursor_mode_for_state()

func _sync_cursor_mode_for_state() -> void:
	if EventBus == null or not EventBus.has_method("set_cursor_mode"):
		return
	if state == BattleState.SELECT_ATTACK or state == BattleState.SELECT_SKILL:
		EventBus.set_cursor_mode("battle")
	else:
		EventBus.set_cursor_mode("move")

func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return abs(a.x - b.x) + abs(a.y - b.y)

func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(abs(a.x - b.x), abs(a.y - b.y))

func _get_max_downhill_range_bonus(from_cell: Vector2i) -> int:
	if iso_grid == null:
		return 0
	var from_height = iso_grid.get_cell_height(from_cell)
	var min_height = from_height
	for x in range(iso_grid.map_width):
		for y in range(iso_grid.map_height):
			var h = iso_grid.get_cell_height(Vector2i(x, y))
			if h < min_height:
				min_height = h
	return maxi(0, from_height - min_height)

func _is_in_effective_range_with_high_ground_bonus(from_cell: Vector2i, to_cell: Vector2i, base_range: int) -> bool:
	var from_height = iso_grid.get_cell_height(from_cell)
	var to_height = iso_grid.get_cell_height(to_cell)
	var downhill_bonus = maxi(0, from_height - to_height)
	return _chebyshev(from_cell, to_cell) <= base_range + downhill_bonus

func _is_ranged_basic_attack(attacker) -> bool:
	if attacker == null or not is_instance_valid(attacker):
		return false
	if attacker.data == null:
		return false
	return attacker.data.attack_range > 1

func _is_in_basic_attack_range(attacker, target_cell: Vector2i) -> bool:
	if attacker == null or not is_instance_valid(attacker):
		return false
	if attacker.data == null:
		return false
	return _is_in_basic_attack_range_from_cell(attacker, attacker.grid_pos, target_cell)

func _is_in_basic_attack_range_from_cell(attacker, from_cell: Vector2i, target_cell: Vector2i) -> bool:
	if attacker == null or not is_instance_valid(attacker):
		return false
	if attacker.data == null:
		return false
	if _is_ranged_basic_attack(attacker):
		return _is_in_effective_range_with_high_ground_bonus(from_cell, target_cell, attacker.data.attack_range)
	if not _can_melee_target_from_cell(from_cell, target_cell):
		return false
	return _chebyshev(from_cell, target_cell) <= attacker.data.attack_range

func _can_melee_target_from_cell(origin_cell: Vector2i, target_cell: Vector2i) -> bool:
	if iso_grid == null or not iso_grid.is_valid_cell(origin_cell) or not iso_grid.is_valid_cell(target_cell):
		return false
	var origin_height: int = iso_grid.get_cell_height(origin_cell)
	var target_height: int = iso_grid.get_cell_height(target_cell)
	if target_height <= origin_height:
		return true
	if target_height != origin_height + 1:
		return false
	if not iso_grid.is_ramp_cell(origin_cell):
		return false
	var uphill_dir: Vector2i = iso_grid.get_ramp_uphill_dir(origin_cell)
	return uphill_dir != Vector2i.ZERO and target_cell == origin_cell + uphill_dir

func _resolve_displacement_fallback_cell(current_cell: Vector2i, desired_next: Vector2i, source_cell: Vector2i, target, force: int) -> Vector2i:
	if force >= 0:
		return Vector2i(-9999, -9999)
	if iso_grid == null or not iso_grid.is_valid_cell(current_cell):
		return Vector2i(-9999, -9999)
	if _can_pull_target_off_edge(current_cell, desired_next, target):
		return desired_next

	var current_height: int = iso_grid.get_cell_height(current_cell)
	var best_cell := Vector2i(-9999, -9999)
	var best_distance := 999999
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var candidate = current_cell + Vector2i(dx, dy)
			if candidate == current_cell:
				continue
			if not _can_pull_target_off_edge(current_cell, candidate, target):
				continue
			var candidate_height: int = iso_grid.get_cell_height(candidate)
			if candidate_height >= current_height:
				continue
			var distance_to_source = _chebyshev(candidate, source_cell)
			if distance_to_source < best_distance:
				best_distance = distance_to_source
				best_cell = candidate
	return best_cell

func _can_pull_target_off_edge(current_cell: Vector2i, next_cell: Vector2i, target) -> bool:
	if iso_grid == null or not iso_grid.is_valid_cell(current_cell) or not iso_grid.is_valid_cell(next_cell):
		return false
	if abs(next_cell.x - current_cell.x) > 1 or abs(next_cell.y - current_cell.y) > 1:
		return false
	if iso_grid.is_obstacle_cell(next_cell):
		return false
	var occupant = iso_grid.get_unit_on_cell(next_cell)
	if occupant != null and occupant != target:
		return false
	var current_height: int = iso_grid.get_cell_height(current_cell)
	var next_height: int = iso_grid.get_cell_height(next_cell)
	return current_height == next_height + 1

func _is_ranged_skill(skill) -> bool:
	if skill == null:
		return false
	if _is_teleport_skill(skill):
		return false
	return skill.range > 1

func _is_linear_trajectory_basic_attack(attacker) -> bool:
	if attacker == null or not is_instance_valid(attacker):
		return false
	if attacker.data == null:
		return false
	return attacker.data.attack_trajectory == UnitData.AttackTrajectory.LINEAR

func _play_projectile(from_world: Vector2, to_world: Vector2, tint: Color, speed: float = 800.0) -> void:
	var projectile = Node2D.new()
	projectile.position = from_world
	projectile.z_as_relative = false
	projectile.z_index = 20000

	var body = Polygon2D.new()
	body.polygon = PackedVector2Array([
		Vector2(0, -6),
		Vector2(6, 0),
		Vector2(0, 6),
		Vector2(-6, 0),
	])
	body.color = tint
	projectile.add_child(body)

	var trail = Line2D.new()
	trail.width = 2.0
	trail.default_color = Color(tint.r, tint.g, tint.b, 0.55)
	trail.points = PackedVector2Array([Vector2(-8, 0), Vector2(0, 0)])
	projectile.add_child(trail)

	units_layer.add_child(projectile)
	var distance = from_world.distance_to(to_world)
	var duration = maxf(0.08, distance / maxf(10.0, speed))
	var tween = create_tween()
	tween.tween_property(projectile, "position", to_world, duration)
	await tween.finished
	if is_instance_valid(projectile):
		projectile.queue_free()

func _prune_unit_lists() -> void:
	all_units = all_units.filter(func(u): return is_instance_valid(u) and u.is_alive)
	turn_order = turn_order.filter(func(u): return is_instance_valid(u) and u.is_alive)
