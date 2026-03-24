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

var selected_unit = null
var pending_skill = null      # 待選擇目標的技能（SkillData）

var _reachable_cells: Array = []
var _targetable_cells: Array = []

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
	if round_number > 1:
		iso_grid.advance_surface_round()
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
	await _apply_fire_dot_if_needed(unit)
	if not is_instance_valid(unit) or not unit.is_alive:
		_begin_next_turn()
		return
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
	await _move_unit_with_surface_checks(selected_unit, path)
	if not is_instance_valid(selected_unit) or not selected_unit.is_alive:
		if state != BattleState.BATTLE_END:
			_begin_next_turn()
		return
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
	var target = iso_grid.get_unit_on_cell(cell)
	if pending_skill.effect_pattern == SkillData.EffectPattern.SINGLE:
		if target == null:
			if not pending_skill.can_target_empty_cell:
				_cancel_selection()
				return
		elif target.data.team == selected_unit.data.team:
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
	var affected_cells: Array = _get_skill_affected_cells(caster, skill, target_cell)

	# 火球術特殊邏輯：先處理所有相連油汙區塊的轉化（再處理敵人傷害）
	var oil_blocks_processed: Dictionary = {}  # 已處理的油汙連通塊（避免重複）
	if skill.damage_type == SkillData.DamageType.FIRE:
		for cell in affected_cells:
			var current_surface_id = iso_grid.get_cell_surface_id(cell)
			# 對 AoE 內的油汙施放特殊轉換：找出所有相連油汙並轉為火海
			if current_surface_id == "oil" and not oil_blocks_processed.has(cell):
				var connected_oils = await _ignite_connected_oils(cell, caster)
				# 標記此區塊為已處理（避免同一油汙塊重複轉化）
				for oil_cell in connected_oils:
					oil_blocks_processed[oil_cell] = true
		if not oil_blocks_processed.is_empty():
			iso_grid.draw_base_map()  # 刷新渲染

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
				var heal_amt = int(skill.base_damage + caster.data.attack * skill.damage_multiplier)
				target.heal(heal_amt)
		else:
			# 攻擊：只對敵方生效
			if target.data.team != caster.data.team:
				var dmg = int(skill.base_damage + caster.data.attack * skill.damage_multiplier)
				target.take_damage(dmg, skill.knockback_force != 0)
				EventBus.unit_attacked.emit(caster, target, dmg)
				if skill.skill_name_key == "skill.rainstorm.name" and target.has_method("apply_wet"):
					target.apply_wet(3)
				# 擊退效果
				if skill.knockback_force != 0 and is_instance_valid(target) and target.can_be_displaced():
					await _apply_knockback(target, caster.grid_pos, skill.knockback_force)
			
			# 擊中單位後的地表效果
			if not skill.surface_effect_when_hit.is_empty():
				_apply_surface_effect(skill, cell, skill.surface_effect_when_hit)

	EventBus.unit_used_skill.emit(caster, skill.skill_name_key, affected_cells)
	await get_tree().create_timer(0.2).timeout

func _get_skill_targetable_cells(caster, skill) -> Array:
	if skill.effect_pattern == SkillData.EffectPattern.FRONT_SWEEP_3:
		return iso_grid.get_cells_in_range(caster.grid_pos, skill.range)
	return iso_grid.get_cells_in_range(caster.grid_pos, skill.range)

func _get_skill_affected_cells(caster, skill, target_cell: Vector2i) -> Array:
	if skill.effect_pattern == SkillData.EffectPattern.FRONT_SWEEP_3:
		return _get_front_sweep_cells(caster.grid_pos, target_cell)
	if skill.skill_name_key == "skill.rainstorm.name":
		return iso_grid.get_cells_in_range_8(target_cell, skill.area_radius, 0)
	if skill.area_radius > 0:
		return iso_grid.get_aoe_cells(target_cell, skill.area_radius)
	return [target_cell]

func _get_front_sweep_cells(origin_cell: Vector2i, target_cell: Vector2i) -> Array:
	var direction = Vector2i(
		sign(target_cell.x - origin_cell.x),
		sign(target_cell.y - origin_cell.y)
	)
	if direction == Vector2i.ZERO:
		return []

	var front_cell = origin_cell + direction
	var perpendicular = Vector2i(direction.y, -direction.x)
	var cells: Array = []
	for offset in [-1, 0, 1]:
		var sweep_cell = front_cell + perpendicular * offset
		if iso_grid.is_valid_cell(sweep_cell) and not cells.has(sweep_cell):
			cells.append(sweep_cell)
	return cells

