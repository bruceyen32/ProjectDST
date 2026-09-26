## BattleManager.gd — 戰鬥核心狀態機
## 控制回合順序、玩家輸入階段、勝負判定

extends Node

@onready var EventBus: Node = get_node("/root/EventBus")

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
const BattleTuningCsvLoader = preload("res://scripts/battle/BattleTuningCsvLoader.gd")
const BattleStatusState = preload("res://scripts/battle/BattleStatusState.gd")
const SkillExecutor = preload("res://scripts/battle/skills/SkillExecutor.gd")
const WarriorSkillLogic = preload("res://scripts/battle/skills/WarriorSkillLogic.gd")
const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const TargetingSystem = preload("res://scripts/battle/TargetingSystem.gd")
const EnemyAI = preload("res://scripts/battle/EnemyAI.gd")
const BasicAttackSystem = preload("res://scripts/battle/BasicAttackSystem.gd")
const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")
const StealthSystem = preload("res://scripts/battle/StealthSystem.gd")
const BattlePassiveSystem = preload("res://scripts/battle/BattlePassiveSystem.gd")
const BattlePreviewUI = preload("res://scripts/battle/BattlePreviewUI.gd")
const CleanseSupportModule = preload("res://scripts/battle/skills/modules/CleanseSupportModule.gd")
const BATTLE_UNIT_SCENE = preload("res://scenes/units/BattleUnit.tscn")
const GridDepthScript = preload("res://scripts/battle/GridDepth.gd")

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
var hex_grid = null

func _grid():
	return hex_grid if hex_grid else iso_grid
@onready var units_layer: Node2D = $UnitsLayer
@onready var battle_ui: CanvasLayer = $BattleUI
@onready var battle_camera: Camera2D = get_node_or_null("../Camera2D")

# ── 執行期狀態 ────────────────────────────────────────────────
var state: BattleState = BattleState.IDLE
var _outcome_finalized: bool = false
var all_units: Array = []
var turn_order: Array = []
var turn_index: int = 0
var round_number: int = 0
var _round_started_units: Dictionary = {}
var _round_delayed_units: Dictionary = {}
var _turn_entry_ap_by_unit: Dictionary = {}
## Recently defeated undead can be restored only by an allied revival skill.
## Entries expire after one full round, so a corpse is a tactical window, not a loop.
var _revivable_undead_corpses: Array[Dictionary] = []

var selected_unit = null
var pending_skill = null      # 待選擇目標的技能（SkillData）
var _pending_two_phase_data = null      # 兩段技能的 Phase1 中間選取結果
var _two_phase_in_progress: bool = false
## Generic module-to-turn-state handoff for skills that explicitly end action.
var _end_turn_after_skill: bool = false

var _reachable_tiered: Dictionary = {}
var _reachable_cells: Array = []
var _jump_down_cells: Array[Vector2i] = []
var _targetable_cells: Array = []
var _cached_unreachable_cells: Array[Vector2i] = []
var _cached_basic_attack_range_cells: Array[Vector2i] = []
var _cached_attackable_enemy_cells: Array[Vector2i] = []
var _cached_attackable_enemy_cell_set: Dictionary = {}
var _hover_preview_mode: String = "none"
var _hover_preview_target_unit_id: int = 0

# Central status data container.
var _status_state := BattleStatusState.new()

# Aliases kept for backwards compatibility during staged refactor.
var _off_balance_rounds_by_unit: Dictionary = _status_state.off_balance_rounds_by_unit
var _root_rounds_by_unit: Dictionary = _status_state.root_rounds_by_unit
var _frozen_rounds_by_unit: Dictionary = _status_state.frozen_rounds_by_unit
var _timed_statuses_by_id: Dictionary = _status_state.timed_statuses_by_id
var _taunt_source_by_unit: Dictionary = _status_state.taunt_source_by_unit
var _taunt_rounds_by_unit: Dictionary = _status_state.taunt_rounds_by_unit
var _ap_max_penalty_by_unit: Dictionary = _status_state.ap_max_penalty_by_unit
var _ap_max_penalty_rounds_by_unit: Dictionary = _status_state.ap_max_penalty_rounds_by_unit
var _bleed_rounds_by_unit: Dictionary = _status_state.bleed_rounds_by_unit
var _stun_rounds_by_unit: Dictionary = _status_state.stun_rounds_by_unit
var _burning_rounds_by_unit: Dictionary = _status_state.burning_rounds_by_unit
var _shocked_rounds_by_unit: Dictionary = _status_state.shocked_rounds_by_unit
var _armor_break_rounds_by_unit: Dictionary = _status_state.armor_break_rounds_by_unit
var _guard_rounds_by_unit: Dictionary = _status_state.guard_rounds_by_unit
var _counter_rounds_by_unit: Dictionary = _status_state.counter_rounds_by_unit
var _death_ward_rounds_by_unit: Dictionary = _status_state.death_ward_rounds_by_unit
var _damage_transfer_target_by_guardian: Dictionary = _status_state.damage_transfer_target_by_guardian
var _damage_transfer_rounds_by_guardian: Dictionary = _status_state.damage_transfer_rounds_by_guardian
var _guard_oath_target_by_guardian: Dictionary = _status_state.guard_oath_target_by_guardian
var _guard_oath_rounds_by_guardian: Dictionary = _status_state.guard_oath_rounds_by_guardian
var _guard_oath_ratio_by_guardian: Dictionary = _status_state.guard_oath_ratio_by_guardian
var _line_counter_rounds_by_unit: Dictionary = _status_state.line_counter_rounds_by_unit
var _line_counter_movement_blocked_by_unit: Dictionary = _status_state.line_counter_movement_blocked_by_unit
var _anchor_rounds_by_unit: Dictionary = _status_state.anchor_rounds_by_unit
var _anchor_charges_by_unit: Dictionary = _status_state.anchor_charges_by_unit
var _anchor_source_by_unit: Dictionary = _status_state.anchor_source_by_unit
var _intercept_counter_ready_by_guardian: Dictionary = _status_state.intercept_counter_ready_by_guardian
var _reactive_guard_bonus_percent_by_unit: Dictionary = _status_state.reactive_guard_bonus_percent_by_unit
var _delayed_detonation_markers: Dictionary = _status_state.delayed_detonation_markers  ## cell -> marker payload
var _wire_trip_markers: Dictionary = _status_state.wire_trip_markers  ## cell -> tripwire payload
var _poison_rounds_by_unit: Dictionary = _status_state.poison_rounds_by_unit
var _rogue_poison_edge_rounds_by_unit: Dictionary = _status_state.rogue_poison_edge_rounds_by_unit
## Shared stealth payloads live with the rest of the battle-scoped state.
var _rogue_stealth_units: Dictionary = _status_state.rogue_stealth_units
var _team_passive_ids: Array[String] = []
var _skill_runtime_context: Dictionary = {}

