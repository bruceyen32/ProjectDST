## BattleUnit.gd ???啣銝??桐?蝭暺??
## 鞎痊蝞∠??桐??銵???HP?P???怒?蝵殷?

class_name BattleUnit
extends Node2D

@onready var EventBus: Node = get_node("/root/EventBus")

const GridDepthScript = preload("res://scripts/battle/GridDepth.gd")
const EnemyAIFactory = preload("res://scripts/battle/enemies/EnemyAIFactory.gd")
const HexGrid = preload("res://scripts/battle/HexGrid.gd")
const STEALTH_VISUAL_ALPHA: float = 0.5

# ?? ?????????????????????????????????????????????????????
@export var data: Resource  # UnitData

# ?? ?瑁?????????????????????????????????????????????????????
var current_hp: int = 0
var current_ap: int = 0
var grid_pos: Vector2i = Vector2i.ZERO   # ?冽摮????頛臬漣璅?
var elevation_level: int = 0
var hex_mode: bool = false
var facing_dir: Vector2i = Vector2i(0, -1)
var _hex_projection_rotation_steps: int = 0
## Keep the ground-facing marker above neighbouring tile tops and cliff faces.
## The unit itself retains its normal depth so battlefield occlusion is unchanged.
const FACING_INDICATOR_Z_OFFSET := 64

var has_moved: bool = false              # ?砍???血歇蝘餃?
var has_acted: bool = false             # ?砍???血歇雿輻銝餉?銵?嚗????餅?嚗?
var is_alive: bool = true
var pending_death: bool = false
var wet_rounds: int = 0
var skill_cooldowns: Dictionary = {}
var movement_buffer: int = 0            # 剩餘移動配額（回合開始時歸零, GDD 3.6）
var _is_first_turn: bool = true         # 首次輪到此角色時不再補 AP，避免開場重複加值
var _ap_display_max: int = 0
# ?? 摮?暺??剁??典?臭葉閮剔蔭嚗????????????????????????????????
@onready var sprite: Sprite2D = $Sprite2D
@onready var health_bar: ProgressBar = $HealthBar
@onready var ap_label: Label = $APLabel
@onready var unit_name_label: Label = $UnitNameLabel
@onready var selection_ring: Node2D = $SelectionRing
@onready var anim_player: AnimationPlayer = $AnimationPlayer
var action_indicator_label: Label = null
var _wet_icon_bg: ColorRect = null
var _wet_icon_label: Label = null
var _off_balance_icon_bg: ColorRect = null
var _off_balance_icon_label: Label = null
var _tactical_indicator_bg: ColorRect = null
var _tactical_indicator_label: Label = null
var _body_polygon: Polygon2D = null
var _facing_indicator: Polygon2D = null
var _enemy_ai_node: Node = null
var _visual_data: UnitVisualData = null
var _using_visual_sprite: bool = false
var _stealth_visual_active: bool = false

# ?????????????????????????????????????????????????????????????
func _ready() -> void:
	_setup_status_icons()
	if data:
		_initialize_from_data()
		_attach_enemy_ai()

func get_enemy_ai() -> Node:
	return _enemy_ai_node

func _attach_enemy_ai() -> void:
	if data == null or int(data.team) != 1:
		return
	if _enemy_ai_node != null and is_instance_valid(_enemy_ai_node):
		return
	var ai_node = EnemyAIFactory.create_ai_for_unit(data)
	if ai_node == null:
		return
	ai_node.owner_unit = self
	add_child(ai_node)
	_enemy_ai_node = ai_node