func _refresh_skill_preview(hovered_cell: Vector2i) -> void:
	EventBus.tile_highlight_cleared.emit()
	if _targetable_cells.is_empty():
		return
	EventBus.tile_highlight_requested.emit(_targetable_cells, "skill")
	if pending_skill == null:
		return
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

	# 火球術：只對油汙有反應，非油汙格子完全不受影響
	if skill.damage_type == SkillData.DamageType.FIRE:
		if current_surface_id == "oil":
			await _ignite_connected_oils(cell)
			iso_grid.draw_base_map()
		# 非油汙：直接返回，不做任何地表轉換
		return

	# 其他技能：直接設定目標地表
	iso_grid.set_cell_surface(cell, target_surface)
	iso_grid.draw_base_map()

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
				unit.take_damage(explosion_damage, false, explosion_damage_color)
				if caster != null and is_instance_valid(caster):
					EventBus.unit_attacked.emit(caster, unit, explosion_damage)

	# 短暫爆炸視覺後轉為火海
	iso_grid.convert_surfaces(connected_oils, "oil", "explosion")
	await get_tree().create_timer(0.3).timeout
	iso_grid.convert_surfaces(connected_oils, "explosion", "fire")
	return connected_oils

## 擊退：沿施法者→目標方向推移 knockback_force 格
func _apply_knockback(target, source_cell: Vector2i, force: int) -> void:
	if not is_instance_valid(target) or not target.can_be_displaced():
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

	while true:
		if not is_instance_valid(target) or not target.can_be_displaced():
			break

		# 正常擊退步數結束後：若腳下是油汙則持續同方向滑行
		if steps_remaining <= 0 and iso_grid.get_cell_surface_id(current) != "oil":
			break

		var next = current + push_dir
		if not iso_grid.can_traverse(current, next, target):
			# 撞牆：額外 5 點碰撞傷害
			if target.current_hp > 0:
				target.take_damage(5, true)
			break

		iso_grid.set_unit_on_cell(current, null)
		iso_grid.set_unit_on_cell(next, target)
		current = next
		await target.move_to_cell(current, iso_grid.cell_to_world(current), iso_grid.get_cell_height(current))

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

	# 找最近的玩家單位
	var player_units = all_units.filter(func(u): return u.is_alive and u.data.team == 0)
	if player_units.is_empty():
		if battle_camera and battle_camera.has_method("stop_follow"):
			battle_camera.stop_follow()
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
			await _move_unit_with_surface_checks(unit, path)
			if not is_instance_valid(unit) or not unit.is_alive:
				await get_tree().create_timer(0.1).timeout
				if battle_camera and battle_camera.has_method("stop_follow"):
					battle_camera.stop_follow()
				if state != BattleState.BATTLE_END:
					_begin_next_turn()
				return

	# 嘗試攻擊
	if _chebyshev(unit.grid_pos, nearest.grid_pos) <= unit.data.attack_range:
		if unit.current_ap >= 1:
			unit.spend_ap(1)
			var dmg = unit.data.attack
			nearest.take_damage(dmg)
			EventBus.unit_attacked.emit(unit, nearest, dmg)
			await get_tree().create_timer(0.3).timeout

	await get_tree().create_timer(0.3).timeout
	if battle_camera and battle_camera.has_method("stop_follow"):
		battle_camera.stop_follow()
	advance_turn()

func _move_unit_with_surface_checks(unit, path: Array) -> void:
	if not is_instance_valid(unit) or not unit.is_alive:
		return
	var prev_cell = unit.grid_pos
	for step in path:
		# 逐格消耗移動配額/AP，避免中途滑倒時預扣整條路徑成本
		var step_buffer_cost = iso_grid.get_step_buffer_cost(prev_cell, step)
		if not unit.consume_movement(step_buffer_cost):
			return
		iso_grid.set_unit_on_cell(prev_cell, null)
		await unit.move_to_cell(step, iso_grid.cell_to_world(step), iso_grid.get_cell_height(step))
		if not is_instance_valid(unit) or not unit.is_alive:
			return
		iso_grid.set_unit_on_cell(step, unit)
		if await _check_oil_slip_interrupt(unit):
			return
		await _apply_fire_dot_if_needed(unit)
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

	unit.show_status_text("滑倒", Color(0.98, 0.92, 0.42, 1.0))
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

func _on_cell_hovered(cell: Vector2i) -> void:
	if state != BattleState.SELECT_SKILL or pending_skill == null:
		return
	if pending_skill.effect_pattern == SkillData.EffectPattern.FRONT_SWEEP_3 and not cell in _targetable_cells:
		return
	_refresh_skill_preview(cell)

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
