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

# ── 執行期狀態 ────────────────────────────────────────────────
var state: BattleState = BattleState.IDLE
var all_units: Array = []
var turn_order: Array = []
var turn_index: int = 0
var round_number: int = 0

var selected_unit = null
var pending_skill = null      # 待選擇目標的技能（SkillData）

var _reachable_cells: Array = []
var _targetable_cells: Array = []

# ─────────────────────────────────────────────────────────────
func _ready() -> void:
	EventBus.cell_clicked.connect(_on_cell_clicked)
	EventBus.unit_selected.connect(_on_unit_selected)
	EventBus.unit_deselected.connect(_on_unit_deselected)
	EventBus.action_cancelled.connect(_on_action_cancelled)
	EventBus.unit_died.connect(_on_unit_died)

# ═══════════════════════════════════════════════════════════════
#  戰鬥初始化
# ═══════════════════════════════════════════════════════════════

func start_battle() -> void:
	round_number = 0
	all_units = []
	for child in units_layer.get_children():
		if child.has_method("start_turn"):
			all_units.append(child)
			iso_grid.set_unit_on_cell(child.grid_pos, child)
	EventBus.battle_started.emit()
	_start_round()

func _start_round() -> void:
	round_number += 1
	_prune_unit_lists()
	# 依速度降冪排列行動順序（FFT 風格：快者先手）
	turn_order.clear()
	for u in all_units:
		if is_instance_valid(u) and u.is_alive:
			turn_order.append(u)
	turn_order.sort_custom(func(a, b): return a.data.speed > b.data.speed)
	turn_index = 0
	EventBus.round_started.emit(round_number)
	# 所有單位重置回合已行動顏色
	for u in turn_order:
		if is_instance_valid(u):
			u.reset_done_visual()
	_begin_next_turn()

func _begin_next_turn() -> void:
	_prune_unit_lists()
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
	unit.start_turn()
	EventBus.turn_started.emit(unit)

	if unit.data.team == 0:
		_enter_state(BattleState.PLAYER_TURN)
		selected_unit = unit
		unit.set_selected(true)
		EventBus.unit_selected.emit(unit)
	else:
		_enter_state(BattleState.ENEMY_TURN)
		_run_enemy_ai(unit)

# ── 前進至下一個行動者 ────────────────────────────────────────
func advance_turn() -> void:
	if selected_unit and is_instance_valid(selected_unit):
		selected_unit.set_selected(false)
		selected_unit.set_turn_done()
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
	# AP 批發制（GDD 3.6）：依 buffer / move_rate 計算三層可達範圍
	var _tiered = iso_grid.get_reachable_tiered(
		selected_unit.grid_pos,
		selected_unit.movement_buffer,
		selected_unit.data.move_rate,
		selected_unit.current_ap,
		selected_unit
	)
	_reachable_cells.assign(_tiered.keys())
	EventBus.tile_highlight_cleared.emit()
	iso_grid.highlight_move_tiered(_tiered)
	_enter_state(BattleState.SELECT_MOVE)

## 玩家按下「攻擊」按鈕
func request_attack() -> void:
	if state != BattleState.PLAYER_TURN:
		return
	# AP 不足（普攻消耗 1 AP）
	if selected_unit.current_ap < 1:
		return
	_targetable_cells = iso_grid.get_cells_in_range_8(
		selected_unit.grid_pos, selected_unit.data.attack_range
	)
	EventBus.tile_highlight_cleared.emit()
	EventBus.tile_highlight_requested.emit(_targetable_cells, "attack")
	_enter_state(BattleState.SELECT_ATTACK)

## 玩家選擇使用技能
func request_skill(skill) -> void:
	if state != BattleState.PLAYER_TURN:
		return
	if selected_unit.current_ap < skill.ap_cost:
		return
	pending_skill = skill
	_targetable_cells = iso_grid.get_cells_in_range(
		selected_unit.grid_pos, skill.range
	)
	EventBus.tile_highlight_cleared.emit()
	EventBus.tile_highlight_requested.emit(_targetable_cells, "skill")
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
			# 點選其他玩家單位不切換（本原型只有一個玩家單位可選）
			pass