func _initialize_from_data() -> void:
	current_hp = data.get_effective_max_hp()
	# 戰鬥開始時先給基礎 AP，等同 ap_per_turn
	current_ap = min(data.ap_per_turn, data.max_ap)
	_ap_display_max = data.max_ap
	_is_first_turn = true
	# 載入視覺資料（若有 catalog）
	_visual_data = data.get_visual_data()
	if _visual_data != null and _visual_data.has_battle_visual():
		_using_visual_sprite = true
	if unit_name_label:
		unit_name_label.text = data.get_display_name()
		unit_name_label.hide()
		unit_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		unit_name_label.add_theme_font_size_override("font_size", 10)
	if ap_label:
		ap_label.visible = false
	_setup_action_indicator()
	_setup_body_shape()
	_setup_facing_indicator()
	if data != null:
		if int(data.team) == 0:
			set_facing_dir(Vector2i(0, -1))
		else:
			set_facing_dir(Vector2i(0, 1))
	_sync_depth()
	_update_health_bar()
	_update_ap_label()
	_update_status_icons()

func set_facing_dir(dir: Vector2i) -> void:
	if dir == Vector2i.ZERO:
		return
	facing_dir = Vector2i(sign(dir.x), sign(dir.y))
	if hex_mode:
		facing_dir = HexGrid.snap_to_hex_dir(facing_dir)
	_update_sprite_facing()
	_update_facing_indicator()


## 依 facing_dir 更新 sprite 的 spritesheet 幀或 flip
func _update_sprite_facing() -> void:
	if not _using_visual_sprite or _visual_data == null or sprite == null:
		return
	var vd: UnitVisualData = _visual_data
	if vd.battle_texture == null:
		return
	var visual_dir := facing_dir
	if hex_mode:
		visual_dir = HexGrid.rotate_axial(facing_dir, _hex_projection_rotation_steps)
	var dir_idx := _dir_to_sprite_frame(visual_dir, vd.facing_mode)
	var row: int = vd.get_dir_row_index(dir_idx)
	sprite.texture = vd.battle_texture
	sprite.texture_filter = vd.battle_texture_filter
	if vd.battle_spritesheet_hframes > 0:
		var hf: int = vd.battle_spritesheet_hframes
		var vf: int = maxi(1, vd.battle_spritesheet_vframes)
		# 第 0 欄 = idle; 後續欄位可由動畫系統覆蓋
		var grid_idx: int = row * hf + 0
		var total_frames: int = hf * vf
		sprite.region_enabled = true
		sprite.region_rect = vd.get_frame_rect(grid_idx % total_frames)
		sprite.flip_h = false
	else:
		sprite.region_enabled = false
		sprite.flip_h = _should_flip(visual_dir, vd.facing_mode)
	sprite.position = vd.sprite_offset + vd.get_frame_offset(dir_idx)
	sprite.scale = vd.sprite_scale


## Hex Delta 到 spritesheet 幀索引（與 HexGrid.DIRS 順序對齊）
func _dir_to_sprite_frame(dir: Vector2i, mode: UnitVisualData.FacingMode) -> int:
	match mode:
		UnitVisualData.FacingMode.THREE_DIR_FLIP:
			# 存 3 向：E, SE, NE；其餘 flip
			if dir == Vector2i(-1, 0) or dir == Vector2i(1, 0):
				return 0  # W/E → E frame
			if dir == Vector2i(0, 1) or dir == Vector2i(-1, 1):
				return 1  # SE/SW → SE frame
			return 2  # NE/NW → NE frame
		UnitVisualData.FacingMode.FLIP_X_ONLY:
			return 0
		_:
			# SIX_DIR: 直接取 DIRS 索引
			for i in range(HexGrid.DIRS.size()):
				if HexGrid.DIRS[i] == dir:
					return i
			return 0


func _should_flip(dir: Vector2i, mode: UnitVisualData.FacingMode) -> bool:
	match mode:
		UnitVisualData.FacingMode.THREE_DIR_FLIP:
			return dir.x < 0
		UnitVisualData.FacingMode.FLIP_X_ONLY:
			return dir.x < 0
		_:
			return false

func face_towards_cell(cell: Vector2i) -> void:
	var delta: Vector2i = cell - grid_pos
	set_facing_dir(delta)

func get_facing_dir() -> Vector2i:
	return facing_dir

func refresh_hex_projection(steps: int) -> void:
	_hex_projection_rotation_steps = posmod(steps, 6)
	_update_sprite_facing()
	_update_facing_indicator()
	_sync_depth()