## 技能測試模式：敵人全滅時不觸發戰鬥結束，而是交由外部自動重生。
var skill_test_mode: bool = false

## 正式敵人 AI 的決策品質。Roguelite runtime payload 會以關卡 difficulty_id 覆寫。
@export_enum("story", "normal", "hard", "challenge") var ai_difficulty_id: String = "normal"
@export var ai_debug_decisions: bool = false

const PASSIVE_SHOVE_STAGGER := "passive_shove_stagger"
const PASSIVE_SHOVE_EXTENSION := "passive_shove_extension"
const PASSIVE_SHOCKWAVE := "passive_shockwave"
const PASSIVE_AREA_SURGE := "passive_area_surge"
const PASSIVE_REACH_EXTEND := "passive_reach_extend"
const PASSIVE_REACTIVE_GUARD := "passive_reactive_guard"
const PASSIVE_FLASH_IGNITION := "passive_flash_ignition"
const PASSIVE_CONDUCTANCE := "passive_conductance"
const PASSIVE_PIN_PUNISH := "passive_pin_punish"
const PASSIVE_BREACH_STRIKE := "passive_breach_strike"
const PASSIVE_EMBER_SPREAD := "passive_ember_spread"
const PASSIVE_STEAM_SCREEN := "passive_steam_screen"

const TAG_MELEE := "[melee]"
const TAG_DISPLACE := "[displace]"
const TAG_AOE := "[aoe]"
const TAG_RANGED := "[ranged]"
const TAG_PROJECTILE := "[projectile]"
const TAG_FIRE_SURFACE := "[fire_surface]"
const TAG_SHOCK := "[shock]"

# ─────────────────────────────────────────────────────────────
func _ready() -> void:
	EventBus.cell_clicked.connect(_on_cell_clicked)
	EventBus.cell_hovered.connect(Callable(self, "_on_cell_hovered"))
	EventBus.unit_selected.connect(_on_unit_selected)
	EventBus.unit_deselected.connect(_on_unit_deselected)
	EventBus.action_cancelled.connect(_on_action_cancelled)
	EventBus.unit_died.connect(_on_unit_died)
	EventBus.unit_moved.connect(_on_build_unit_moved)

func _on_build_unit_moved(unit: Node, from_cell: Vector2i, to_cell: Vector2i) -> void:
	BattlePassiveSystem.on_unit_moved(self, unit, from_cell, to_cell)

# ═══════════════════════════════════════════════════════════════
#  戰鬥初始化
# ═══════════════════════════════════════════════════════════════

func start_battle() -> void:
	_outcome_finalized = false
	_enter_state(BattleState.ROUND_START)
	round_number = 0
	_end_turn_after_skill = false
	StealthSystem.clear_all(self)
	StatusSystem.clear_all_skill_statuses(self)
	_skill_runtime_context.clear()
	_refresh_team_passives_from_run_state()
	all_units = []
	for child in units_layer.get_children():
		if child.has_method("start_turn"):
			all_units.append(child)
			_grid().set_unit_on_cell(child.grid_pos, child)
	EventBus.battle_started.emit()
	_start_round()

func abort_battle() -> void:
	_enter_state(BattleState.BATTLE_END)
	selected_unit = null
	pending_skill = null
	_pending_two_phase_data = null
	_two_phase_in_progress = false
	_end_turn_after_skill = false
	_reachable_cells.clear()
	_targetable_cells.clear()
	turn_order.clear()
	all_units.clear()
	turn_index = 0
	round_number = 0
	_round_started_units.clear()
	_round_delayed_units.clear()
	_turn_entry_ap_by_unit.clear()
	StealthSystem.clear_all(self)
	StatusSystem.clear_all_skill_statuses(self)
	_skill_runtime_context.clear()
	_team_passive_ids.clear()
	EventBus.unit_deselected.emit()
	EventBus.tile_highlight_cleared.emit()
	if battle_camera != null:
		if battle_camera.has_method("stop_follow"):
			battle_camera.stop_follow()

func _start_round() -> void:
	round_number += 1
	if round_number == 1 and EventBus != null and EventBus.has_method("clear_build_feedback_log"):
		EventBus.clear_build_feedback_log()
	await SkillExecutor.advance_round(self)
	_grid().advance_spawned_walls_round()
	_grid().advance_temporary_blocks_round()
	if round_number > 1:
		_grid().advance_surface_round()
		SurfaceSystem.prune_blessed_water_metadata(self)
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
		SurfaceSystem.reset_blessed_water_recovery_for_turn(self, unit)
		SkillExecutor.trigger_turn_start(self, unit)
		unit.start_turn(get_effective_max_ap(unit))
		BattlePassiveSystem.on_unit_turn_started(self, unit)
		await _apply_fire_dot_if_needed(unit)
		if await _apply_surface_turn_start_effects(unit):
			_begin_next_turn()
			return
		var stunned_on_turn_start := StatusSystem.get_status_rounds(_stun_rounds_by_unit, unit) > 0
		await StatusSystem.apply_turn_start_effects(self, unit)
		if not is_instance_valid(unit) or not unit.is_alive:
			_begin_next_turn()
			return
		if stunned_on_turn_start:
			unit.show_status_text(GameText.text("battle.status.stun", "Stun"), Color(1.0, 0.93, 0.52, 1.0))
			turn_index += 1
			_begin_next_turn()
			return
		if StatusSystem.get_status_rounds(_frozen_rounds_by_unit, unit) > 0:
			unit.show_status_text(GameText.text("battle.status.frozen", "Frozen"), Color(0.58, 0.88, 1.0, 1.0))
			StatusSystem.apply_turn_end_effects(self, unit)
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
	var ending_unit = selected_unit
	if ending_unit == null and turn_index >= 0 and turn_index < turn_order.size():
		ending_unit = turn_order[turn_index]
	if ending_unit != null and is_instance_valid(ending_unit):
		StatusSystem.apply_turn_end_effects(self, ending_unit)
		SkillExecutor.trigger_turn_end(self, ending_unit)
		BattlePassiveSystem.on_unit_turn_ended(self, ending_unit)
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
	if StatusSystem.get_status_rounds(_root_rounds_by_unit, selected_unit) > 0:
		selected_unit.show_status_text(GameText.text("battle.status.root", "Root"), Color(1.0, 0.75, 0.52, 1.0))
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
	if selected_unit.current_ap < get_effective_skill_ap_cost(selected_unit, skill):
		return
	if selected_unit.has_method("is_skill_on_cooldown") and selected_unit.is_skill_on_cooldown(skill):
		return
	if SkillExecutor.blocks_when_rooted(self, selected_unit, skill) and StatusSystem.get_status_rounds(_root_rounds_by_unit, selected_unit) > 0:
		selected_unit.show_status_text(GameText.text("battle.status.root", "Root"), Color(1.0, 0.75, 0.52, 1.0))
		return
	pending_skill = skill
	_two_phase_in_progress = false
	_pending_two_phase_data = null
	if SkillExecutor.is_two_phase_skill(skill):
		_targetable_cells = SkillExecutor.get_phase1_cells(self, selected_unit, skill)
	else:
		_targetable_cells = TargetingSystem.get_skill_targetable_cells(self, selected_unit, skill)
		_targetable_cells = SkillExecutor.filter_targetable_cells(self, selected_unit, skill, _targetable_cells)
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

