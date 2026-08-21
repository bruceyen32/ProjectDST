## RogueSingleTargetModule.gd — 新版盜賊的單體傷害配方。
##
## 每種 mode 都只取得 target_cell 上的一名敵人，所有傷害交給 CombatResolver。
## 獵手印記與刺殺破綻在整招（而非每一 hit）套用並消耗。

class_name RogueSingleTargetModule
extends SkillEffectModule

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const RogueState = preload("res://scripts/battle/skills/modules/RogueSkillState.gd")
const HexGridScript = preload("res://scripts/battle/HexGrid.gd")

enum Mode {
	AMBUSH_STAB,
	SILENT_CUT,
	MIST_BARRAGE,
	THROAT_EXECUTION,
}

@export var mode: Mode = Mode.AMBUSH_STAB
@export var stealth_damage_multiplier: float = 1.5
@export var hunter_mark_damage_multiplier: float = 1.35
@export var opening_damage_multiplier: float = 1.3
@export var low_health_threshold: float = 0.4
@export var low_health_damage_multiplier: float = 1.5
@export var barrage_hit_count: int = 2
@export var barrage_steam_hit_count: int = 3
@export var execution_kill_ap: int = 2
@export var mark_kill_ap: int = 1

func can_execute(context: SkillExecutionContext) -> bool:
	if not enabled or not context.is_caster_valid():
		return false
	var target = context.get_target()
	if not _is_enemy(context, target):
		return false
	if mode == Mode.THROAT_EXECUTION:
		return _is_low_health(target) or RogueState.has_hunter_mark(context.manager, context.caster, target)
	return true

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	var result: Array = []
	var grid = context.get_grid()
	if grid == null:
		return result
	for cell_variant in cells:
		var cell: Vector2i = cell_variant
		var target = grid.get_unit_on_cell(cell)
		if not _is_enemy(context, target):
			continue
		if mode == Mode.THROAT_EXECUTION \
		and not _is_low_health(target) \
		and not RogueState.has_hunter_mark(context.manager, context.caster, target):
			continue
		result.append(cell)
	return result

func execute(context: SkillExecutionContext) -> bool:
	var target = context.get_target()
	if not can_execute(context):
		return true

	# 所有條件都在第一 hit 前快照，避免多段傷害中途改變條件。
	var began_stealthed := RogueState.is_stealthed(context.manager, context.caster)
	var had_mark := RogueState.has_hunter_mark(context.manager, context.caster, target)
	var had_opening := RogueState.has_assassination_opening(context.manager, context.caster, target)
	var was_low_health := _is_low_health(target)
	var should_apply_opening := mode == Mode.SILENT_CUT \
		and (began_stealthed or _is_flanked_by_caster(context.caster.grid_pos, target))

	var skill_multiplier := 1.0
	if mode == Mode.AMBUSH_STAB and began_stealthed:
		skill_multiplier *= stealth_damage_multiplier
	if mode == Mode.THROAT_EXECUTION and was_low_health:
		skill_multiplier *= low_health_damage_multiplier
	if had_mark:
		skill_multiplier *= hunter_mark_damage_multiplier
	if had_opening:
		skill_multiplier *= opening_damage_multiplier
	# 先移除一次性狀態；即使本招擊殺並讓目標立刻失效，也不殘留 instance id。
	if had_mark:
		RogueState.consume_hunter_mark(context.manager, context.caster, target)
	if had_opening:
		RogueState.consume_assassination_opening(context.manager, context.caster, target)

	var hits := _resolve_hit_count(context)
	var target_cell: Vector2i = target.grid_pos
	for _hit_index in range(hits):
		if target == null or not is_instance_valid(target) or not target.is_alive:
			break
		var raw_damage := _calculate_raw_damage(context, skill_multiplier)
		await CombatResolver.apply_combat_damage(
			context.manager,
			context.caster,
			target,
			raw_damage,
			false,
			Color(0.82, 0.64, 1.0, 1.0),
			context.skill
		)

	var killed: bool = target == null or not is_instance_valid(target) or not target.is_alive or int(target.current_hp) <= 0
	if not killed and should_apply_opening:
		RogueState.apply_assassination_opening(context.manager, context.caster, target)

	if killed:
		if had_mark:
			RogueState.grant_ap(context.manager, context.caster, mark_kill_ap)
		if mode == Mode.THROAT_EXECUTION:
			RogueState.grant_ap(context.manager, context.caster, execution_kill_ap)
		RogueState.resolve_night_return_on_kill(context.manager, context.caster, target_cell)

	context.emit_skill_used([target_cell])
	return true

func _resolve_hit_count(context: SkillExecutionContext) -> int:
	if mode != Mode.MIST_BARRAGE:
		return 1
	if RogueState.is_steam_cell(context.manager, context.caster.grid_pos) \
		or RogueState.is_steam_cell(context.manager, context.target_cell):
		return maxi(1, barrage_steam_hit_count)
	return maxi(1, barrage_hit_count)

func _calculate_raw_damage(context: SkillExecutionContext, multiplier: float) -> int:
	var attack := int(context.caster.data.get_effective_attack())
	return maxi(1, int(round(
		(float(context.skill.base_damage) + float(attack) * float(context.skill.damage_multiplier)) * multiplier
	)))

func _is_enemy(context: SkillExecutionContext, target) -> bool:
	return target != null and is_instance_valid(target) and target.is_alive \
		and target.data != null and context.caster != null and context.caster.data != null \
		and int(target.data.team) != int(context.caster.data.team)

func _is_low_health(target) -> bool:
	if target == null or not is_instance_valid(target) or target.data == null:
		return false
	var maximum := maxi(1, int(target.data.get_effective_max_hp()))
	return float(target.current_hp) <= float(maximum) * clampf(low_health_threshold, 0.0, 1.0)

## 以目標面向與目標→施法者方向做點積；側面與背面（<= 0）成立。
func _is_flanked_by_caster(caster_cell: Vector2i, target) -> bool:
	if target == null or not is_instance_valid(target) or not target.has_method("get_facing_dir"):
		return false
	var target_facing: Vector2i = target.get_facing_dir()
	var attack_dir: Vector2i = caster_cell - target.grid_pos
	if target_facing == Vector2i.ZERO or attack_dir == Vector2i.ZERO:
		return false
	attack_dir = Vector2i(sign(attack_dir.x), sign(attack_dir.y))
	if bool(target.hex_mode):
		target_facing = HexGridScript.snap_to_hex_dir(target_facing)
		attack_dir = HexGridScript.snap_to_hex_dir(attack_dir)
		var facing_s := -target_facing.x - target_facing.y
		var attack_s := -attack_dir.x - attack_dir.y
		return target_facing.x * attack_dir.x \
			+ target_facing.y * attack_dir.y \
			+ facing_s * attack_s <= 0
	return target_facing.x * attack_dir.x + target_facing.y * attack_dir.y <= 0