# ?? ????嚗???AP嚗??? AP嚗?銝??????????????????
func start_turn(max_ap_override: int = -1) -> void:
	var old_ap = current_ap
	var effective_max_ap: int = data.max_ap if max_ap_override < 0 else max_ap_override
	_ap_display_max = effective_max_ap
	if _is_first_turn:
		_is_first_turn = false
	else:
		current_ap = min(current_ap + data.ap_per_turn, effective_max_ap)
	current_ap = min(current_ap, effective_max_ap)
	if wet_rounds > 0:
		wet_rounds -= 1
	_tick_skill_cooldowns()
	has_moved = false
	has_acted = false
	movement_buffer = 0
	EventBus.unit_ap_changed.emit(self, old_ap, current_ap)
	_update_ap_label()
	_update_status_icons()

# ?? 瘨?AP ????????????????????????????????????????????????????
## ? false 隞?” AP 銝雲
func spend_ap(amount: int) -> bool:
	if current_ap < amount:
		return false
	var old_ap = current_ap
	current_ap -= amount
	EventBus.unit_ap_changed.emit(self, old_ap, current_ap)
	_update_ap_label()
	return true

func get_skill_cooldown_remaining(skill) -> int:
	if skill == null:
		return 0
	var key = _skill_cooldown_key(skill)
	if key == "":
		return 0
	return int(skill_cooldowns.get(key, 0))

func is_skill_on_cooldown(skill) -> bool:
	return get_skill_cooldown_remaining(skill) > 0

func put_skill_on_cooldown(skill) -> void:
	if skill == null:
		return
	var turns = int(skill.cooldown_turns)
	if turns <= 0:
		return
	var key = _skill_cooldown_key(skill)
	if key == "":
		return
	skill_cooldowns[key] = turns

func reduce_skill_cooldowns(amount: int) -> int:
	if amount <= 0 or skill_cooldowns.is_empty():
		return 0
	var reduced_count := 0
	var to_clear: Array = []
	for key in skill_cooldowns.keys():
		var current_value := int(skill_cooldowns[key])
		if current_value <= 0:
			continue
		var next_value := maxi(0, current_value - amount)
		if next_value != current_value:
			reduced_count += 1
		if next_value <= 0:
			to_clear.append(key)
		else:
			skill_cooldowns[key] = next_value
	for key in to_clear:
		skill_cooldowns.erase(key)
	return reduced_count

## Reduces one cooldown by its stable skill-name key.  Roguelite passives use
## this instead of accidentally refreshing an entire kit.
func reduce_skill_cooldown_by_key(skill_name_key: String, amount: int) -> bool:
	var key := skill_name_key.strip_edges()
	if key == "" or amount <= 0:
		return false
	var current_value := int(skill_cooldowns.get(key, 0))
	if current_value <= 0:
		return false
	var next_value := maxi(0, current_value - amount)
	if next_value <= 0:
		skill_cooldowns.erase(key)
	else:
		skill_cooldowns[key] = next_value
	return true

func reset_all_skill_cooldowns() -> void:
	skill_cooldowns.clear()

func set_ap_display_max(value: int) -> void:
	_ap_display_max = maxi(0, value)
	_update_ap_label()

func _tick_skill_cooldowns() -> void:
	if skill_cooldowns.is_empty():
		return
	var to_clear: Array = []
	for key in skill_cooldowns.keys():
		var next_value = int(skill_cooldowns[key]) - 1
		if next_value <= 0:
			to_clear.append(key)
		else:
			skill_cooldowns[key] = next_value
	for key in to_clear:
		skill_cooldowns.erase(key)

func _skill_cooldown_key(skill) -> String:
	if skill == null:
		return ""
	if skill.skill_name_key != "":
		return String(skill.skill_name_key)
	return String(skill.skill_name)