## Skill modules cannot call request_end_turn while the manager is ANIMATING.
## They queue the transition instead; the shared cast boundary consumes it after
## AP/cooldown bookkeeping has completed.
func queue_end_turn_after_skill() -> void:
	_end_turn_after_skill = true

func consume_end_turn_after_skill() -> bool:
	var queued := _end_turn_after_skill
	_end_turn_after_skill = false
	return queued


## Thin manager wrappers keep skill modules independent from system file paths.
func apply_stealth(unit, preserve_next_attack: bool = false) -> bool:
	return StealthSystem.apply_stealth(self, unit, preserve_next_attack)

func remove_stealth(unit) -> bool:
	return StealthSystem.remove_stealth(self, unit)

func is_unit_stealthed(unit) -> bool:
	return StealthSystem.is_stealthed(self, unit)

func consume_stealth_on_attack(unit) -> bool:
	return StealthSystem.consume_stealth_on_attack(self, unit)

func is_steam_cell(cell: Vector2i) -> bool:
	return SurfaceSystem.is_steam_cell(self, cell)

func is_unit_in_steam(unit) -> bool:
	return SurfaceSystem.is_unit_in_steam(self, unit)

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

## Debug: 移除所有敵方單位並注入新的敵人列表（僅 Debug 用）
## new_units: 已在 units_layer 中建立並設好 grid_pos 的 BattleUnit 陣列
func debug_inject_enemies(new_units: Array) -> void:
	# 移除現有敵方（team == 1）
	for unit in all_units.duplicate():
		if unit == null or not is_instance_valid(unit):
			continue
		if unit.data == null or unit.data.team != 1:
			continue
		_grid().set_unit_on_cell(unit.grid_pos, null)
		all_units.erase(unit)
		turn_order.erase(unit)
		unit.queue_free()
	# 注入新敵人
	for unit in new_units:
		if unit == null or not is_instance_valid(unit):
			continue
		_grid().set_unit_on_cell(unit.grid_pos, unit)
		all_units.append(unit)
	# 重建當前輪行動順序（含新敵人）並從頭開始
	turn_order.clear()
	for u: Node in all_units:
		if is_instance_valid(u) and u.is_alive:
			turn_order.append(u)
	turn_order.sort_custom(func(a, b): return a.data.get_effective_speed() > b.data.get_effective_speed())
	turn_index = 0
	for u: Node in turn_order:
		if is_instance_valid(u):
			u.reset_done_visual()

## Debug: 強制結束戰鬥並發出既有 battle_ended 事件流程。
func force_end_battle(winner: String) -> void:
	if state == BattleState.BATTLE_END:
		return
	_decide_battle_outcome(winner)

func _decide_battle_outcome(winner: String) -> void:
	if state == BattleState.BATTLE_END:
		return
	_enter_state(BattleState.BATTLE_END)
	_publish_roguelite_party_hp()
	EventBus.battle_outcome_decided.emit(winner, {"round": round_number})

func finalize_battle(winner: String) -> void:
	if _outcome_finalized:
		return
	var normalized := winner.strip_edges().to_lower()
	if normalized != "player" and normalized != "enemy":
		return
	_outcome_finalized = true
	_enter_state(BattleState.BATTLE_END)
	if selected_unit and is_instance_valid(selected_unit):
		selected_unit.set_selected(false)
		selected_unit.hide_action_indicator()
	selected_unit = null
	pending_skill = null
	_pending_two_phase_data = null
	_two_phase_in_progress = false
	_end_turn_after_skill = false
	StealthSystem.clear_all(self)
	StatusSystem.clear_all_skill_statuses(self)
	_skill_runtime_context.clear()
	EventBus.unit_deselected.emit()
	EventBus.tile_highlight_cleared.emit()
	if battle_camera != null:
		if battle_camera.has_method("stop_follow"):
			battle_camera.stop_follow()
	_publish_roguelite_party_hp()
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
	_pending_two_phase_data = null
	_two_phase_in_progress = false
	_enter_state(BattleState.PLAYER_TURN)
	_refresh_player_command_preview()

func _refresh_player_command_preview() -> void:
	BattlePreviewUI.refresh_player_command_preview(self)

func _build_reachable_tiered_for_selected_unit() -> Dictionary:
	return BattlePreviewUI.build_reachable_tiered_for_selected_unit(self)

func _handle_player_turn_click(cell: Vector2i) -> void:
	if selected_unit == null or not is_instance_valid(selected_unit) or selected_unit.data == null:
		return
	var clicked_unit = _grid().get_unit_on_cell(cell)
	if clicked_unit != null and clicked_unit != selected_unit and clicked_unit.data != null and clicked_unit.data.team != selected_unit.data.team:
		_handle_player_basic_attack_click(clicked_unit)
		return
	if cell in _reachable_cells:
		_handle_player_move_click(cell)
	elif cell in _jump_down_cells:
		await _execute_jump_down(cell)

func _handle_player_move_click(cell: Vector2i) -> void:
	if StatusSystem.get_status_rounds(_root_rounds_by_unit, selected_unit) > 0:
		return
	var path = _grid().find_path(selected_unit.grid_pos, cell, selected_unit, true)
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

func _execute_jump_down(cell: Vector2i) -> void:
	if not _is_valid_jump_down_destination(selected_unit, cell):
		return
	_enter_state(BattleState.ANIMATING)
	EventBus.tile_highlight_cleared.emit()
	selected_unit.spend_ap(1)
	var origin: Vector2i = selected_unit.grid_pos
	_grid().set_unit_on_cell(origin, null)
	_grid().set_unit_on_cell(cell, selected_unit)
	await selected_unit.move_to_cell(cell, _grid().cell_to_world(cell), _grid().get_cell_height(cell))
	selected_unit.show_status_text(GameText.text("battle.action.jump_down", "Jump Down"), Color(0.72, 0.5, 1.0, 1.0))
	await SkillExecutor.trigger_jump_down(self, selected_unit, origin, cell)
	if not is_instance_valid(selected_unit) or not selected_unit.is_alive:
		if state != BattleState.BATTLE_END:
			_begin_next_turn()
		return
	await _apply_surface_on_enter_effects(selected_unit, true)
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
	if selected_unit.current_ap < BasicAttackSystem.BASIC_ATTACK_AP_COST:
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
	return BasicAttackSystem.get_basic_attack_plan(self, attacker, target)