func _handle_move_select(cell: Vector2i) -> void:
	if not cell in _reachable_cells:
		# 點擊無效格子 = 取消
		_cancel_selection()
		return
	var path = iso_grid.find_path(selected_unit.grid_pos, cell, selected_unit)
	if path.is_empty():
		_cancel_selection()
		return
	_enter_state(BattleState.ANIMATING)
	EventBus.tile_highlight_cleared.emit()
	# 更新格子佔用狀態
	iso_grid.set_unit_on_cell(selected_unit.grid_pos, null)
	iso_grid.set_unit_on_cell(cell, selected_unit)
	# 消耗移動配額（AP 批發制，GDD 3.6）
	var total_buffer_cost = 0
	var prev_cell = selected_unit.grid_pos
	var world_positions: Array = []
	var heights: Array = []
	for step in path:
		total_buffer_cost += iso_grid.get_step_buffer_cost(prev_cell, step)
		prev_cell = step
		world_positions.append(iso_grid.cell_to_world(step))
		heights.append(iso_grid.get_cell_height(step))
	selected_unit.consume_movement(total_buffer_cost)
	await selected_unit.move_along_path(path, world_positions, heights)
	_enter_state(BattleState.PLAYER_TURN)

func _handle_attack_select(cell: Vector2i) -> void:
	if not cell in _targetable_cells:
		_cancel_selection()
		return
	var target = iso_grid.get_unit_on_cell(cell)
	if target == null or target.data.team == selected_unit.data.team:
		_cancel_selection()
		return
	_enter_state(BattleState.ANIMATING)
	EventBus.tile_highlight_cleared.emit()
	selected_unit.spend_ap(1)
	# 傷害計算（可加入隨機浮動）
	var damage = selected_unit.data.attack
	target.take_damage(damage)
	EventBus.unit_attacked.emit(selected_unit, target, damage)
	await get_tree().create_timer(0.3).timeout
	if state != BattleState.BATTLE_END:
		_enter_state(BattleState.PLAYER_TURN)

func _handle_skill_select(cell: Vector2i) -> void:
	if not cell in _targetable_cells or pending_skill == null:
		_cancel_selection()
		return
	_enter_state(BattleState.ANIMATING)
	EventBus.tile_highlight_cleared.emit()
	selected_unit.spend_ap(pending_skill.ap_cost)
	await _execute_skill(selected_unit, pending_skill, cell)
	pending_skill = null
	if state != BattleState.BATTLE_END:
		_enter_state(BattleState.PLAYER_TURN)

# ═══════════════════════════════════════════════════════════════
#  技能執行
# ═══════════════════════════════════════════════════════════════

func _execute_skill(caster, skill, target_cell: Vector2i) -> void:
	var affected_cells: Array = []
	if skill.area_radius > 0:
		affected_cells = iso_grid.get_aoe_cells(target_cell, skill.area_radius)
	else:
		affected_cells = [target_cell]

	for cell in affected_cells:
		var target = iso_grid.get_unit_on_cell(cell)
		if target == null:
			continue

		if skill.damage_type == SkillData.DamageType.HEAL:
			# 治療：只對友方生效
			if target.data.team == caster.data.team:
				var heal_amt = int(skill.base_damage + caster.data.attack * skill.damage_multiplier)
				target.heal(heal_amt)
		else:
			# 攻擊：只對敵方生效
			if target.data.team != caster.data.team:
				var dmg = int(skill.base_damage + caster.data.attack * skill.damage_multiplier)
				target.take_damage(dmg)
				EventBus.unit_attacked.emit(caster, target, dmg)
				# 擊退效果
				if skill.knockback_force != 0:
					await _apply_knockback(target, target_cell, skill.knockback_force)

	EventBus.unit_used_skill.emit(caster, skill.skill_name_key, affected_cells)
	await get_tree().create_timer(0.2).timeout