## AP 批發制移動消耗（GDD 3.6）
## 自動批購 AP 補充配額直到足夠，更新剩餘 buffer
## 回傳 false 代表 AP 不足
func consume_movement(buffer_cells: int) -> bool:
	var mr: int = data.move_rate if data else 1
	var ap_needed: int = 0
	if buffer_cells > movement_buffer:
		var shortfall = buffer_cells - movement_buffer
		ap_needed = (shortfall + mr - 1) / mr
	if current_ap < ap_needed:
		return false
	if ap_needed > 0:
		spend_ap(ap_needed)
		movement_buffer = movement_buffer + ap_needed * mr - buffer_cells
	else:
		movement_buffer -= buffer_cells
	return true
# ?? ?踹??瑕拿 ??????????????????????????????????????????????????
func take_damage(amount: int, defer_death: bool = false, damage_color: Color = Color.WHITE) -> void:
	var actual = max(0, amount - data.get_effective_defense())
	var old_hp = current_hp
	current_hp = max(0, current_hp - actual)
	EventBus.unit_hp_changed.emit(self, old_hp, current_hp)
	_update_health_bar()
	_play_hit_flash()
	# 顯示浮動傷害數字
	_show_damage_number(actual, damage_color)

	if current_hp <= 0:
		if defer_death:
			pending_death = true
		else:
			_die()

# ?? 瘝餌? ??????????????????????????????????????????????????????
func heal(amount: int) -> void:
	var old_hp = current_hp
	current_hp = min(data.get_effective_max_hp(), current_hp + amount)
	EventBus.unit_hp_changed.emit(self, old_hp, current_hp)
	_update_health_bar()

# ?? 蝘餃??唳摮?閬死?嚗????????????????????????????????????
func move_to_cell(new_cell: Vector2i, world_pos: Vector2, new_height: int = 0) -> void:
	var from = grid_pos
	var from_depth = _depth_for(from, elevation_level)
	var to_depth = _depth_for(new_cell, new_height)
	var move_delta: Vector2i = new_cell - from

	grid_pos = new_cell
	elevation_level = new_height
	if move_delta != Vector2i.ZERO:
		set_facing_dir(move_delta)
	z_as_relative = false
	# 移動期間取兩端最大値，避免經過地板時底部被遺償
	z_index = max(from_depth, to_depth)
	var tween = create_tween()
	tween.tween_property(self, "position", world_pos, 0.25).set_ease(Tween.EASE_OUT)
	await tween.finished
	z_index = to_depth
	EventBus.unit_moved.emit(self, from, new_cell)

func move_along_path(path: Array, world_positions: Array, heights: Array) -> void:
	if path.is_empty() or path.size() != world_positions.size() or path.size() != heights.size():
		return

	for i in range(path.size()):
		await move_to_cell(path[i], world_positions[i], int(heights[i]))

# ?? 甇颱滿?? ??????????????????????????????????????????????????
func _die() -> void:
	if not is_alive:
		return
	pending_death = false
	is_alive = false
	EventBus.unit_died.emit(self)
	var tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.5)
	await tween.finished
	queue_free()

func can_be_displaced() -> bool:
	return is_alive or pending_death

func resolve_pending_death() -> void:
	if pending_death and current_hp <= 0:
		_die()

# ?? ?詨?擃漁 ??????????????????????????????????????????????????
func set_selected(selected: bool) -> void:
	if selection_ring:
		selection_ring.visible = selected

# ?? ??蝯?擃漁嚗??啗”蝷箏歇銵?嚗????????????????????????????
func set_turn_done() -> void:
	modulate = Color(0.55, 0.55, 0.55, 1.0)
	mark_unit_as_done()

func reset_done_visual() -> void:
	modulate = Color.WHITE
	mark_unit_as_not_done()
	_sync_depth()

## 將此單位的名字變灰（已行動）
func mark_unit_as_done() -> void:
	if unit_name_label:
		unit_name_label.modulate = Color(0.6, 0.6, 0.6, 0.8)

## 將此單位的名字恢復正常顏色（未行動）
func mark_unit_as_not_done() -> void:
	if unit_name_label:
		unit_name_label.modulate = Color.WHITE