func _get_basic_attack_goal_cells(attacker, target) -> Array[Vector2i]:
	return BasicAttackSystem.get_basic_attack_goal_cells(self, attacker, target)

func _can_basic_attack_target_from_cell(attacker, from_cell: Vector2i, target_cell: Vector2i) -> bool:
	return BasicAttackSystem.can_basic_attack_target_from_cell(self, attacker, from_cell, target_cell)

func _has_basic_attack_line_of_sight(attacker, from_cell: Vector2i, target_cell: Vector2i) -> bool:
	return BasicAttackSystem.has_basic_attack_line_of_sight(self, attacker, from_cell, target_cell)

func _get_path_move_ap_cost(unit, path: Array) -> int:
	return BasicAttackSystem.get_path_move_ap_cost(self, unit, path)

func _is_actionable_basic_attack_target(target) -> bool:
	return BasicAttackSystem.is_actionable_basic_attack_target(self, target)

func _execute_basic_attack(attacker, target) -> void:
	await BasicAttackSystem.execute_basic_attack(self, attacker, target)

func _handle_move_select(cell: Vector2i) -> void:
	if StatusSystem.get_status_rounds(_root_rounds_by_unit, selected_unit) > 0:
		_cancel_selection()
		return
	if cell in _jump_down_cells:
		await _execute_jump_down(cell)
		return
	if not cell in _reachable_cells:
		# 點擊無效格子 = 取消
		_cancel_selection()
		return
	if _grid().get_unit_on_cell(cell) != null and _grid().get_unit_on_cell(cell) != selected_unit:
		_cancel_selection()
		return
	var path = _grid().find_path(selected_unit.grid_pos, cell, selected_unit, true)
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
	var target = _grid().get_unit_on_cell(cell)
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

	if SkillExecutor.is_two_phase_skill(pending_skill):
		if not _two_phase_in_progress:
			var phase2_cells: Array = SkillExecutor.begin_phase2(self, selected_unit, pending_skill, cell)
			if phase2_cells.is_empty():
				_cancel_selection()
				return
			_two_phase_in_progress = true
			_targetable_cells = phase2_cells
			_refresh_skill_preview(Vector2i(-9999, -9999))
			return
		_enter_state(BattleState.ANIMATING)
		EventBus.tile_highlight_cleared.emit()
		_end_turn_after_skill = false
		var effective_ap_cost := get_effective_skill_ap_cost(selected_unit, pending_skill)
		selected_unit.spend_ap(effective_ap_cost)
		consume_next_skill_ap_discount(selected_unit)
		selected_unit.face_towards_cell(cell)
		await SkillExecutor.execute_two_phase(self, selected_unit, pending_skill, cell)
		StealthSystem.finish_active_attack(self, selected_unit)
		if selected_unit.has_method("put_skill_on_cooldown"):
			selected_unit.put_skill_on_cooldown(pending_skill)
			BattlePassiveSystem.after_skill_cooldown_applied(self, selected_unit, pending_skill)
			EventBus.unit_ap_changed.emit(selected_unit, selected_unit.current_ap, selected_unit.current_ap)
		var end_after_two_phase := consume_end_turn_after_skill()
		_two_phase_in_progress = false
		_pending_two_phase_data = null
		pending_skill = null
		if end_after_two_phase and state != BattleState.BATTLE_END:
			advance_turn()
			return
		if state != BattleState.BATTLE_END:
			_enter_player_command_phase()
		return

	var target = _grid().get_unit_on_cell(cell)
	if not TargetingSystem.can_select_single_target(self, selected_unit, pending_skill, target):
		_cancel_selection()
		return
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
	_end_turn_after_skill = false
	var effective_ap_cost := get_effective_skill_ap_cost(selected_unit, pending_skill)
	selected_unit.spend_ap(effective_ap_cost)
	consume_next_skill_ap_discount(selected_unit)
	selected_unit.face_towards_cell(cell)
	await _execute_skill(selected_unit, pending_skill, cell)
	if selected_unit.has_method("put_skill_on_cooldown"):
		selected_unit.put_skill_on_cooldown(pending_skill)
		BattlePassiveSystem.after_skill_cooldown_applied(self, selected_unit, pending_skill)
		EventBus.unit_ap_changed.emit(selected_unit, selected_unit.current_ap, selected_unit.current_ap)
	var end_after_skill := consume_end_turn_after_skill()
	pending_skill = null
	if end_after_skill and state != BattleState.BATTLE_END:
		advance_turn()
		return
	if state != BattleState.BATTLE_END:
		_enter_player_command_phase()

# ═══════════════════════════════════════════════════════════════
#  技能執行
# ═══════════════════════════════════════════════════════════════

func _execute_skill(caster, skill, target_cell: Vector2i) -> void:
	if await SkillExecutor.execute(self, caster, skill, target_cell):
		StealthSystem.finish_active_attack(self, caster)
		return

	var affected_cells: Array = TargetingSystem.get_skill_affected_cells(self, caster, skill, target_cell)
	var has_melee_tag := _skill_has_tag(skill, TAG_MELEE)
	var pending_reactive_bonus_pct := 0
	if has_melee_tag:
		pending_reactive_bonus_pct = _get_reactive_guard_bonus_percent(caster)
	var reactive_bonus_consumed := false
	await SkillExecutor.execute_pre_damage(self, caster, skill, target_cell, affected_cells)

	# 處理敵人傷害與其他地表效果
	for cell in affected_cells:
		var target = _grid().get_unit_on_cell(cell)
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
		else:
			# 攻擊：只對敵方生效
			if target.data.team != caster.data.team:
				if SkillExecutor.should_skip_damage_target(self, caster, skill, target):
					continue
				var effective_multiplier: float = float(skill.damage_multiplier)
				if pending_reactive_bonus_pct > 0:
					effective_multiplier *= 1.0 + float(pending_reactive_bonus_pct) / 100.0
				var dmg = int(skill.base_damage + caster.data.get_effective_attack() * effective_multiplier)
				var hit_result: Dictionary = await CombatResolver.apply_combat_damage(self, caster, target, dmg, skill.knockback_force != 0, Color.WHITE, skill)
				var displaced_target = hit_result.get("final_target", target)
				if pending_reactive_bonus_pct > 0 and not reactive_bonus_consumed and is_instance_valid(displaced_target) and displaced_target.is_alive:
					_consume_reactive_guard_bonus(caster)
					reactive_bonus_consumed = true
				await SkillExecutor.process_post_hit(self, caster, skill, displaced_target)
				# 擊退效果
				if skill.knockback_force != 0 and is_instance_valid(displaced_target) and _can_displace_target(displaced_target):
					await _apply_knockback(displaced_target, caster.grid_pos, _get_effective_knockback_force(skill, caster), caster)
			
			# 擊中單位後的地表效果
			if not skill.surface_effect_when_hit.is_empty():
				_apply_surface_effect(skill, cell, skill.surface_effect_when_hit)

	EventBus.unit_used_skill.emit(caster, skill.skill_name_key, affected_cells)
	await get_tree().create_timer(0.2).timeout
	StealthSystem.finish_active_attack(self, caster)