## 擊退：沿施法者→目標方向推移 knockback_force 格
func _apply_knockback(target, origin_cell: Vector2i, force: int) -> void:
	var direction = Vector2i(
		sign(target.grid_pos.x - origin_cell.x),
		sign(target.grid_pos.y - origin_cell.y)
	)
	if direction == Vector2i.ZERO:
		direction = Vector2i(1, 0)  # 預設方向

	var steps_remaining = abs(force)
	var forward = sign(force)  # 1=推遠, -1=拉近
	var current = target.grid_pos

	for i in range(steps_remaining):
		var next = current + direction * forward
		if not iso_grid.can_traverse(current, next, target):
			# 撞牆：額外 5 點碰撞傷害
			target.take_damage(5)
			break
		iso_grid.set_unit_on_cell(current, null)
		iso_grid.set_unit_on_cell(next, target)
		current = next
		await target.move_to_cell(current, iso_grid.cell_to_world(current), iso_grid.get_cell_height(current))

# ═══════════════════════════════════════════════════════════════
#  AI（簡易：移近 + 攻擊）
# ═══════════════════════════════════════════════════════════════

func _run_enemy_ai(unit) -> void:
	_enter_state(BattleState.ANIMATING)
	await get_tree().create_timer(0.5).timeout  # 敵方思考延遲（視覺反饋）

	# 找最近的玩家單位
	var player_units = all_units.filter(func(u): return u.is_alive and u.data.team == 0)
	if player_units.is_empty():
		advance_turn()
		return

	var nearest = player_units[0]
	for pu in player_units:
		if _manhattan(unit.grid_pos, pu.grid_pos) < _manhattan(unit.grid_pos, nearest.grid_pos):
			nearest = pu

	# 嘗試移動靠近目標（AP 批發制，GDD 3.6）
	var _ai_tiered = iso_grid.get_reachable_tiered(
		unit.grid_pos, unit.movement_buffer, unit.data.move_rate, unit.current_ap, unit
	)
	var reachable: Array = _ai_tiered.keys()
	if not reachable.is_empty():
		# 選取距離目標最近的可達格
		reachable.sort_custom(func(a, b): return _manhattan(a, nearest.grid_pos) < _manhattan(b, nearest.grid_pos))
		var best = reachable[0]
		var path = iso_grid.find_path(unit.grid_pos, best, unit)
		if not path.is_empty():
			var total_buffer_cost = 0
			var prev_cell = unit.grid_pos
			for step in path:
				total_buffer_cost += iso_grid.get_step_buffer_cost(prev_cell, step)
				prev_cell = step
			var world_positions: Array = []
			var heights: Array = []
			for step in path:
				world_positions.append(iso_grid.cell_to_world(step))
				heights.append(iso_grid.get_cell_height(step))
			unit.consume_movement(total_buffer_cost)
			iso_grid.set_unit_on_cell(unit.grid_pos, null)
			iso_grid.set_unit_on_cell(best, unit)
			await unit.move_along_path(path, world_positions, heights)

	# 嘗試攻擊
	if _chebyshev(unit.grid_pos, nearest.grid_pos) <= unit.data.attack_range:
		if unit.current_ap >= 1:
			unit.spend_ap(1)
			var dmg = unit.data.attack
			nearest.take_damage(dmg)
			EventBus.unit_attacked.emit(unit, nearest, dmg)
			await get_tree().create_timer(0.3).timeout

	await get_tree().create_timer(0.3).timeout
	advance_turn()

# ═══════════════════════════════════════════════════════════════
#  勝負判定
# ═══════════════════════════════════════════════════════════════

func _on_unit_died(unit) -> void:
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

func _on_unit_deselected() -> void:
	pass

func _on_action_cancelled() -> void:
	_cancel_selection()

func _cancel_selection() -> void:
	EventBus.tile_highlight_cleared.emit()
	pending_skill = null
	if state in [BattleState.SELECT_MOVE, BattleState.SELECT_ATTACK, BattleState.SELECT_SKILL]:
		_enter_state(BattleState.PLAYER_TURN)

func _enter_state(new_state: BattleState) -> void:
	state = new_state

func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return abs(a.x - b.x) + abs(a.y - b.y)

func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(abs(a.x - b.x), abs(a.y - b.y))

func _prune_unit_lists() -> void:
	all_units = all_units.filter(func(u): return is_instance_valid(u) and u.is_alive)
	turn_order = turn_order.filter(func(u): return is_instance_valid(u) and u.is_alive)