## 設置好行動中指示器 UI
func _setup_action_indicator() -> void:
	# 移除舊的指示器（如果有）
	if action_indicator_label != null and is_instance_valid(action_indicator_label):
		action_indicator_label.queue_free()
	
	# 建立新的指示器標籤（只顯示黃色箭頭，置中於角色名字上方）
	action_indicator_label = Label.new()
	action_indicator_label.text = "▼"
	action_indicator_label.add_theme_font_size_override("font_size", 16)
	action_indicator_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.0, 1.0))  # 黃色
	action_indicator_label.custom_minimum_size = Vector2(64, 16)
	action_indicator_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action_indicator_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# 與 UnitNameLabel 等寬置中（offset_left=-32），位於名字(y=-64)正上方
	action_indicator_label.position = Vector2(-32, -80)
	action_indicator_label.visible = false
	add_child(action_indicator_label)

## 顯示行動中指示器
func show_action_indicator() -> void:
	if action_indicator_label:
		action_indicator_label.visible = true

## 隱藏行動中指示器
func hide_action_indicator() -> void:
	if action_indicator_label:
		action_indicator_label.visible = false

## 潛行只淡化角色本體，保留血條、名稱、選取圈等戰術資訊的可讀性。
func set_stealth_indicator(active: bool) -> void:
	_stealth_visual_active = active
	_refresh_stealth_visual()

func _refresh_stealth_visual() -> void:
	var alpha: float = STEALTH_VISUAL_ALPHA if _stealth_visual_active else 1.0
	var visual_nodes: Array[CanvasItem] = []
	if sprite != null and is_instance_valid(sprite):
		visual_nodes.append(sprite)
	for node_name in [&"BodyOutline", &"BodyMain", &"BodyShine"]:
		var visual_node := get_node_or_null(NodePath(node_name)) as CanvasItem
		if visual_node != null:
			visual_nodes.append(visual_node)
	for visual_node in visual_nodes:
		var tint: Color = visual_node.self_modulate
		tint.a = alpha
		visual_node.self_modulate = tint

# ?? UI ?湔 ???????????????????????????????????????????????????
func _update_health_bar() -> void:
	if health_bar and data:
		health_bar.max_value = data.get_effective_max_hp()
		health_bar.value = current_hp

func _update_ap_label() -> void:
	if ap_label and data:
		var display_max: int = _ap_display_max if _ap_display_max > 0 else data.max_ap
		ap_label.text = "AP:%d/%d" % [current_ap, display_max]

func _play_hit_flash() -> void:
	var tween = create_tween()
	tween.tween_property(self, "modulate", Color.RED, 0.07)
	tween.tween_property(self, "modulate", Color.WHITE, 0.07)

## 地表傷害（火海 DoT）- 直接傷害，不計防禦
func apply_surface_damage(amount: int, damage_color: Color = Color(0.95, 0.28, 0.12, 1.0)) -> void:
	var old_hp = current_hp
	current_hp = max(0, current_hp - amount)
	EventBus.unit_hp_changed.emit(self, old_hp, current_hp)
	_update_health_bar()
	_play_hit_flash()
	_show_damage_number(amount, damage_color)

	if current_hp <= 0:
		_die()

## 顯示浮動傷害數字（彩色）
func _show_damage_number(amount: int, color: Color = Color.WHITE) -> void:
	var label = Label.new()
	label.text = str(amount)
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", color)
	label.position = Vector2(0, -20)  # 從角色上方開始
	add_child(label)

	var tween = create_tween()
	tween.set_parallel(true)  # 平行動畫：浮起 + 淡出
	tween.tween_property(label, "position", Vector2(0, -60), 0.8).set_ease(Tween.EASE_IN)
	tween.tween_property(label, "modulate", Color(color.r, color.g, color.b, 0.0), 0.8)

	await tween.finished
	label.queue_free()