func _electrify_connected_waters(cells: Array) -> bool:
	return SurfaceSystem.electrify_connected_waters(self, cells)

func _refresh_skill_preview(hovered_cell: Vector2i) -> void:
	BattlePreviewUI.refresh_skill_preview(self, hovered_cell)

## 應用地表轉換效果（火球術接觸油汙才觸發，其他技能直接設定地表）
func _apply_surface_effect(skill, cell: Vector2i, override_surface: String = "") -> void:
	await SurfaceSystem.apply_surface_effect(self, skill, cell, override_surface)

func _resolve_surface_reaction(current_surface_id: String, incoming_surface_id: String) -> String:
	return SurfaceSystem.resolve_surface_reaction(current_surface_id, incoming_surface_id)

func _ignite_connected_oils(origin_cell: Vector2i, caster = null) -> Array:
	return await SurfaceSystem.ignite_connected_oils(self, origin_cell, caster)

## 擊退：沿施法者→目標方向推移 knockback_force 格
func _apply_knockback(target, source_cell: Vector2i, force: int, source_unit = null) -> Dictionary:
	var result := {
		"source_unit": source_unit,
		"target_unit": target,
		"origin_cell": Vector2i(-9999, -9999),
		"final_cell": Vector2i(-9999, -9999),
		"requested_force": force,
		"moved_steps": 0,
		"blocked": false,
		"collided": false,
		"collision_cell": Vector2i(-9999, -9999),
		"collision_target": null,
		"origin_height": 0,
		"final_height": 0,
		"fall_height": 0,
		"forced": true,
		"movement_kind": "knockback",
	}
	if not is_instance_valid(target) or not _can_displace_target(target):
		return result
	if BattlePassiveSystem.resists_holy_displacement(self, target):
		result["blocked"] = true
		return result
	if _consume_anchor_displacement_resistance(target):
		result["blocked"] = true
		return result
	if _grid().is_displacement_blocked(target.grid_pos):
		return result
	result["origin_cell"] = target.grid_pos
	result["final_cell"] = target.grid_pos
	result["origin_height"] = _grid().get_cell_height(target.grid_pos)

	var direction = Vector2i(
		sign(target.grid_pos.x - source_cell.x),
		sign(target.grid_pos.y - source_cell.y)
	)
	if direction == Vector2i.ZERO:
		target.resolve_pending_death()
		return result

	var steps_remaining = abs(force)
	var forward = sign(force)  # 1=推遠, -1=拉近
	var push_dir = direction * forward
	var current = target.grid_pos
	var allow_oil_slide: bool = force > 0

	while true:
		if not is_instance_valid(target) or not _can_displace_target(target):
			break

		# 拉近不觸發油汙滑行；僅推遠在油汙上可持續滑行。
		if steps_remaining <= 0 and not (allow_oil_slide and _grid().get_cell_surface_id(current) == "oil"):
			break

		var desired_next = current + push_dir
		var next = desired_next
		# 強制位移可平推或推落，但不能把目標硬推上更高的地形。
		var uphill_blocked: bool = _grid().is_valid_cell(next) and _grid().get_cell_height(next) > _grid().get_cell_height(current)
		var can_forced_step: bool = _grid().can_traverse(current, next, target)
		if not can_forced_step and _can_force_fall_step(current, next, target):
			can_forced_step = true
		if uphill_blocked or not can_forced_step:
			next = _resolve_displacement_fallback_cell(current, desired_next, source_cell, target, force)
		if next == Vector2i(-9999, -9999):
			result["blocked"] = true
			result["collided"] = true
			result["collision_cell"] = desired_next
			result["collision_target"] = _grid().get_unit_on_cell(desired_next)
			_try_damage_collided_wall(desired_next)
			# 撞牆：套用戰士碰撞額外傷害。
			if target.current_hp > 0:
				var collision_damage := _get_warrior_tuning_int("collision", "unit_damage", 5)
				target.take_damage(collision_damage, true)
				_trigger_shockwave_on_collision(source_unit, target, current)
				BattlePassiveSystem.on_knockback_collision(self, target, source_unit)
			break

		_grid().set_unit_on_cell(current, null)
		_grid().set_unit_on_cell(next, target)
		current = next
		result["moved_steps"] = int(result["moved_steps"]) + 1
		await target.move_to_cell(current, _grid().cell_to_world(current), _grid().get_cell_height(current))
		await _try_trigger_seismic_guard_on_enter(target)
		await _apply_surface_on_enter_effects(target, false)
		if not is_instance_valid(target) or not target.is_alive:
			break

		if steps_remaining > 0:
			steps_remaining -= 1

	if is_instance_valid(target):
		target.resolve_pending_death()
		result["final_cell"] = target.grid_pos
		result["final_height"] = _grid().get_cell_height(target.grid_pos)
		result["fall_height"] = maxi(0, int(result["origin_height"]) - int(result["final_height"]))
		BattlePassiveSystem.on_knockback_resolved(self, target, source_unit, int(result["origin_height"]), int(result["final_height"]))
		if int(result["fall_height"]) > 0:
			var fall_damage: int = int(result["fall_height"]) * _get_warrior_tuning_int("fall", "damage_per_height", 10)
			if fall_damage > 0 and source_unit != null and is_instance_valid(source_unit):
				await CombatResolver.apply_combat_damage(self, source_unit, target, fall_damage, true, Color(0.86, 0.58, 0.3, 1.0))
	return result

## 強制位移可從斷崖直接落至較低相鄰格；它不沿用一般移動所需的坡道／高度差限制。
func _can_force_fall_step(from_cell: Vector2i, to_cell: Vector2i, target) -> bool:
	var grid = _grid()
	if not grid.is_valid_cell(to_cell) or grid.is_obstacle_cell(to_cell) or grid.is_displacement_blocked(to_cell):
		return false
	if not to_cell in grid.get_neighbors(from_cell):
		return false
	if grid.get_cell_terrain_variant(to_cell) in ["chasm", "deep_water"]:
		return false
	var occupant = grid.get_unit_on_cell(to_cell)
	if occupant != null and occupant != target:
		return false
	return grid.get_cell_height(to_cell) < grid.get_cell_height(from_cell)