## 顯示狀態浮動文字（例如：滑倒）
func show_status_text(text: String, color: Color = Color(1.0, 0.95, 0.45, 1.0)) -> void:
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", color)
	label.position = Vector2(0, -26)
	add_child(label)

	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position", Vector2(0, -72), 0.7).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate", Color(color.r, color.g, color.b, 0.0), 0.7)

	await tween.finished
	label.queue_free()

## 滑倒效果：扣 AP 並播放短暫失衡動畫
func apply_slip_effect(ap_penalty: int = 1) -> void:
	if not is_alive:
		return
	if ap_penalty > 0:
		var old_ap = current_ap
		current_ap = max(0, current_ap - ap_penalty)
		EventBus.unit_ap_changed.emit(self, old_ap, current_ap)
		_update_ap_label()
	await _play_slip_stagger()

func apply_wet(rounds: int = 3, status_text_key: String = "battle.status.wet", fallback_text: String = "Wet") -> void:
	if not is_alive:
		return
	var was_wet := wet_rounds > 0
	wet_rounds = maxi(wet_rounds, rounds)
	if not was_wet:
		show_status_text(GameText.text(status_text_key, fallback_text), Color(0.46, 0.83, 1.0, 1.0))
	_update_status_icons()

func apply_paralysis(ap_penalty: int = 1) -> bool:
	if not is_alive:
		return false
	if ap_penalty > 0:
		var old_ap = current_ap
		current_ap = max(0, current_ap - ap_penalty)
		EventBus.unit_ap_changed.emit(self, old_ap, current_ap)
		_update_ap_label()
	show_status_text(GameText.text("battle.status.paralysis", "Paralysis"), Color(0.7, 0.86, 1.0, 1.0))
	return current_ap <= 0

func has_wet_status() -> bool:
	return wet_rounds > 0


## 依職業／敵我回傳膠囊暫代色（有真實 sprite 的單位不會用到）
func _get_capsule_color() -> Color:
	if data == null or data.team != 0:
		return Color(1.0, 0.45, 0.2)  # 敵方橘
	match data.class_id.strip_edges().to_lower():
		"warrior":
			return Color(0.30, 0.55, 1.0)   # 藍
		"mage":
			return Color(0.60, 0.30, 0.90)   # 紫
		"shaman":
			return Color(0.24, 0.72, 0.68)   # 青綠
		"rogue":
			return Color(0.20, 0.58, 0.45)   # 翠綠
		"cleric":
			return Color(0.92, 0.82, 0.45)   # 金
		_:
			return Color(0.30, 0.55, 1.0)   # 預設藍


## 建立膠囊型暫代外形（含邊框、主體、光澤層）
func _setup_body_shape() -> void:
	if _using_visual_sprite and _visual_data != null:
		# 使用真實 sprite 替代膠囊
		if sprite:
			sprite.visible = true
			sprite.position = _visual_data.sprite_offset
		_refresh_stealth_visual()
		return
	if sprite:
		sprite.visible = false
	for n in ["BodyOutline", "BodyMain", "BodyShine"]:
		var old = get_node_or_null(n)
		if old:
			old.queue_free()

	var team_color := _get_capsule_color()

	var outline := Polygon2D.new()
	outline.name = "BodyOutline"
	outline.polygon = _make_capsule_points(7.8, -7.8, -29.2, 10)
	outline.color = team_color.darkened(0.45)
	add_child(outline)
	move_child(outline, 0)

	var body := Polygon2D.new()
	body.name = "BodyMain"
	body.polygon = _make_capsule_points(7.0, -7.0, -28.0, 10)
	body.color = team_color
	add_child(body)
	move_child(body, 1)

	var shine := Polygon2D.new()
	shine.name = "BodyShine"
	shine.polygon = _make_capsule_points(3.0, -19.0, -30.0, 8)
	shine.position = Vector2(-2.5, 0.0)
	shine.color = team_color.lightened(0.45)
	shine.modulate.a = 0.55
	add_child(shine)
	move_child(shine, 2)

	_body_polygon = body
	_refresh_stealth_visual()

func _setup_facing_indicator() -> void:
	if _facing_indicator != null and is_instance_valid(_facing_indicator):
		_facing_indicator.queue_free()

	_facing_indicator = Polygon2D.new()
	_facing_indicator.name = "FacingIndicator"
	_facing_indicator.position = Vector2(0.0, 0.0)
	_facing_indicator.color = Color(1.0, 0.96, 0.78, 0.82)
	_facing_indicator.z_as_relative = true
	_facing_indicator.z_index = FACING_INDICATOR_Z_OFFSET
	add_child(_facing_indicator)
	move_child(_facing_indicator, 0)
	_update_facing_indicator()

func _update_facing_indicator() -> void:
	if _facing_indicator == null or not is_instance_valid(_facing_indicator):
		return
	var dir: Vector2i = facing_dir
	if dir == Vector2i.ZERO:
		dir = Vector2i(0, -1)
	if hex_mode:
		dir = HexGrid.rotate_axial(dir, _hex_projection_rotation_steps)

	if hex_mode:
		_facing_indicator.polygon = _make_hex_ground_facing_polygon(dir)
	else:
		var projected_forward := Vector2(float(dir.x - dir.y), float(dir.x + dir.y) * 0.5).normalized()
		var right_grid: Vector2i = Vector2i(-dir.y, dir.x)
		var projected_right := Vector2(float(right_grid.x - right_grid.y), float(right_grid.x + right_grid.y) * 0.5).normalized()
		var offset: Vector2 = projected_forward * 18.0 + Vector2(0.0, 1.0)
		var tip: Vector2 = offset + projected_forward * 7.0
		var base_center: Vector2 = offset - projected_forward * 4.0
		var base_left: Vector2 = base_center - projected_right * 5.0
		var base_right: Vector2 = base_center + projected_right * 5.0
		_facing_indicator.polygon = PackedVector2Array([tip, base_left, base_right])
	_facing_indicator.rotation = 0.0

## Build the marker on the unsquashed horizontal ground plane first, then apply
## the same isometric projection as the hex board. This preserves a symmetric
## arrow on the battlefield instead of making its base perpendicular in screen
## space, which visually tilts the diagonal directions off the ground.
func _make_hex_ground_facing_polygon(dir: Vector2i) -> PackedVector2Array:
	var ground_forward := HexGrid._hex_facing_to_ground_plane(dir, 1.0).normalized()
	var ground_right := Vector2(-ground_forward.y, ground_forward.x)
	var offset := ground_forward * 18.0
	var tip_ground := offset + ground_forward * 8.0
	var base_center_ground := offset - ground_forward * 4.5
	var base_left_ground := base_center_ground - ground_right * 6.0
	var base_right_ground := base_center_ground + ground_right * 6.0
	var screen_nudge := Vector2(0.0, 1.0)
	return PackedVector2Array([
		HexGrid.ground_plane_to_screen(tip_ground) + screen_nudge,
		HexGrid.ground_plane_to_screen(base_left_ground) + screen_nudge,
		HexGrid.ground_plane_to_screen(base_right_ground) + screen_nudge,
	])