func _consume_anchor_displacement_resistance(unit) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	var unit_id: int = unit.get_instance_id()
	if int(_anchor_charges_by_unit.get(unit_id, 0)) <= 0:
		return false
	_anchor_charges_by_unit.erase(unit_id)
	_anchor_rounds_by_unit.erase(unit_id)
	unit.show_status_text(GameText.text("battle.status.anchor", "Anchored"), Color(0.72, 0.62, 1.0, 1.0))
	return true

# ═══════════════════════════════════════════════════════════════
#  AI（委派至 EnemyAI）
# ═══════════════════════════════════════════════════════════════

func _run_enemy_ai(unit) -> void:
	var custom_ai: Node = null
	if unit != null and is_instance_valid(unit) and unit.has_method("get_enemy_ai"):
		custom_ai = unit.get_enemy_ai()
	if custom_ai != null and is_instance_valid(custom_ai) and custom_ai.has_method("run_turn"):
		await custom_ai.run_turn(self)
		return
	await EnemyAI.run_enemy_ai(self, unit)

func _can_displace_target(target) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not target.can_be_displaced():
		return false
	return true

func get_effective_max_ap(unit) -> int:
	if unit == null or not is_instance_valid(unit) or unit.data == null:
		return 0
	var penalty: int = int(_ap_max_penalty_by_unit.get(unit.get_instance_id(), 0))
	var bonus: int = SkillExecutor.get_temporary_ap_max_bonus(self, unit)
	return maxi(0, int(unit.data.max_ap) - penalty + bonus)

func get_effective_skill_ap_cost(unit, skill) -> int:
	return CleanseSupportModule.get_effective_skill_ap_cost(self, unit, skill)

func consume_next_skill_ap_discount(unit) -> void:
	CleanseSupportModule.consume_skill_ap_discount(self, unit)

## CombatResolver 只回報事實事件；被動效果由 SkillExecutor 的模組鏈統一派送。
func _dispatch_skill_damage_taken(victim, attacker, actual_damage: int) -> void:
	SkillExecutor.trigger_damage_taken(self, victim, attacker, actual_damage)

func _unit_has_skill_key(unit, skill_key: String) -> bool:
	if unit == null or not is_instance_valid(unit) or unit.data == null:
		return false
	for skill in unit.data.get_effective_skills():
		if skill != null and String(skill.skill_name_key) == skill_key:
			return true
	return false

func apply_ap_max_penalty(unit, amount: int, rounds: int = 1) -> void:
	if unit == null or not is_instance_valid(unit) or amount <= 0 or rounds <= 0:
		return
	var unit_id: int = unit.get_instance_id()
	_ap_max_penalty_by_unit[unit_id] = maxi(int(_ap_max_penalty_by_unit.get(unit_id, 0)), amount)
	StatusSystem.apply_timed_status(self, StatusSystem.STATUS_AP_MAX_PENALTY, _ap_max_penalty_rounds_by_unit, unit, StatusSystem.EXPIRES_TARGET_TURN_END_AFTER_ACTION)
	var effective_max: int = get_effective_max_ap(unit)
	if unit.current_ap > effective_max:
		var old_ap: int = unit.current_ap
		unit.current_ap = effective_max
		EventBus.unit_ap_changed.emit(unit, old_ap, unit.current_ap)
	unit.show_status_text(GameText.text("battle.status.ap_max_down", "AP Limit"), Color(0.95, 0.7, 0.36, 1.0))

func _is_shoulder_charge_skill(skill) -> bool:
	return _is_skill_key(skill, "skill.warrior_shoulder_charge.name")

func _skill_bypasses_generic_melee_height_filter(caster, skill) -> bool:
	return SkillExecutor.bypasses_generic_melee_height_filter(self, caster, skill)

func apply_taunt(source, target, rounds: int = 1) -> void:
	if source == null or target == null or not is_instance_valid(source) or not is_instance_valid(target):
		return
	if source.data == null or target.data == null or source.data.team == target.data.team:
		return
	_taunt_source_by_unit[target.get_instance_id()] = source.get_instance_id()
	StatusSystem.apply_timed_status(self, StatusSystem.STATUS_TAUNT, _taunt_rounds_by_unit, target, StatusSystem.EXPIRES_TARGET_TURN_END_AFTER_ACTION, source)
	target.show_status_text(GameText.text("battle.status.taunt", "Taunted"), Color(1.0, 0.5, 0.35, 1.0))

func get_taunt_source_for(unit):
	if unit == null or not is_instance_valid(unit):
		return null
	var unit_id: int = unit.get_instance_id()
	if StatusSystem.get_status_rounds(_taunt_rounds_by_unit, unit) <= 0:
		return null
	var source_id: int = int(_taunt_source_by_unit.get(unit_id, 0))
	for candidate in all_units:
		if candidate != null and is_instance_valid(candidate) and candidate.is_alive and candidate.get_instance_id() == source_id:
			return candidate
	return null

func get_taunt_attack_target(attacker):
	var target = get_taunt_source_for(attacker)
	if target == null or not StealthSystem.can_hostile_single_target(self, attacker, target):
		return null
	return target

func _is_skill_key(skill, key: String) -> bool:
	if skill == null:
		return false
	return String(skill.skill_name_key) == key

func _try_damage_collided_wall(cell: Vector2i) -> void:
	if not _grid().has_spawned_wall(cell):
		return
	var dmg := _get_warrior_tuning_int("collision", "wall_damage", 1)
	_grid().damage_spawned_wall(cell, dmg)

func _is_unit_adjacent_to_wall(cell: Vector2i) -> bool:
	var dirs: Array = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	if hex_grid != null:
		dirs = HexGrid.DIRS
	for dir in dirs:
		var check = cell + dir
		if not _grid().is_valid_cell(check):
			return true
		if _grid().is_obstacle_cell(check):
			return true
	return false

func _try_trigger_seismic_guard_on_enter(moved_unit) -> bool:
	return await WarriorSkillLogic.try_trigger_seismic_guard_on_enter(self, moved_unit)

func _get_warrior_tuning_int(group: String, key: String, fallback: int) -> int:
	return BattleTuningCsvLoader.get_int("warrior", group, key, fallback)

func _get_warrior_tuning_float(group: String, key: String, fallback: float) -> float:
	return BattleTuningCsvLoader.get_float("warrior", group, key, fallback)

func _get_mage_tuning_int(group: String, key: String, fallback: int) -> int:
	return BattleTuningCsvLoader.get_int("mage", group, key, fallback)

func _get_mage_tuning_float(group: String, key: String, fallback: float) -> float:
	return BattleTuningCsvLoader.get_float("mage", group, key, fallback)

func _get_status_tuning_int(group: String, key: String, fallback: int) -> int:
	return BattleTuningCsvLoader.get_int("status", group, key, fallback)

func get_status_damage_bleed() -> int:
	return _get_status_tuning_int("damage", "bleed", 10)