## 產生膠囊形頂點（上下各一個半圓；w=半寬, bot_y=下圓心y, top_y=上圓心y）
func _make_capsule_points(w: float, bot_y: float, top_y: float, steps: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(steps + 1):
		var a = PI + i * PI / steps
		pts.append(Vector2(cos(a) * w, top_y + sin(a) * w))
	for i in range(steps + 1):
		var a = i * PI / steps
		pts.append(Vector2(cos(a) * w, bot_y + sin(a) * w))
	return pts

func _setup_status_icons() -> void:
	_off_balance_icon_bg = ColorRect.new()
	_off_balance_icon_bg.name = "OffBalanceIcon"
	_off_balance_icon_bg.size = Vector2(26, 14)
	_off_balance_icon_bg.position = Vector2(-34, -52)
	_off_balance_icon_bg.color = Color(0.92, 0.62, 0.18, 0.92)
	_off_balance_icon_bg.visible = false
	add_child(_off_balance_icon_bg)

	_off_balance_icon_label = Label.new()
	_off_balance_icon_label.text = GameText.text("battle.status.off_balance", "Off Balance")
	_off_balance_icon_label.add_theme_font_size_override("font_size", 8)
	_off_balance_icon_label.add_theme_color_override("font_color", Color.WHITE)
	_off_balance_icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_off_balance_icon_label.size = Vector2(26, 14)
	_off_balance_icon_label.position = Vector2(0, -1)
	_off_balance_icon_bg.add_child(_off_balance_icon_label)

	_wet_icon_bg = ColorRect.new()
	_wet_icon_bg.name = "WetIcon"
	_wet_icon_bg.size = Vector2(22, 14)
	_wet_icon_bg.position = Vector2(12, -52)
	_wet_icon_bg.color = Color(0.2, 0.55, 0.95, 0.9)
	_wet_icon_bg.visible = false
	add_child(_wet_icon_bg)

	_wet_icon_label = Label.new()
	_wet_icon_label.text = GameText.text("battle.status.wet", "Wet").to_upper()
	_wet_icon_label.add_theme_font_size_override("font_size", 9)
	_wet_icon_label.add_theme_color_override("font_color", Color.WHITE)
	_wet_icon_label.position = Vector2(1, -1)
	_wet_icon_bg.add_child(_wet_icon_label)

	_tactical_indicator_bg = ColorRect.new()
	_tactical_indicator_bg.name = "TacticalIndicator"
	_tactical_indicator_bg.size = Vector2(52, 14)
	_tactical_indicator_bg.position = Vector2(-26, -68)
	_tactical_indicator_bg.color = Color(0.9, 0.38, 0.12, 0.95)
	_tactical_indicator_bg.visible = false
	add_child(_tactical_indicator_bg)
	_tactical_indicator_label = Label.new()
	_tactical_indicator_label.add_theme_font_size_override("font_size", 8)
	_tactical_indicator_label.add_theme_color_override("font_color", Color.WHITE)
	_tactical_indicator_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tactical_indicator_label.size = Vector2(52, 14)
	_tactical_indicator_label.position = Vector2(0, -1)
	_tactical_indicator_bg.add_child(_tactical_indicator_label)
func _update_status_icons() -> void:
	if _wet_icon_bg != null:
		_wet_icon_bg.visible = wet_rounds > 0

func set_off_balance_indicator(active: bool) -> void:
	if _off_balance_icon_bg != null:
		_off_balance_icon_bg.visible = active

## Persistent, readable marker for telegraphed enemy setups (for example Rift Thrower's execution window).
func set_tactical_indicator(text: String, color: Color = Color(0.9, 0.38, 0.12, 0.95)) -> void:
	if _tactical_indicator_bg == null or _tactical_indicator_label == null:
		return
	_tactical_indicator_label.text = text.to_upper()
	_tactical_indicator_bg.color = color
	_tactical_indicator_bg.visible = not text.is_empty()

func clear_tactical_indicator() -> void:
	if _tactical_indicator_bg != null:
		_tactical_indicator_bg.visible = false
func _play_slip_stagger() -> void:
	var base_rotation = rotation
	var tween = create_tween()
	tween.tween_property(self, "rotation", base_rotation + 0.18, 0.06).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "rotation", base_rotation - 0.14, 0.08).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self, "rotation", base_rotation, 0.06).set_ease(Tween.EASE_IN)
	await tween.finished

func _depth_for(cell: Vector2i, height: int) -> int:
	if hex_mode:
		return GridDepthScript.hex_unit(cell, height, GridDepthScript.current_hex_size)
	return GridDepthScript.unit(cell, height)

func _sync_depth() -> void:
	z_as_relative = false
	if hex_mode:
		z_index = GridDepthScript.hex_unit(grid_pos, elevation_level, GridDepthScript.current_hex_size)
	else:
		z_index = GridDepthScript.unit(grid_pos, elevation_level)