func get_status_damage_burning() -> int:
	return _get_status_tuning_int("damage", "burning", 12)

func get_status_damage_poison() -> int:
	return _get_status_tuning_int("damage", "poison", 8)

func _interrupt_unit_action(unit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	if unit.current_ap <= 0:
		return
	var old_ap: int = int(unit.current_ap)
	unit.current_ap = 0
	EventBus.unit_ap_changed.emit(unit, old_ap, unit.current_ap)
	unit.show_status_text(GameText.text("battle.status.interrupt", "Interrupted"), Color(1.0, 0.78, 0.42, 1.0))

func _move_unit_with_surface_checks(unit, path: Array) -> void:
	await SurfaceSystem.move_unit_with_surface_checks(self, unit, path)

func _check_oil_slip_interrupt(unit) -> bool:
	return await SurfaceSystem.check_oil_slip_interrupt(self, unit)

func _apply_fire_dot_if_needed(unit) -> void:
	await SurfaceSystem.apply_fire_dot_if_needed(self, unit)

func _apply_surface_turn_start_effects(unit) -> bool:
	return await SurfaceSystem.apply_surface_turn_start_effects(self, unit)

func _apply_surface_on_enter_effects(unit, stop_on_ap_depleted: bool = false) -> bool:
	return await SurfaceSystem.apply_surface_on_enter_effects(self, unit, stop_on_ap_depleted)

# ═══════════════════════════════════════════════════════════════
#  勝負判定
# ═══════════════════════════════════════════════════════════════

func _on_unit_died(unit) -> void:
	_record_revivable_undead_corpse(unit)
	StealthSystem.clear_unit(self, unit)
	StatusSystem.clear_unit_statuses(self, unit)
	var dead_index = turn_order.find(unit)
	all_units.erase(unit)
	turn_order.erase(unit)
	_grid().set_unit_on_cell(unit.grid_pos, null)

	if selected_unit == unit:
		selected_unit = null

	if dead_index != -1 and dead_index < turn_index:
		turn_index -= 1

	_prune_unit_lists()

	var players_alive = all_units.any(func(u): return u.is_alive and u.data.team == 0)
	var enemies_alive = all_units.any(func(u): return u.is_alive and u.data.team == 1)

	if not players_alive:
		_decide_battle_outcome("enemy")
	elif not enemies_alive and not skill_test_mode:
		_decide_battle_outcome("player")

func _publish_roguelite_party_hp() -> void:
	if EventBus == null or not EventBus.has_method("set_last_battle_party_hp"):
		return
	var values: Dictionary = {}
	for unit in all_units:
		if unit == null or not is_instance_valid(unit) or not unit.is_alive or unit.data == null:
			continue
		if int(unit.data.team) != 0 or not unit.has_meta("unit_id"):
			continue
		values[String(unit.get_meta("unit_id", "")).strip_edges().to_lower()] = int(unit.current_hp)
	EventBus.set_last_battle_party_hp(values)

func _record_revivable_undead_corpse(unit) -> void:
	if unit == null or not is_instance_valid(unit) or unit.data == null:
		return
	if String(unit.data.creature_type) != "undead":
		return
	_revivable_undead_corpses.append({
		"cell": unit.grid_pos,
		"team": int(unit.data.team),
		"data": unit.data.duplicate(true),
		"expires_round": round_number + 1,
	})

func get_revivable_undead_cells(team: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var grid = _grid()
	for corpse in _revivable_undead_corpses:
		if int(corpse.get("team", -1)) != team or int(corpse.get("expires_round", -1)) < round_number:
			continue
		var cell: Vector2i = corpse.get("cell", Vector2i.ZERO)
		if grid.is_valid_cell(cell) and grid.get_unit_on_cell(cell) == null:
			cells.append(cell)
	return cells

func revive_undead_at(caster, cell: Vector2i, health_fraction: float = 0.5) -> bool:
	if caster == null or not is_instance_valid(caster) or caster.data == null:
		return false
	var grid = _grid()
	for index in range(_revivable_undead_corpses.size() - 1, -1, -1):
		var corpse: Dictionary = _revivable_undead_corpses[index]
		if corpse.get("cell", Vector2i.ZERO) != cell or int(corpse.get("team", -1)) != int(caster.data.team):
			continue
		if int(corpse.get("expires_round", -1)) < round_number or grid.get_unit_on_cell(cell) != null:
			return false
		var revived = BATTLE_UNIT_SCENE.instantiate()
		revived.data = corpse.get("data")
		revived.grid_pos = cell
		revived.elevation_level = grid.get_cell_height(cell)
		revived.hex_mode = hex_grid != null
		revived.position = grid.cell_to_world(cell)
		units_layer.add_child(revived)
		revived.z_as_relative = false
		if revived.hex_mode:
			revived.z_index = GridDepthScript.hex_unit(cell, revived.elevation_level, GridDepthScript.current_hex_size)
		else:
			revived.z_index = GridDepthScript.unit(cell, revived.elevation_level)
		grid.set_unit_on_cell(cell, revived)
		all_units.append(revived)
		turn_order.append(revived)
		revived.current_hp = maxi(1, int(round(float(revived.data.get_effective_max_hp()) * clampf(health_fraction, 0.1, 1.0))))
		revived.heal(0)
		revived.set_tactical_indicator(GameText.text("battle.status.revived", "Revived"), Color(0.72, 0.84, 1.0, 1.0))
		_revivable_undead_corpses.remove_at(index)
		return true
	return false
func _refresh_team_passives_from_run_state() -> void:
	BattlePassiveSystem.refresh_team_passives_from_run_state(self)

func _count_team_passive(passive_id: String) -> int:
	return BattlePassiveSystem.count_team_passive(self, passive_id)

func _skill_has_tag(skill, tag: String) -> bool:
	return BattlePassiveSystem.skill_has_tag(skill, tag)

func _get_effective_knockback_force(skill, caster = null) -> int:
	return BattlePassiveSystem.get_effective_knockback_force(self, skill, caster)

func _get_effective_area_bonus(skill) -> int:
	return BattlePassiveSystem.get_effective_area_bonus(self, skill)

func _get_effective_skill_range(skill, caster = null) -> int:
	return BattlePassiveSystem.get_effective_skill_range(self, skill, caster)

func _get_skill_damage_bonus_percent(skill, target) -> int:
	return BattlePassiveSystem.get_skill_damage_bonus_percent(self, skill, target)

func _get_conductance_bonus_percent(skill, target) -> int:
	return BattlePassiveSystem.get_conductance_bonus_percent(self, skill, target)

func _consume_conductance_surface(target) -> void:
	BattlePassiveSystem.consume_conductance_surface(self, target)

func _trigger_shockwave_on_collision(source_unit, collided_target, center_cell: Vector2i) -> void:
	BattlePassiveSystem.trigger_shockwave_on_collision(self, source_unit, collided_target, center_cell)

func _apply_iron_pin_zone_lock(center_cell: Vector2i) -> void:
	BattlePassiveSystem.apply_iron_pin_zone_lock(self, center_cell)

func _trigger_reactive_guard_bonus(guardian) -> void:
	BattlePassiveSystem.trigger_reactive_guard_bonus(self, guardian)

func _get_reactive_guard_bonus_percent(unit) -> int:
	return StatusSystem.get_reactive_guard_bonus_percent(self, unit)

func _consume_reactive_guard_bonus(unit) -> void:
	StatusSystem.consume_reactive_guard_bonus(self, unit)

func _clear_skill_executor_state_all() -> void:
	SkillExecutor.clear_all_state(self)

func _clear_skill_executor_state_for_unit(unit) -> void:
	SkillExecutor.clear_unit_state(self, unit)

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
	BattlePreviewUI.sync_player_turn_cursor(self, cell)

func _show_attack_preview_for_target(target) -> void:
	BattlePreviewUI.show_attack_preview_for_target(self, target)

func _show_move_preview_from_cache() -> void:
	BattlePreviewUI.show_move_preview_from_cache(self)

func _get_basic_attack_range_cells_from_unit(attacker) -> Array[Vector2i]:
	return BattlePreviewUI.get_basic_attack_range_cells_from_unit(self, attacker)

## 快速判斷哪些敵人可被攻擊（含移動後），不做 A* 路徑搜尋
## 利用已算好的 _reachable_tiered 逐格比對，僅做範圍 + LoS 檢查
func _build_attackable_enemy_cells_fast() -> Array[Vector2i]:
	return BattlePreviewUI.build_attackable_enemy_cells_fast(self)

func _on_unit_deselected() -> void:
	pass

func _on_action_cancelled() -> void:
	_cancel_selection()

func _cancel_selection() -> void:
	EventBus.tile_highlight_cleared.emit()
	pending_skill = null
	_pending_two_phase_data = null
	_two_phase_in_progress = false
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

func _attack_grid_distance(a: Vector2i, b: Vector2i) -> int:
	var grid = _grid()
	if grid != null and "map_radius" in grid:
		return grid.hex_distance(a, b)
	return _chebyshev(a, b)

func get_jump_down_cells(unit) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if unit == null or not is_instance_valid(unit) or unit.data == null or unit.current_ap < 1:
		return cells
	if StatusSystem.get_status_rounds(_root_rounds_by_unit, unit) > 0:
		return cells
	for cell in _grid().get_neighbors(unit.grid_pos):
		if _is_valid_jump_down_destination(unit, cell):
			cells.append(cell)
	return cells

func _is_valid_jump_down_destination(unit, cell: Vector2i) -> bool:
	if unit == null or not is_instance_valid(unit) or unit.data == null or unit.current_ap < 1:
		return false
	var grid = _grid()
	if not grid.is_valid_cell(cell) or grid.is_obstacle_cell(cell) or grid.is_displacement_blocked(cell):
		return false
	if grid.get_unit_on_cell(cell) != null:
		return false
	if grid.get_cell_terrain_variant(cell) in ["chasm", "deep_water"]:
		return false
	return grid.get_cell_height(unit.grid_pos) - grid.get_cell_height(cell) >= 2

func _get_max_downhill_range_bonus(from_cell: Vector2i) -> int:
	var from_height = _grid().get_cell_height(from_cell)
	var min_height = from_height
	for x in range(_grid().map_width):
		for y in range(_grid().map_height):
			var cell = Vector2i(x, y)
			if _grid().is_valid_cell(cell):
				var h = _grid().get_cell_height(cell)
				if h < min_height:
					min_height = h
	return maxi(0, from_height - min_height)

func _is_in_effective_range_with_high_ground_bonus(from_cell: Vector2i, to_cell: Vector2i, base_range: int) -> bool:
	var from_height = _grid().get_cell_height(from_cell)
	var to_height = _grid().get_cell_height(to_cell)
	var downhill_bonus = maxi(0, from_height - to_height)
	return _attack_grid_distance(from_cell, to_cell) <= base_range + downhill_bonus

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
	return _attack_grid_distance(from_cell, target_cell) <= attacker.data.attack_range

## 近戰高度觸及的共用判定；平面距離、視線與落點合法性由呼叫端另外處理。
func can_target_with_height(from_cell: Vector2i, target_cell: Vector2i, max_up: int, max_down: int) -> bool:
	var grid = _grid()
	if grid == null or not grid.is_valid_cell(from_cell) or not grid.is_valid_cell(target_cell):
		return false
	var height_delta: int = grid.get_cell_height(target_cell) - grid.get_cell_height(from_cell)
	return height_delta <= max_up and -height_delta <= max_down

func _can_melee_target_from_cell(origin_cell: Vector2i, target_cell: Vector2i) -> bool:
	return can_target_with_height(origin_cell, target_cell, 1, 1)

func _resolve_displacement_fallback_cell(current_cell: Vector2i, desired_next: Vector2i, source_cell: Vector2i, target, force: int) -> Vector2i:
	if force >= 0:
		return Vector2i(-9999, -9999)
	if not _grid().is_valid_cell(current_cell):
		return Vector2i(-9999, -9999)
	if _can_pull_target_off_edge(current_cell, desired_next, target):
		return desired_next

	var current_height: int = _grid().get_cell_height(current_cell)
	var best_cell := Vector2i(-9999, -9999)
	var best_distance := 999999
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var candidate = current_cell + Vector2i(dx, dy)
			if candidate == current_cell:
				continue
			if not _can_pull_target_off_edge(current_cell, candidate, target):
				continue
			var candidate_height: int = _grid().get_cell_height(candidate)
			if candidate_height >= current_height:
				continue
			var distance_to_source = _chebyshev(candidate, source_cell)
			if distance_to_source < best_distance:
				best_distance = distance_to_source
				best_cell = candidate
	return best_cell

func _can_pull_target_off_edge(current_cell: Vector2i, next_cell: Vector2i, target) -> bool:
	if not _grid().is_valid_cell(current_cell) or not _grid().is_valid_cell(next_cell):
		return false
	if abs(next_cell.x - current_cell.x) > 1 or abs(next_cell.y - current_cell.y) > 1:
		return false
	if _grid().is_obstacle_cell(next_cell):
		return false
	var occupant = _grid().get_unit_on_cell(next_cell)
	if occupant != null and occupant != target:
		return false
	var current_height: int = _grid().get_cell_height(current_cell)
	var next_height: int = _grid().get_cell_height(next_cell)
	return current_height == next_height + 1

func _is_ranged_skill(skill) -> bool:
	if skill == null:
		return false
	if SkillExecutor.is_two_phase_skill(skill):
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
